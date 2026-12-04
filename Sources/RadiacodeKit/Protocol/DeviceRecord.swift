// Record layouts ported from the radiacode Python library (https://github.com/cdump/radiacode),
// Copyright (c) 2021 Maxim Andreev, MIT License: see LICENSES/radiacode-MIT.txt.

import Foundation

/// A live measurement, smoothed by the device (record group 0/0).
public struct RealTimeReading: Equatable, Sendable {
    public var countRate: Double // counts per second
    public var countRateError: Double // %
    public var doseRate: Double // µSv/h
    public var doseRateError: Double // %
}

/// Periodic device status (record group 0/3).
public struct DeviceStatus: Equatable, Sendable {
    public var temperature: Double // °C
    public var batteryLevel: Double // %
    public var dose: Double // µSv accumulated since the last dose reset
    public var doseDuration: TimeInterval // time over which `dose` was accumulated
}

/// An unsmoothed measurement (record group 0/1).
public struct RawReading: Equatable, Sendable {
    public var countRate: Double // counts per second
    public var doseRate: Double // µSv/h
}

/// An entry of the device's dose-rate history (record group 0/2).
public struct DoseRateEntry: Equatable, Sendable {
    public var count: Int
    public var countRate: Double // counts per second
    public var doseRate: Double // µSv/h
    public var doseRateError: Double // %
    public var flags: UInt16
}

/// Something that happened on the device: an alarm, a reset, a power or charge change (record group 0/7).
public struct DeviceEvent: Equatable, Sendable {
    /// Event codes as numbered by the reference library.
    public enum Kind: UInt8, Sendable, CaseIterable {
        case powerOff = 0, powerOn, lowBatteryShutdown, deviceParametersChanged, doseReset, userEvent
        case batteryEmptyAlarm, chargeStart, chargeStop
        case doseRateAlarm1, doseRateAlarm2, doseRateOffScale, doseAlarm1, doseAlarm2, doseOffScale
        case temperatureTooLow, temperatureTooHigh, textMessage, memorySnapshot, spectrumReset
        case countRateAlarm1, countRateAlarm2, countRateOffScale
    }

    public var code: UInt8
    /// Nil for a code this version does not know.
    public var kind: Kind? { Kind(rawValue: code) }
    /// Which of the optional values below follow the event (firmware 4.15); the reference calls it param1.
    public var channelMask: UInt8
    public var flags: UInt16
    public var countRate: Double? // counts per second
    public var countRateError: Double? // %
    public var doseRate: Double? // µSv/h
    public var doseRateError: Double? // %
    public var duration: TimeInterval?
    public var dose: Double? // µSv
    public var temperature: Double? // °C
    public var batteryLevel: Double? // %

    public init(code: UInt8, channelMask: UInt8 = 0, flags: UInt16 = 0) {
        (self.code, self.channelMask, self.flags) = (code, channelMask, flags)
    }
}

public enum DeviceRecord: Equatable, Sendable {
    case realTime(RealTimeReading)
    case status(DeviceStatus)

    /// The real-time and status records of a measurement buffer; see `DataBuffer`.
    static func decodeBuffer(_ bytes: [UInt8]) -> [DeviceRecord] {
        DataBuffer(decoding: bytes).records
    }
}

/// Everything one read of the device's measurement buffer (VS.DATA_BUF) holds.
public struct DataBuffer: Equatable, Sendable {
    /// Real-time and status records, in buffer order.
    public var records: [DeviceRecord] = []
    public var rawReadings: [RawReading] = []
    public var doseRateEntries: [DoseRateEntry] = []
    public var events: [DeviceEvent] = []

    public init() {}

    /// Records carry no length field, so each type's size must be known. Where firmwares differ, the size
    /// chosen is the one after which the next record header (or the end of the buffer) is found. Decoding stops
    /// at a sequence gap, an unknown record type or a truncated record, as the reference implementation does,
    /// because the remaining bytes can no longer be framed; what was decoded before is kept.
    init(decoding bytes: [UInt8]) {
        var reader = ByteReader(bytes)
        var expectedSequence: UInt8?
        do {
            while reader.remaining >= 7 {
                let sequence = try reader.read(UInt8.self)
                let eid = try reader.read(UInt8.self)
                let gid = try reader.read(UInt8.self)
                try reader.skip(4) // timestamp, unused: its origin is unreliable (cdump/radiacode#40)
                guard expectedSequence == nil || expectedSequence == sequence else { break }
                expectedSequence = sequence &+ 1
                let next = sequence &+ 1

                switch (eid, gid) {
                case (0, 0):
                    // Firmware 4.15 sends 16 bytes (real-time flags are a u16, as the device's own data description
                    // says; verified on an RC-103) where the reference decoder reads 15.
                    let size = Self.size(among: [16, 15], in: reader, next: next)
                    let countRate = try reader.readFloat()
                    let doseRate = try reader.readFloat()
                    let countRateError = try reader.read(UInt16.self)
                    let doseRateError = try reader.read(UInt16.self)
                    try reader.skip(size - 12) // flags and real-time flags
                    records.append(.realTime(RealTimeReading(
                        countRate: Double(countRate),
                        countRateError: Double(countRateError) / 10,
                        doseRate: Double(doseRate) * 10_000,
                        doseRateError: Double(doseRateError) / 10
                    )))
                case (0, 1):
                    let countRate = try reader.readFloat()
                    let doseRate = try reader.readFloat()
                    rawReadings.append(RawReading(countRate: Double(countRate), doseRate: Double(doseRate) * 10_000))
                case (0, 2):
                    let count = try reader.read(UInt32.self)
                    let countRate = try reader.readFloat()
                    let doseRate = try reader.readFloat()
                    let doseRateError = try reader.read(UInt16.self)
                    let flags = try reader.read(UInt16.self)
                    doseRateEntries.append(DoseRateEntry(
                        count: Int(count),
                        countRate: Double(countRate),
                        doseRate: Double(doseRate) * 10_000,
                        doseRateError: Double(doseRateError) / 10,
                        flags: flags
                    ))
                case (0, 3):
                    let duration = try reader.read(UInt32.self)
                    let dose = try reader.readFloat()
                    let temperature = try reader.read(UInt16.self)
                    let charge = try reader.read(UInt16.self)
                    try reader.skip(2) // flags
                    records.append(.status(DeviceStatus(
                        temperature: (Double(temperature) - 2000) / 100,
                        batteryLevel: Double(charge) / 100,
                        dose: Double(dose) * 10_000,
                        doseDuration: TimeInterval(duration)
                    )))
                case (0, 4):
                    // The reference reads 16 bytes; firmware 4.15 describes and sends a 6-byte dose counter.
                    try reader.skip(Self.size(among: [6, 16], in: reader, next: next))
                case (0, 5):
                    // Scheduled measurement: 16 bytes in the reference, 19 in firmware 4.15's own description.
                    try reader.skip(Self.size(among: [16, 19], in: reader, next: next))
                case (0, 6), (0, 8), (0, 9):
                    try reader.skip(6) // accelerometer, raw count rate, raw dose rate
                case (0, 7):
                    let mask = reader.peek(1) ?? 0
                    let size = Self.size(among: [DeviceEvent.size(channelMask: mask), 4], in: reader, next: next)
                    events.append(try DeviceEvent(decoding: &reader, size: size))
                case (1, 1), (1, 2), (1, 3):
                    let samples = Int(try reader.read(UInt16.self))
                    try reader.skip(4) // sampling period (ms)
                    try reader.skip(samples * [8, 16, 14][Int(gid) - 1])
                default:
                    return
                }
            }
        } catch {
            // Truncated record: keep what was decoded before it.
        }
    }

    /// The first candidate size after which the buffer ends or a plausible header with the expected sequence
    /// number starts; the first candidate when none fits, so that the sequence check then stops decoding.
    static func size(among candidates: [Int], in reader: ByteReader, next sequence: UInt8) -> Int {
        candidates.first { size in
            if reader.remaining >= size, reader.remaining - size < 7 { return true }
            guard let seq = reader.peek(size), let eid = reader.peek(size + 1), let gid = reader.peek(size + 2) else { return false }
            return seq == sequence && eid <= 1 && gid <= 9
        } ?? candidates[0]
    }
}

extension DeviceEvent {
    /// Sizes of the optional values, in mask bit order: count rate, its error, dose rate, its error, duration,
    /// dose, temperature, battery level (the GRP_Event description in the device configuration).
    private static let channelSizes = [4, 2, 4, 2, 4, 4, 2, 2]

    /// Event code, channel mask and flags, then one value per mask bit. With a zero mask this is the
    /// reference's 4-byte layout.
    static func size(channelMask: UInt8) -> Int {
        4 + channelSizes.indices.reduce(0) { $0 + (channelMask >> $1 & 1 == 1 ? channelSizes[$1] : 0) }
    }

    init(decoding reader: inout ByteReader, size: Int) throws {
        let code = try reader.read(UInt8.self)
        let mask = try reader.read(UInt8.self)
        self.init(code: code, channelMask: mask, flags: try reader.read(UInt16.self))
        guard size == Self.size(channelMask: mask) else {
            try reader.skip(size - 4)
            return
        }
        func has(_ bit: Int) -> Bool { mask >> bit & 1 == 1 }
        if has(0) { countRate = Double(try reader.readFloat()) }
        if has(1) { countRateError = Double(try reader.read(UInt16.self)) / 10 }
        if has(2) { doseRate = Double(try reader.readFloat()) * 10_000 }
        if has(3) { doseRateError = Double(try reader.read(UInt16.self)) / 10 }
        if has(4) { duration = TimeInterval(try reader.read(UInt32.self)) }
        if has(5) { dose = Double(try reader.readFloat()) * 10_000 }
        if has(6) { temperature = (Double(try reader.read(UInt16.self)) - 2000) / 100 }
        if has(7) { batteryLevel = Double(try reader.read(UInt16.self)) / 100 }
    }
}
