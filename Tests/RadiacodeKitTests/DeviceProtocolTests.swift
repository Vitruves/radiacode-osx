@testable import RadiacodeKit
import XCTest

/// Decoders and command encodings of the device protocol. Captures come from an RC-103 on firmware 4.15.
final class DeviceProtocolTests: XCTestCase {
    // MARK: - Data buffer

    /// Real-time record, a 1/1 sample batch, a 1/2 batch, a dose-rate alarm event carrying its dose rate
    /// (channel mask 0x0c), a 6-byte group 0/4 record, then a status record.
    func testDecodesCapturedBufferWithEventAndDoseCounter() {
        let bytes: [UInt8] = [
            0x8e, 0x00, 0x00, 0x35, 0xfe, 0xff, 0xff, 0x31, 0x0c, 0x8f, 0x42, 0xf0, 0x98, 0x93, 0x39, 0x48,
            0x00, 0x99, 0x00, 0x42, 0x22, 0x00, 0x00, 0x8f, 0x01, 0x01, 0x61, 0xff, 0xff, 0xff, 0x05, 0x00,
            0x32, 0x00, 0x00, 0x00, 0x00, 0x00, 0x90, 0x42, 0xdb, 0xf9, 0xde, 0x39, 0x00, 0x00, 0x9c, 0x42,
            0xcc, 0x7f, 0xe8, 0x39, 0x00, 0x00, 0xac, 0x42, 0x43, 0xad, 0xc9, 0x39, 0x00, 0x00, 0x9c, 0x42,
            0xf3, 0x8e, 0xb3, 0x39, 0x00, 0x00, 0x9c, 0x42, 0x8a, 0x1f, 0x83, 0x39, 0x90, 0x01, 0x02, 0x1e,
            0xa4, 0xff, 0xff, 0x02, 0x00, 0x7e, 0x1b, 0x00, 0x00, 0x9e, 0x28, 0x00, 0x00, 0x47, 0x7d, 0x93,
            0x42, 0x7f, 0xf8, 0x82, 0x39, 0x2b, 0x00, 0x02, 0x32, 0xc7, 0x27, 0x00, 0x00, 0x91, 0x70, 0x90,
            0x42, 0x95, 0x96, 0x84, 0x39, 0x2b, 0x00, 0x02, 0x32, 0x91, 0x00, 0x07, 0x94, 0xea, 0xff, 0xff,
            0x0a, 0x0c, 0x42, 0x32, 0xd3, 0x26, 0x64, 0x39, 0x96, 0x00, 0x92, 0x00, 0x04, 0xf4, 0xf3, 0xff,
            0xff, 0x7b, 0x4f, 0x00, 0x00, 0x02, 0x32, 0x93, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0xea, 0x0b,
            0x00, 0x00, 0x39, 0x9b, 0x8e, 0x38, 0xb2, 0x10, 0x10, 0x27, 0x40, 0x20,
        ]
        let buffer = DataBuffer(decoding: bytes)
        XCTAssertEqual(buffer.records.count, 2)
        guard case .realTime(let reading) = buffer.records.first else { return XCTFail("no real-time record") }
        XCTAssertEqual(reading.countRate, 71.52, accuracy: 0.01)
        XCTAssertEqual(reading.doseRate, 2.815, accuracy: 0.001)
        guard case .status(let status) = buffer.records.last else { return XCTFail("status record lost") }
        XCTAssertEqual(status.temperature, 22.74, accuracy: 0.001)
        XCTAssertEqual(status.batteryLevel, 100, accuracy: 0.001)
        XCTAssertEqual(status.dose, 0.68, accuracy: 0.0001)
        XCTAssertEqual(status.doseDuration, 3050)

        XCTAssertEqual(buffer.events.count, 1)
        let event = buffer.events[0]
        XCTAssertEqual(event.kind, .doseRateAlarm2)
        XCTAssertEqual(event.channelMask, 0x0c)
        XCTAssertEqual(event.flags, 0x3242)
        XCTAssertEqual(event.doseRate ?? 0, 2.1758, accuracy: 0.0001)
        XCTAssertEqual(event.doseRateError, 15.0)
        XCTAssertNil(event.countRate)
        XCTAssertTrue(buffer.rawReadings.isEmpty) // sample batches are skipped, as in the reference
        XCTAssertTrue(buffer.doseRateEntries.isEmpty)
    }

    func testEventSizeFollowsChannelMask() {
        XCTAssertEqual(DeviceEvent.size(channelMask: 0), 4)
        XCTAssertEqual(DeviceEvent.size(channelMask: 0x0c), 10)
        XCTAssertEqual(DeviceEvent.size(channelMask: 0xff), 28)
    }

    func testDecodesEveryEventChannel() {
        var bytes: [UInt8] = [1, 0, 7, 0, 0, 0, 0, 5, 0xff, 0x34, 0x12]
        bytes.appendLittleEndian(Float(12.5).bitPattern) // count rate
        bytes.appendLittleEndian(UInt16(43)) // 4.3 %
        bytes.appendLittleEndian(Float(0.0001).bitPattern) // 1 µSv/h
        bytes.appendLittleEndian(UInt16(150)) // 15 %
        bytes.appendLittleEndian(UInt32(600)) // duration
        bytes.appendLittleEndian(Float(0.0002).bitPattern) // 2 µSv
        bytes.appendLittleEndian(UInt16(4450)) // 24.5 °C
        bytes.appendLittleEndian(UInt16(5000)) // 50 %

        let event = DataBuffer(decoding: bytes).events.first
        XCTAssertEqual(event?.kind, .userEvent)
        XCTAssertEqual(event?.flags, 0x1234)
        XCTAssertEqual(event?.countRate, 12.5)
        XCTAssertEqual(event?.countRateError ?? 0, 4.3, accuracy: 1e-9)
        XCTAssertEqual(event?.doseRate ?? 0, 1, accuracy: 1e-6)
        XCTAssertEqual(event?.doseRateError, 15)
        XCTAssertEqual(event?.duration, 600)
        XCTAssertEqual(event?.dose ?? 0, 2, accuracy: 1e-6)
        XCTAssertEqual(event?.temperature ?? 0, 24.5, accuracy: 1e-9)
        XCTAssertEqual(event?.batteryLevel, 50)
    }

    /// The reference's 15-byte real-time record is still framed when the next header follows it.
    func testAcceptsFifteenByteRealTimeRecord() {
        var bytes: [UInt8] = [7, 0, 0, 0, 0, 0, 0]
        bytes.appendLittleEndian(Float(10).bitPattern)
        bytes.appendLittleEndian(Float(0.00002).bitPattern)
        bytes += [50, 0, 100, 0, 0, 0, 0] // errors, flags, one flag byte
        bytes += [8, 0, 1, 0, 0, 0, 0]
        bytes.appendLittleEndian(Float(11).bitPattern)
        bytes.appendLittleEndian(Float(0.00003).bitPattern)

        let buffer = DataBuffer(decoding: bytes)
        XCTAssertEqual(buffer.records.count, 1)
        XCTAssertEqual(buffer.rawReadings, [RawReading(countRate: 11, doseRate: Double(Float(0.00003)) * 10_000)])
    }

    func testDecodesDoseRateHistoryEntry() {
        var bytes: [UInt8] = [0x20, 0, 2, 0, 0, 0, 0]
        bytes.appendLittleEndian(UInt32(7091))
        bytes.appendLittleEndian(Float(73.5).bitPattern)
        bytes.appendLittleEndian(Float(0.00025).bitPattern)
        bytes.appendLittleEndian(UInt16(51))
        bytes.appendLittleEndian(UInt16(0x3202))

        let entry = DataBuffer(decoding: bytes).doseRateEntries.first
        XCTAssertEqual(entry?.count, 7091)
        XCTAssertEqual(entry?.countRate, 73.5)
        XCTAssertEqual(entry?.doseRate ?? 0, 2.5, accuracy: 1e-6)
        XCTAssertEqual(entry?.doseRateError ?? 0, 5.1, accuracy: 1e-9)
        XCTAssertEqual(entry?.flags, 0x3202)
    }

    /// An unknown event code is kept; an unknown record type ends decoding without losing earlier records.
    func testUnknownCodesNeverDesynchronise() {
        var bytes: [UInt8] = [1, 0, 7, 0, 0, 0, 0, 99, 0, 0, 0]
        bytes += [2, 0, 42, 0, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8]
        let buffer = DataBuffer(decoding: bytes)
        XCTAssertEqual(buffer.events.count, 1)
        XCTAssertNil(buffer.events[0].kind)
        XCTAssertEqual(buffer.events[0].code, 99)
    }

    func testTruncatedRecordKeepsWhatCameBefore() {
        var bytes: [UInt8] = [1, 0, 1, 0, 0, 0, 0]
        bytes.appendLittleEndian(Float(5).bitPattern)
        bytes.appendLittleEndian(Float(0).bitPattern)
        bytes += [2, 0, 3, 0, 0, 0, 0, 1, 2, 3] // status cut short
        let buffer = DataBuffer(decoding: bytes)
        XCTAssertEqual(buffer.rawReadings.count, 1)
        XCTAssertTrue(buffer.records.isEmpty)
        XCTAssertTrue(DataBuffer(decoding: [0xff, 0xff, 0xff]).records.isEmpty)
    }

    // MARK: - Identity, registers, calibration

    func testDecodesCapturedVersions() throws {
        let reply: [UInt8] = Array("01 00 04 00 14".hexBytes) + Array("May 16 2025 11:52:59".utf8)
            + Array("0f 00 04 00 15".hexBytes) + Array("Oct 15 2026 10:18:10".utf8) + [0]
        let versions = try DeviceVersions(decoding: reply)
        XCTAssertEqual(versions.bootLoader, .init(major: 4, minor: 1, date: "May 16 2025 11:52:59"))
        XCTAssertEqual(versions.firmware.number, "4.15")
        XCTAssertEqual(versions.firmware.date, "Oct 15 2026 10:18:10")
    }

    func testDecodesHardwareSerial() throws {
        var reply: [UInt8] = []
        [8, 0x0012_ABCD, 0xDEAD_BEEF].forEach { reply.appendLittleEndian(UInt32($0)) }
        XCTAssertEqual(try decodeHardwareSerial(reply), "0012ABCD-DEADBEEF")
        XCTAssertThrowsError(try decodeHardwareSerial([6, 0, 0, 0, 1, 2, 3, 4, 5, 6]))
    }

    /// Temperature, count rate (never readable in a batch) and bias voltage: the mask is 0b101 and only the two
    /// readable values follow.
    func testDecodesCapturedBatchReadWithMissingRegister() throws {
        let reply = Array("05 00 00 00 00 ed b5 41 cb 69 00 00".hexBytes)
        let values = try DeviceRequest.decodeRegisters(reply, requested: [0x8024, 0x8020, 0xC000])
        XCTAssertEqual(values, [0x8024: 0x41B5_ED00, 0xC000: 0x69CB])
        XCTAssertThrowsError(try DeviceRequest.decodeRegisters(reply + [0], requested: [0x8024, 0x8020, 0xC000]))

        let diagnostics = DeviceDiagnostics(registers: [.temperature: 0x41B5_ED00, .biasVoltage: 0x69CB])
        XCTAssertEqual(diagnostics.temperature ?? 0, 22.74, accuracy: 0.001)
        XCTAssertEqual(diagnostics.biasVoltage ?? 0, 27.083, accuracy: 1e-9)
    }

    /// Values are in the low bits of each word; the rest may hold junk (vibration triggers read 0x1CFF).
    func testRegisterValuesUseLowBits() {
        XCTAssertEqual(DeviceRegister.vibrationTriggers.value(from: 0x1CFF), 0xFF)
        XCTAssertEqual(DeviceRegister.soundTriggers.value(from: 0xABCD_1FFD), 0x1FFD)
        XCTAssertEqual(DeviceRegister.displayBrightness.value(from: 5), 5)
        XCTAssertEqual(DeviceRegister.doseAlarm1.value(from: 0x3B02_3380), 0x3B02_3380)
    }

    func testDecodesCapturedSettings() {
        let settings = DeviceSettings(registers: [
            .soundOn: 1, .soundTriggers: 0x1FFD, .vibrationOn: 1, .vibrationTriggers: 0xFF,
            .displayBrightness: 5, .displayOffTime: 4, .displayDirection: 0, .doseUnits: 1, .countUnits: 0,
        ])
        XCTAssertEqual(settings.soundEnabled, true)
        XCTAssertEqual(settings.soundTriggers?.contains(.clicks), false)
        XCTAssertEqual(settings.soundTriggers?.contains([.buttons, .doseRateAlarm2, .doseOutOfScale]), true)
        XCTAssertEqual(settings.vibrationTriggers, AlertTriggers(rawValue: 0xFF))
        XCTAssertEqual(settings.displayBrightness, 5)
        XCTAssertEqual(settings.displayOffTime, 4) // 2 min, which the reference cannot write
        XCTAssertEqual(settings.displayDirection, .automatic)
        XCTAssertEqual(settings.units, DisplayUnits(doseInSieverts: true, countsPerMinute: false))
        XCTAssertNil(DeviceSettings(registers: [:]).soundEnabled)
    }

    func testDecodesCapturedAlarmLimits() {
        let limits = AlarmLimits(registers: [
            .countRateAlarm1: 200, .countRateAlarm2: 600, .doseRateAlarm1: 25, .doseRateAlarm2: 200,
            .doseAlarm1: 990_000_000, .doseAlarm2: 990_000_000,
        ])
        XCTAssertEqual(limits, AlarmLimits(countRate1: 20, countRate2: 60, doseRate1: 0.25, doseRate2: 2,
                                           dose1: 9_900_000, dose2: 9_900_000))
        XCTAssertNil(AlarmLimits(registers: [.countRateAlarm1: 200]))
    }

    func testDecodesCapturedEnergyCalibration() throws {
        let calibration = try EnergyCalibration(decoding: Array("25 e9 4a 40 3c 93 17 40 e9 92 a9 39".hexBytes))
        XCTAssertEqual(calibration.a0, 3.1705, accuracy: 1e-4)
        XCTAssertEqual(calibration.a1, 2.36836, accuracy: 1e-5)
        XCTAssertEqual(calibration.a2, 0.000323436, accuracy: 1e-9)
        XCTAssertEqual(calibration.energy(ofChannel: 1023), 3.1705 + 2.36836 * 1023 + 0.000323436 * 1023 * 1023, accuracy: 0.01)
    }

    func testReadsConfigurationValues() {
        let configuration = "[DeviceParams]\r\nVSFR_DISP_OFF_TIME=\"5 s;10 s;15 s;30 s;2 min;5 min\"\r\nSpecFormatVersion=1\r\n"
        XCTAssertEqual(DeviceSettings.displayOffTimeLabels(inConfiguration: configuration), ["5 s", "10 s", "15 s", "30 s", "2 min", "5 min"])
        XCTAssertEqual(DeviceSettings.displayOffTimeLabels(inConfiguration: "[DeviceParams]"), [])
        XCTAssertEqual(RadiacodeDevice.spectrumFormat(inConfiguration: configuration), 1)
        XCTAssertEqual(RadiacodeDevice.spectrumFormat(inConfiguration: ""), 0)
    }

    /// Ranges as the RC-103 states them in its configuration file, in cps, rem/h and rem.
    func testReadsCapturedAlarmRanges() throws {
        let configuration = """
        [DeviceParams]\r\nCR_AlarmMin_cps=1e-1\r\nCR_AlarmMax_cps=50e3\r\nCR_AlarmDefL1_cps=20\r\n\
        DR_AlarmMin_rem_h=1e-6\r\nDR_AlarmMax_rem_h=1e-1\r\nDS_AlarmMin_rem=1e-6\r\nDS_AlarmMax_rem=1e3\r\n
        """
        let ranges = try XCTUnwrap(AlarmRanges(configuration: configuration))
        XCTAssertEqual(ranges.countRate, 0.1...50_000)
        XCTAssertEqual(ranges.doseRate.lowerBound, 0.01, accuracy: 1e-12)
        XCTAssertEqual(ranges.doseRate.upperBound, 1000, accuracy: 1e-9)
        XCTAssertEqual(ranges.dose.lowerBound, 0.01, accuracy: 1e-12)
        XCTAssertEqual(ranges.dose.upperBound, 10_000_000, accuracy: 1e-6)

        let current = AlarmLimits(countRate1: 20, countRate2: 60, doseRate1: 0.25, doseRate2: 2, dose1: 9_900_000, dose2: 9_900_000)
        XCTAssertTrue(ranges.contains(current))
        var tooHigh = current
        tooHigh.doseRate2 = 2000
        XCTAssertFalse(ranges.contains(tooHigh))
        var zero = current
        zero.countRate1 = 0
        XCTAssertFalse(ranges.contains(zero))
        XCTAssertNil(AlarmRanges(configuration: "CR_AlarmMin_cps=1"))
    }

    // MARK: - Requests

    func testFramesRequests() {
        XCTAssertEqual(DeviceRequest.readString(.accumulatedSpectrum).framed(sequence: 0),
                       Array("08 00 00 00 26 08 00 80 05 02 00 00".hexBytes))
        XCTAssertEqual(DeviceRequest(command: .getVersion).framed(sequence: 31), Array("04 00 00 00 0a 00 00 9f".hexBytes))
        XCTAssertEqual(DeviceRequest.readRegisters([0x8024, 0xC000]).arguments,
                       Array("02 00 00 00 24 80 00 00 00 c0 00 00".hexBytes))
    }

    func testEncodesSettingWrites() throws {
        let cases: [(DeviceRequest, String)] = [
            (.setSoundEnabled(true), "22 05 00 00 01 00 00 00"),
            (.setSoundEnabled(false), "22 05 00 00 00 00 00 00"),
            (.setVibrationEnabled(true), "31 05 00 00 01 00 00 00"),
            (.setSoundTriggers([.buttons, .clicks, .doseRateAlarm1]), "20 05 00 00 07 00 00 00"),
            (.setSoundTriggers(AlertTriggers(rawValue: 0x1FFD)), "20 05 00 00 fd 1f 00 00"),
            (try .setVibrationTriggers([.buttons, .doseAlarm2]), "30 05 00 00 41 00 00 00"),
            (try .setDisplayBrightness(9), "11 05 00 00 09 00 00 00"),
            (.setDisplayOffTime(.fiveSeconds), "13 05 00 00 00 00 00 00"),
            (.setDisplayOffTime(.thirtySeconds), "13 05 00 00 03 00 00 00"),
            (.setDisplayDirection(.left), "15 05 00 00 02 00 00 00"),
            (.setLanguage(.english), "02 05 00 00 01 00 00 00"),
            (.setLanguage(.russian), "02 05 00 00 00 00 00 00"),
            (.playSignal(), "e1 05 00 00 01 00 00 00"),
        ]
        for (request, arguments) in cases {
            XCTAssertEqual(request.command, .writeRegister)
            XCTAssertEqual(request.arguments, Array(arguments.hexBytes), arguments)
        }
        XCTAssertEqual(DeviceRequest.setSoundEnabled(true).framed(sequence: 3),
                       Array("0c 00 00 00 25 08 00 83 22 05 00 00 01 00 00 00".hexBytes))
    }

    func testEncodesBatchWrites() throws {
        let limits = AlarmLimits(countRate1: 20, countRate2: 60, doseRate1: 0.25, doseRate2: 2, dose1: 9_900_000, dose2: 1000)
        let request = try DeviceRequest.setAlarmLimits(limits)
        XCTAssertEqual(request.command, .writeRegisters)
        XCTAssertEqual(request.arguments, Array((
            "06 00 00 00 08 80 00 00 09 80 00 00 00 80 00 00 01 80 00 00 14 80 00 00 15 80 00 00 "
                + "c8 00 00 00 58 02 00 00 19 00 00 00 c8 00 00 00 80 33 02 3b a0 86 01 00").hexBytes))

        let units = DeviceRequest.setDisplayUnits(DisplayUnits(doseInSieverts: true, countsPerMinute: false))
        XCTAssertEqual(units.command, .writeRegisters)
        XCTAssertEqual(units.arguments, Array("02 00 00 00 04 80 00 00 13 80 00 00 01 00 00 00 00 00 00 00".hexBytes))
    }

    func testRefusesInvalidValuesBeforeSending() {
        XCTAssertThrowsError(try DeviceRequest.setDisplayBrightness(10))
        XCTAssertThrowsError(try DeviceRequest.setDisplayBrightness(-1))
        XCTAssertThrowsError(try DeviceRequest.setVibrationTriggers([.clicks]))
        XCTAssertNoThrow(try DeviceRequest.setVibrationTriggers(AlertTriggers(rawValue: 0xFF), current: AlertTriggers(rawValue: 0xFF)))
        let negative = AlarmLimits(countRate1: -1, countRate2: 60, doseRate1: 0.25, doseRate2: 2, dose1: 1, dose2: 1)
        XCTAssertThrowsError(try DeviceRequest.setAlarmLimits(negative))
        let infinite = AlarmLimits(countRate1: 1, countRate2: 60, doseRate1: .infinity, doseRate2: 2, dose1: 1, dose2: 1)
        XCTAssertThrowsError(try DeviceRequest.setAlarmLimits(infinite))
    }

    func testChecksWriteReplies() {
        XCTAssertTrue(DeviceRequest.writeSucceeded([1, 0, 0, 0]))
        XCTAssertFalse(DeviceRequest.writeSucceeded([0, 0, 0, 0]))
        XCTAssertFalse(DeviceRequest.writeSucceeded([1, 0, 0, 0, 0]))
        XCTAssertFalse(DeviceRequest.writeSucceeded([]))
        XCTAssertTrue(DeviceRequest.batchWriteSucceeded([0x3f, 0, 0, 0], count: 6))
        XCTAssertFalse(DeviceRequest.batchWriteSucceeded([0x3b, 0, 0, 0], count: 6))
        XCTAssertFalse(DeviceRequest.batchWriteSucceeded([], count: 2))
    }
}

private extension String {
    /// "0a ff" → [0x0a, 0xff].
    var hexBytes: [UInt8] {
        split(separator: " ").map { UInt8($0, radix: 16)! }
    }
}
