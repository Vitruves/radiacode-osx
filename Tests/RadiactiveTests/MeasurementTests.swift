@testable import Radiactive
@testable import RadiacodeKit
import Observation
import XCTest

final class MeasurementTests: XCTestCase {
    private func doseRate(_ rate: Double) -> DeviceRecord {
        .realTime(.init(countRate: 1, countRateError: 0, doseRate: rate, doseRateError: 0))
    }

    @MainActor
    func testSessionDoseCountsOnlyLiveIntervalsOncePerBuffer() {
        let model = AppModel(background: nil)
        let hardwareTotal = DeviceRecord.status(.init(temperature: 20, batteryLevel: 90, dose: 100, doseDuration: 7200))
        model.apply(.records([hardwareTotal, doseRate(200), doseRate(100)], receivedAtUptime: 100))
        XCTAssertEqual(model.sessionDose, 0)
        model.apply(.records([doseRate(1), doseRate(3)], receivedAtUptime: 102))
        model.apply(.records([hardwareTotal], receivedAtUptime: 103))
        model.apply(.records([doseRate(1)], receivedAtUptime: 104))
        XCTAssertEqual(model.sessionDose, 6.0 / 3600, accuracy: 1e-12)
        XCTAssertEqual(model.sessionDoseDuration, 4)
        XCTAssertEqual(AppModel(background: nil).sessionDose, 0)
    }

    @MainActor
    func testSessionDosePausesAcrossDisconnectionsAndLongGaps() {
        let model = AppModel(background: nil)
        let readings = [doseRate(3)]
        model.apply(.records(readings, receivedAtUptime: 0))
        model.apply(.records(readings, receivedAtUptime: 1))
        model.apply(.failed("USB"))
        model.apply(.connected(.init(serialNumber: "test", firmware: "4.15")))
        model.apply(.records(readings, receivedAtUptime: 3))
        model.apply(.records(readings, receivedAtUptime: 300))
        model.apply(.records(readings, receivedAtUptime: 301))
        XCTAssertEqual(model.sessionDoseDuration, 2)
        XCTAssertEqual(model.sessionDose, 6.0 / 3600, accuracy: 1e-12)
    }

    private func sample(_ duration: Double, _ counts: Int) -> Spectrum {
        Spectrum(duration: duration, a0: 0, a1: 3, a2: 0, counts: [counts])
    }

    @MainActor
    func testDoseResetConfirmationKeepsTheOriginalDevice() {
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "A", firmware: "4.15")))
        model.requestDoseReset()
        guard case .resetDose(let serialNumber) = model.pendingAction else { return XCTFail("Missing confirmation") }
        XCTAssertEqual(serialNumber, "A")
        model.apply(.failed("USB"))
        model.apply(.connected(.init(serialNumber: "B", firmware: "4.15")))
        model.resetDose(serialNumber: serialNumber)
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor
    func testReadingsExpireOnEmptyPollsAndResumeFromANewBaseline() {
        let model = AppModel(background: nil)
        let records = [doseRate(2)]
        model.apply(.records(records, receivedAtUptime: 0))
        model.apply(.records(records, receivedAtUptime: 1))
        model.apply(.records([], receivedAtUptime: 5))
        XCTAssertNotNil(model.reading)
        model.apply(.records([], receivedAtUptime: 7))
        XCTAssertNil(model.reading)
        model.apply(.records(records, receivedAtUptime: 601))
        XCTAssertEqual(model.reading?.doseRate, 2)
        XCTAssertEqual(model.sessionDoseDuration, 1)
    }

    @MainActor
    func testReadingsExpireWhenUSBStopsDeliveringBuffers() async throws {
        let model = AppModel(background: nil)
        model.apply(.records([doseRate(2)], receivedAtUptime: ProcessInfo.processInfo.systemUptime - 10))
        // A delayed main-queue delivery has already passed its expiry deadline.
        let expiry = expectation(description: "Readout expired")
        withObservationTracking { _ = model.reading } onChange: { expiry.fulfill() }
        await fulfillment(of: [expiry], timeout: 2)
        XCTAssertNil(model.reading)
    }

    @MainActor
    func testIncompatibleBackgroundLeavesRawCountsAndRecoversOnMatchingGrid() {
        let reference = sample(10, 25)
        let model = AppModel(background: BackgroundRecord(spectrum: reference, recordedAt: .now))
        model.subtractBackground = true
        var measurement = sample(20, 100)
        measurement.counts.append(1)
        model.apply(.spectrum(measurement))
        XCTAssertEqual(model.backgroundMismatch, .channelCount)
        XCTAssertNil(model.activeBackground)
        XCTAssertEqual(SpectrumExport.csv(measurement, background: reference).split(separator: "\n").first, "channel,energy_keV,counts")
        measurement.counts.removeLast()
        measurement.a1 = 2
        model.apply(.spectrum(measurement))
        XCTAssertEqual(model.backgroundMismatch, .calibration)
        XCTAssertEqual(measurement.netCounts(subtracting: reference).values, [100])
        measurement.a1 = reference.a1
        model.apply(.spectrum(measurement))
        XCTAssertNil(model.backgroundMismatch)
        XCTAssertEqual(measurement.netCounts(subtracting: model.activeBackground).values, [50])
        XCTAssertTrue(SpectrumExport.csv(measurement, background: model.compatibleBackground).contains(",50.000,50.000"))
        XCTAssertEqual(measurement.backgroundMismatch(with: sample(0, 0)), .duration)
    }

    @MainActor
    func testRecentSpectrumAndCSVRetainLargeChannelCounts() throws {
        let model = AppModel(background: nil)
        model.spectrumMode = .recent
        model.apply(.spectrum(sample(10, 100)))
        model.apply(.spectrum(sample(11, 70_100)))
        let recent = try XCTUnwrap(model.displayedSpectrum)
        XCTAssertEqual(recent.total, 70_000)
        XCTAssertEqual(model.slices.last?.counts, [70_000])
        XCTAssertTrue(SpectrumExport.csv(recent, background: nil).contains(",70000\n"))
    }

    @MainActor
    func testRecentSpectrumStartsAgainAfterExternalReset() {
        let model = AppModel(background: nil)
        model.spectrumMode = .recent
        model.apply(.spectrum(sample(100, 1000)))
        model.apply(.spectrum(sample(101, 1050)))
        XCTAssertEqual(model.displayedSpectrum?.total, 50)

        model.apply(.spectrum(sample(0, 0)))
        XCTAssertEqual(model.displayedSpectrum?.total, 0)
        model.apply(.spectrum(sample(1, 3)))
        XCTAssertEqual(model.displayedSpectrum?.total, 3)
        XCTAssertEqual(model.slices.count, 2)
    }

    @MainActor
    func testRecentSpectrumUsesFirstReconnectedReadingAsBaseline() {
        let model = AppModel(background: nil)
        model.spectrumMode = .recent
        model.apply(.spectrum(sample(10, 100)))
        model.apply(.spectrum(sample(11, 120)))
        model.apply(.failed("USB"))
        model.apply(.connected(.init(serialNumber: "test", firmware: "4.15")))
        model.apply(.spectrum(sample(1811, 18120)))
        XCTAssertEqual(model.displayedSpectrum?.duration, 0)
        model.apply(.spectrum(sample(1812, 18124)))
        XCTAssertEqual(model.displayedSpectrum?.total, 4)
        XCTAssertEqual(model.displayedSpectrum?.duration, 1)
    }

    @MainActor
    func testRecentSpectrumUsesOnlyWholeSlicesWithinWindow() {
        let model = AppModel(background: nil)
        model.spectrumMode = .recent
        model.apply(.spectrum(sample(0, 0)))
        let window = model.recentWindow
        model.apply(.spectrum(sample(window + 1, 1000)))
        XCTAssertEqual(model.displayedSpectrum?.duration, 0)
        model.apply(.spectrum(sample(window + 2, 1004)))
        XCTAssertEqual(model.displayedSpectrum?.total, 4)
        model.apply(.spectrum(sample(2 * window + 2, 1014)))
        XCTAssertEqual(model.displayedSpectrum?.duration, window)
        XCTAssertEqual(model.displayedSpectrum?.total, 10)
    }

    @MainActor
    func testOnlyMatchingResetStartsBackgroundEvenWithLateFirstReading() throws {
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "test", firmware: "4.15")))
        model.startBackgroundAcquisition(minutes: 10)
        let old = try XCTUnwrap(model.acquisition?.id)
        model.cancelBackgroundAcquisition()
        model.startBackgroundAcquisition(minutes: 10)
        let current = try XCTUnwrap(model.acquisition?.id)
        model.apply(.spectrumReset(acquisitionID: old))
        model.apply(.spectrum(sample(3, 10)))
        XCTAssertEqual(model.acquisitionProgress, 0)
        model.apply(.spectrumReset(acquisitionID: current))
        XCTAssertEqual(model.acquisitionProgress, 0)
        model.apply(.spectrum(sample(7, 42)))
        XCTAssertEqual(model.acquisitionProgress, 7.0 / 600)
    }

    @MainActor
    func testRefusedResetEndsPendingAcquisition() throws {
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "test", firmware: "4.15")))
        model.startBackgroundAcquisition(minutes: 10)
        let id = try XCTUnwrap(model.acquisition?.id)
        model.apply(.resetFailed(acquisitionID: id, message: "refus"))
        XCTAssertNil(model.acquisition)
        XCTAssertEqual(model.errorMessage, "refus")
    }
}
