@testable import RadiacodeKit
import XCTest

final class ProtocolTests: XCTestCase {
    /// A data buffer captured from an RC-103 (firmware 4.15): a 16-byte real-time record, then a raw record.
    func testDecodesCapturedDataBuffer() {
        let bytes: [UInt8] = [
            0x4a, 0x00, 0x00, 0x01, 0xe0, 0xff, 0xff, 0xf7, 0x33, 0x44, 0x41, 0x31, 0x36, 0x62, 0x37, 0x2b,
            0x00, 0x96, 0x00, 0x40, 0x40, 0x00, 0x00, 0x4b, 0x00, 0x01, 0x9f, 0x00, 0x00, 0x00, 0x00, 0x00,
            0xc0, 0x40, 0x17, 0xb7, 0xd1, 0x35,
        ]
        let records = DeviceRecord.decodeBuffer(bytes)
        XCTAssertEqual(records.count, 1)
        guard case .realTime(let reading) = records.first else { return XCTFail("no real-time record") }
        XCTAssertEqual(reading.countRate, 12.26, accuracy: 0.01)
        XCTAssertEqual(reading.doseRate, 0.1348, accuracy: 0.0001)
        XCTAssertEqual(reading.countRateError, 4.3, accuracy: 0.001)
        XCTAssertEqual(reading.doseRateError, 15.0, accuracy: 0.001)
    }

    func testDecodesStatusAndStopsAtSequenceGap() {
        var bytes: [UInt8] = [0x10, 0, 3, 0, 0, 0, 0] // seq 0x10, group 0/3
        bytes.appendLittleEndian(UInt32(3600)) // dose duration
        bytes.appendLittleEndian(Float(0.00005).bitPattern) // dose: 0.5 µSv
        bytes.appendLittleEndian(UInt16(4450)) // 24.5 °C
        bytes.appendLittleEndian(UInt16(8700)) // 87 %
        bytes += [0, 0] // flags
        bytes += [0x15, 0, 7, 0, 0, 0, 0, 1, 2, 3, 4] // seq 0x15 instead of 0x11: the rest is dropped

        let records = DeviceRecord.decodeBuffer(bytes)
        XCTAssertEqual(records.count, 1)
        guard case .status(let status) = records.first else { return XCTFail("no status record") }
        XCTAssertEqual(status.temperature, 24.5, accuracy: 0.001)
        XCTAssertEqual(status.batteryLevel, 87, accuracy: 0.001)
        XCTAssertEqual(status.dose, 0.5, accuracy: 0.0001)
        XCTAssertEqual(status.doseDuration, 3600)
    }

    func testDecodesRunLengthSpectrum() throws {
        var bytes: [UInt8] = []
        bytes.appendLittleEndian(UInt32(60)) // duration
        [Float(1), 2, 0.5].forEach { bytes.appendLittleEndian($0.bitPattern) } // a0, a1, a2
        bytes.appendLittleEndian(UInt16(3 << 4 | 1)); bytes += [5, 7, 9] // absolute bytes
        bytes.appendLittleEndian(UInt16(2 << 4 | 2)); bytes += [0xFD, 10] // int8 deltas: -3, +10
        bytes.appendLittleEndian(UInt16(1 << 4 | 0)) // zero
        bytes.appendLittleEndian(UInt16(1 << 4 | 4)); bytes += [0x70, 0x11, 0x01] // 24-bit delta: +70000
        bytes.appendLittleEndian(UInt16(1 << 4 | 3)); bytes.appendLittleEndian(Int16(-5)) // int16 delta

        let spectrum = try Spectrum(decoding: bytes, formatVersion: 1)
        XCTAssertEqual(spectrum.counts, [5, 7, 9, 6, 16, 0, 70000, 69995])
        XCTAssertEqual(spectrum.duration, 60)
        XCTAssertEqual(spectrum.energy(ofChannel: 2), 1 + 2 * 2 + 0.5 * 4)
    }

    func testBackgroundIsScaledToMeasurementDuration() {
        let background = Spectrum(duration: 100, a0: 0, a1: 1, a2: 0, counts: [100, 200])
        let measurement = Spectrum(duration: 50, a0: 0, a1: 1, a2: 0, counts: [60, 100])
        let net = measurement.netCounts(subtracting: background)
        XCTAssertEqual(net.values, [10, 0])
        XCTAssertEqual(net.variances, [60 + 0.25 * 100, 100 + 0.25 * 200])
    }
}
