@testable import Radiactive
@testable import RadiacodeKit
import XCTest

final class SessionBaselineTests: XCTestCase {
    override func tearDown() {
        SessionBaseline.store(nil)
    }

    private func reading(_ seconds: TimeInterval, _ counts: [Int]) -> DevicePoller.Event {
        .spectrum(Spectrum(duration: seconds, a0: 0, a1: 3, a2: 0, counts: counts))
    }

    @MainActor
    func testANewSampleCountsFromNowOnAndSurvivesARelaunch() {
        SessionBaseline.store(nil)
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "A", firmware: "4.15")))
        model.apply(reading(100, [10, 20]))
        model.startNewSample()
        XCTAssertNil(model.spectrum)
        model.apply(reading(100, [10, 20]))
        XCTAssertNil(model.spectrum)
        model.apply(reading(100, [11, 22]))
        XCTAssertNil(model.spectrum)
        XCTAssertTrue(model.isOwnSample)
        model.apply(reading(103, [11, 24]))
        XCTAssertEqual(model.spectrum?.duration, 3)
        XCTAssertEqual(model.spectrum?.counts, [1, 4])

        let relaunched = AppModel(background: nil)
        relaunched.apply(.connected(.init(serialNumber: "A", firmware: "4.15")))
        relaunched.apply(reading(110, [15, 24]))
        XCTAssertEqual(relaunched.spectrum?.duration, 10)
        XCTAssertEqual(relaunched.spectrum?.counts, [5, 4])
    }

    @MainActor
    func testADeviceResetOrAnotherDeviceDropsTheBaseline() {
        SessionBaseline.store(nil)
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "A", firmware: "4.15")))
        model.apply(reading(100, [10, 20]))
        model.startNewSample()
        model.apply(reading(5, [1, 0])) // reset with the device's own button
        XCTAssertEqual(model.spectrum?.counts, [1, 0])
        XCTAssertNil(SessionBaseline.load())

        model.startNewSample()
        let other = AppModel(background: nil)
        other.apply(.connected(.init(serialNumber: "B", firmware: "4.15")))
        other.apply(reading(5, [1, 0])) // A different detector can have identical counters.
        XCTAssertEqual(other.spectrum?.counts, [1, 0])
        XCTAssertFalse(other.isOwnSample)
    }

    @MainActor
    func testAPauseLeavesOutWhatTheDeviceCountsMeanwhile() {
        SessionBaseline.store(nil)
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "A", firmware: "4.15")))
        model.apply(reading(100, [10, 20]))
        model.pauseMeasurement()
        model.apply(reading(130, [40, 20]))
        XCTAssertEqual(model.spectrum?.counts, [10, 20])
        model.resumeMeasurement()
        model.apply(reading(132, [41, 22]))
        XCTAssertEqual(model.spectrum?.duration, 102)
        XCTAssertEqual(model.spectrum?.counts, [11, 22])
        XCTAssertTrue(model.isOwnSample)
    }

    @MainActor
    func testATimedSampleIsHeldAtItsDuration() {
        SessionBaseline.store(nil)
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "A", firmware: "4.15")))
        model.apply(reading(100, [10, 20]))
        model.startNewSample(lasting: 60)
        model.apply(reading(159, [20, 20]))
        XCTAssertFalse(model.isPaused)
        model.apply(reading(160, [21, 20]))
        XCTAssertTrue(model.isPaused)
        model.apply(reading(170, [30, 20]))
        XCTAssertEqual(model.spectrum?.duration, 60)
        XCTAssertEqual(model.spectrum?.counts, [11, 0])

        model.showDeviceSpectrum()
        model.apply(reading(171, [30, 21]))
        XCTAssertEqual(model.spectrum?.counts, [30, 21])
        XCTAssertFalse(model.isPaused)
    }

    @MainActor
    func testAnOpenedSampleReplacesTheLiveMeasurementUntilClosed() {
        SessionBaseline.store(nil)
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "A", firmware: "4.15")))
        model.apply(reading(100, [10, 20, 30]))
        let saved = Spectrum(duration: 900, a0: 0, a1: 3, a2: 0, counts: [5, 6, 7])
        model.show(SampleFile(savedAt: .now, serialNumber: "B", spectrum: saved), named: "minerai")
        model.apply(reading(105, [11, 22, 33]))
        XCTAssertEqual(model.spectrum, saved)
        XCTAssertEqual(model.displayedSpectrum?.counts, [5, 6, 7])
        model.spectrumMode = .recent
        XCTAssertEqual(model.spectrumMode, .accumulated)
        XCTAssertEqual(model.displayedSpectrum, saved)
        model.closeSample()
        XCTAssertEqual(model.spectrum?.counts, [11, 22, 33])
        model.apply(reading(106, [12, 22, 33]))
        XCTAssertEqual(model.spectrum?.counts, [12, 22, 33])
        XCTAssertNil(model.openedSample)
    }

    @MainActor
    func testTimerHoldsFirstReadingPastTargetWhileViewingArchive() {
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "A", firmware: "4.15")))
        model.apply(reading(100, [1000]))
        model.startNewSample(lasting: 60)
        model.apply(reading(110, [1100]))
        model.spectrumMode = .recent
        let saved = Spectrum(duration: 900, a0: 0, a1: 2, a2: 0, counts: [4000])
        model.show(SampleFile(savedAt: .now, serialNumber: "B", spectrum: saved), named: "archive")
        model.apply(reading(162, [1620]))
        model.apply(reading(220, [2200]))
        XCTAssertTrue(model.isPaused)
        XCTAssertEqual(model.displayedSpectrum, saved)
        model.closeSample()
        XCTAssertEqual(model.spectrum?.duration, 62)
        XCTAssertEqual(model.spectrum?.counts, [620])
        XCTAssertEqual(model.spectrumMode, .recent)
    }

    @MainActor
    func testClosingConsecutiveArchivesOfflineReturnsToEmptyLiveState() {
        let model = AppModel(background: nil)
        for total in [4000, 9000] {
            let saved = Spectrum(duration: 900, a0: 0, a1: 3, a2: 0, counts: [total])
            model.show(SampleFile(savedAt: .now, serialNumber: nil, spectrum: saved), named: "archive")
            XCTAssertEqual(model.displayedSpectrum, saved)
        }
        model.closeSample()
        XCTAssertNil(model.spectrum)
        XCTAssertNil(model.displayedSpectrum)
        XCTAssertFalse(model.hasSpectrum)
    }

    @MainActor
    func testArchiveReportKeepsItsOwnDateAndOptionalDeviceAndOmitsLiveRates() {
        let model = AppModel(background: nil)
        model.apply(.connected(.init(serialNumber: "LIVE-A", firmware: "4.15")))
        let rate = DeviceRecord.realTime(.init(countRate: 1, countRateError: 0, doseRate: 7, doseRateError: 0))
        model.apply(.records([rate, rate], receivedAtUptime: ProcessInfo.processInfo.systemUptime))
        XCTAssertNotNil(model.doseRateSummary)
        let savedAt = Date(timeIntervalSinceReferenceDate: 1)
        let saved = Spectrum(duration: 900, a0: 0, a1: 3, a2: 0, counts: [4000])
        for serial in ["ARCHIVE-B", nil] {
            model.show(SampleFile(savedAt: savedAt, serialNumber: serial, spectrum: saved), named: "archive")
            model.apply(.spectrumReset(acquisitionID: nil))
            model.apply(reading(5, [10]))
            XCTAssertEqual(model.sampleSerialNumber, serial)
            XCTAssertEqual(model.spectrum, saved)
            let report = MeasurementReport.text(model)
            XCTAssertTrue(report.contains(savedAt.formatted(date: .long, time: .shortened)))
            if let serial { XCTAssertTrue(report.contains(serial)) }
            XCTAssertFalse(report.contains("LIVE-A"))
            XCTAssertFalse(report.contains("µSv/h"))
        }
        model.closeSample()
        XCTAssertTrue(MeasurementReport.text(model).contains("LIVE-A"))
    }

    func testReferencesMatchTheNativeGridAndKnownDevice() throws {
        let sample = Spectrum(duration: 20, a0: 0, a1: 3, a2: 0, counts: [1, 2, 3])
        var record = ReferenceRecord(name: "K-40", savedAt: .now, serialNumber: "A", spectrum: sample)
        XCTAssertTrue(record.matches(sample, serialNumber: "A"))
        XCTAssertFalse(record.matches(sample, serialNumber: "B"))
        XCTAssertFalse(record.matches(sample, serialNumber: nil))
        record.serialNumber = nil
        let legacy = try JSONDecoder().decode(ReferenceRecord.self, from: JSONEncoder().encode(record))
        XCTAssertTrue(legacy.matches(sample, serialNumber: "A"))
        var other = sample
        other.counts.append(0)
        XCTAssertFalse(legacy.matches(other, serialNumber: "A"))
        other = sample
        other.a1 = 2
        XCTAssertFalse(legacy.matches(other, serialNumber: "A"))
    }
}
