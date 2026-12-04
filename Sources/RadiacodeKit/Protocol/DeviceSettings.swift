// Register ids and setting encodings ported from the radiacode Python library (https://github.com/cdump/radiacode),
// Copyright (c) 2021 Maxim Andreev, MIT License: see LICENSES/radiacode-MIT.txt.

import Foundation

/// Device registers ("VSFR") this package reads or writes.
///
/// A batch read returns each value as a u32 whose low bits hold the register (1, 2 or 4 bytes, per the device's
/// own register description, VS 0x101). The reference library's '3xB' and '2xH' formats take the high bits
/// instead, which read 0 on firmware 4.15: brightness 5 and a bias of 27 083 mV come back as 05 00 00 00 and
/// cb 69 00 00.
public enum DeviceRegister: UInt32, CaseIterable, Sendable {
    case language = 0x0502
    case displayBrightness = 0x0511
    case displayOffTime = 0x0513
    case displayDirection = 0x0515
    case soundTriggers = 0x0520
    case soundOn = 0x0522
    case vibrationTriggers = 0x0530
    case vibrationOn = 0x0531
    case doseRateAlarm1 = 0x8000 // µR/h
    case doseRateAlarm2 = 0x8001 // µR/h
    case doseUnits = 0x8004 // 1 = Sv, 0 = R
    case countRateAlarm1 = 0x8008 // counts per 10 s
    case countRateAlarm2 = 0x8009 // counts per 10 s
    case countUnits = 0x8013 // 1 = cpm, 0 = cps
    case doseAlarm1 = 0x8014 // µR
    case doseAlarm2 = 0x8015 // µR
    case temperature = 0x8024 // °C, float
    case biasVoltage = 0xC000 // mV

    static let playSignal: UInt32 = 0x05E1

    /// Bytes the register holds; floats are 4.
    var size: Int {
        switch self {
        case .language, .displayBrightness, .displayDirection, .soundOn, .vibrationTriggers, .vibrationOn, .doseUnits, .countUnits: 1
        case .soundTriggers, .biasVoltage: 2
        default: 4
        }
    }

    /// The register's value from the u32 a batch read returns.
    func value(from word: UInt32) -> UInt32 {
        size == 4 ? word : word & (1 << (8 * size) - 1)
    }
}

/// What the device signals with sound or vibration. Bits the reference library does not name are kept as read,
/// so that writing back a changed set never clears them.
public struct AlertTriggers: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let buttons = AlertTriggers(rawValue: 1 << 0)
    /// Each detected particle. The reference refuses it for vibration.
    public static let clicks = AlertTriggers(rawValue: 1 << 1)
    public static let doseRateAlarm1 = AlertTriggers(rawValue: 1 << 2)
    public static let doseRateAlarm2 = AlertTriggers(rawValue: 1 << 3)
    public static let doseRateOutOfScale = AlertTriggers(rawValue: 1 << 4)
    public static let doseAlarm1 = AlertTriggers(rawValue: 1 << 5)
    public static let doseAlarm2 = AlertTriggers(rawValue: 1 << 6)
    public static let doseOutOfScale = AlertTriggers(rawValue: 1 << 7)
}

public enum DisplayDirection: UInt32, CaseIterable, Sendable {
    case automatic = 0, right = 1, left = 2
}

/// The screen timeouts the reference library can write. Firmware 4.15 also reports 4 (2 min) and 5 (5 min),
/// which `DeviceSettings.displayOffTime` keeps as read but this package does not write.
public enum DisplayOffTime: UInt32, CaseIterable, Sendable {
    case fiveSeconds = 0, tenSeconds, fifteenSeconds, thirtySeconds

    public var seconds: Int { [5, 10, 15, 30][Int(rawValue)] }
}

public enum DeviceLanguage: Sendable {
    case russian, english
}

/// Units the device shows on its own screen.
public struct DisplayUnits: Equatable, Sendable {
    public var doseInSieverts: Bool // otherwise roentgens
    public var countsPerMinute: Bool // otherwise counts per second

    public init(doseInSieverts: Bool, countsPerMinute: Bool) {
        (self.doseInSieverts, self.countsPerMinute) = (doseInSieverts, countsPerMinute)
    }
}

/// Alarm thresholds in this app's units. The device stores counts per 10 s and µR, and converts with a fixed
/// 1 µSv = 100 µR whatever unit it displays.
public struct AlarmLimits: Equatable, Sendable {
    public var countRate1: Double // cps
    public var countRate2: Double // cps
    public var doseRate1: Double // µSv/h
    public var doseRate2: Double // µSv/h
    public var dose1: Double // µSv
    public var dose2: Double // µSv

    public init(countRate1: Double, countRate2: Double, doseRate1: Double, doseRate2: Double, dose1: Double, dose2: Double) {
        (self.countRate1, self.countRate2, self.doseRate1, self.doseRate2, self.dose1, self.dose2)
            = (countRate1, countRate2, doseRate1, doseRate2, dose1, dose2)
    }

    static let registers: [DeviceRegister] = [
        .countRateAlarm1, .countRateAlarm2, .doseRateAlarm1, .doseRateAlarm2, .doseAlarm1, .doseAlarm2,
    ]

    init?(registers values: [DeviceRegister: UInt32]) {
        guard let cr1 = values[.countRateAlarm1], let cr2 = values[.countRateAlarm2],
              let dr1 = values[.doseRateAlarm1], let dr2 = values[.doseRateAlarm2],
              let ds1 = values[.doseAlarm1], let ds2 = values[.doseAlarm2] else { return nil }
        self.init(
            countRate1: Double(cr1) / 10, countRate2: Double(cr2) / 10,
            doseRate1: Double(dr1) / 100, doseRate2: Double(dr2) / 100,
            dose1: Double(ds1) / 100, dose2: Double(ds2) / 100
        )
    }

    /// Raw register values, rounded as the reference rounds them.
    func registerValues() throws -> [(register: UInt32, value: UInt32)] {
        let scaled: [(DeviceRegister, Double, Double)] = [
            (.countRateAlarm1, countRate1, 10), (.countRateAlarm2, countRate2, 10),
            (.doseRateAlarm1, doseRate1, 100), (.doseRateAlarm2, doseRate2, 100),
            (.doseAlarm1, dose1, 100), (.doseAlarm2, dose2, 100),
        ]
        return try scaled.map { register, value, factor in
            let raw = (value * factor).rounded()
            guard raw.isFinite, raw >= 0, raw <= Double(UInt32.max) else {
                throw RadiacodeError.invalidArgument("seuil \(value)")
            }
            return (register.rawValue, UInt32(raw))
        }
    }
}

/// Threshold ranges the device accepts, from its configuration file (CR_AlarmMin_cps, DR_AlarmMax_rem_h…),
/// converted to this app's units (1 rem = 10⁴ µSv). The reference library does not check them.
public struct AlarmRanges: Equatable, Sendable {
    public var countRate: ClosedRange<Double> // cps
    public var doseRate: ClosedRange<Double> // µSv/h
    public var dose: ClosedRange<Double> // µSv

    public init?(configuration: String) {
        var values: [Substring: Double] = [:]
        for line in configuration.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2, let value = Double(parts[1].trimmingCharacters(in: .whitespaces)) { values[parts[0]] = value }
        }
        func range(_ prefix: String, _ unit: String, scale: Double) -> ClosedRange<Double>? {
            guard let low = values[Substring(prefix + "Min" + unit)], let high = values[Substring(prefix + "Max" + unit)],
                  low <= high else { return nil }
            return low * scale...high * scale
        }
        guard let countRate = range("CR_Alarm", "_cps", scale: 1),
              let doseRate = range("DR_Alarm", "_rem_h", scale: 10_000),
              let dose = range("DS_Alarm", "_rem", scale: 10_000) else { return nil }
        (self.countRate, self.doseRate, self.dose) = (countRate, doseRate, dose)
    }

    public func contains(_ limits: AlarmLimits) -> Bool {
        [limits.countRate1, limits.countRate2].allSatisfy(countRate.contains)
            && [limits.doseRate1, limits.doseRate2].allSatisfy(doseRate.contains)
            && [limits.dose1, limits.dose2].allSatisfy(dose.contains)
    }
}

/// The user-facing settings of the device. A field is nil when the device did not return that register.
public struct DeviceSettings: Equatable, Sendable {
    public var soundEnabled: Bool?
    public var soundTriggers: AlertTriggers?
    public var vibrationEnabled: Bool?
    public var vibrationTriggers: AlertTriggers?
    public var displayBrightness: Int? // 0...9
    /// Index into the device's list of timeouts (VSFR_DISP_OFF_TIME in its configuration): 0 = 5 s, 1 = 10 s,
    /// 2 = 15 s, 3 = 30 s, and on firmware 4.15, 4 = 2 min, 5 = 5 min.
    public var displayOffTime: Int?
    public var displayDirection: DisplayDirection?
    public var units: DisplayUnits?

    public init() {}

    static let registers: [DeviceRegister] = [
        .soundOn, .soundTriggers, .vibrationOn, .vibrationTriggers,
        .displayBrightness, .displayOffTime, .displayDirection, .doseUnits, .countUnits,
    ]

    init(registers values: [DeviceRegister: UInt32]) {
        soundEnabled = values[.soundOn].map { $0 != 0 }
        soundTriggers = values[.soundTriggers].map(AlertTriggers.init)
        vibrationEnabled = values[.vibrationOn].map { $0 != 0 }
        vibrationTriggers = values[.vibrationTriggers].map(AlertTriggers.init)
        displayBrightness = values[.displayBrightness].map(Int.init)
        displayOffTime = values[.displayOffTime].map(Int.init)
        displayDirection = values[.displayDirection].flatMap(DisplayDirection.init)
        if let dose = values[.doseUnits], let count = values[.countUnits] {
            units = DisplayUnits(doseInSieverts: dose != 0, countsPerMinute: count != 0)
        }
    }

    /// Labels of the screen timeouts as the device names them in its configuration, in index order.
    public static func displayOffTimeLabels(inConfiguration configuration: String) -> [String] {
        guard let line = configuration.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix("VSFR_DISP_OFF_TIME=") })
        else { return [] }
        let list = line.dropFirst("VSFR_DISP_OFF_TIME=".count).trimmingCharacters(in: CharacterSet(charactersIn: "\" \r"))
        return list.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

/// Sensor readings that are not in the measurement buffer.
public struct DeviceDiagnostics: Equatable, Sendable {
    public var temperature: Double? // °C
    public var biasVoltage: Double? // V, of the detector's photomultiplier

    static let registers: [DeviceRegister] = [.temperature, .biasVoltage]

    init(registers values: [DeviceRegister: UInt32]) {
        temperature = values[.temperature].map { Double(Float(bitPattern: $0)) }
        biasVoltage = values[.biasVoltage].map { Double($0) / 1000 }
    }
}

/// Boot loader and firmware versions with their build dates (GET_VERSION).
public struct DeviceVersions: Equatable, Sendable {
    public struct Version: Equatable, Sendable {
        public var major: Int
        public var minor: Int
        public var date: String
        public var number: String { "\(major).\(minor)" }
    }

    public var bootLoader: Version
    public var firmware: Version

    /// Boot loader minor, major (u16 each) and date (length-prefixed), then the same for the firmware.
    init(decoding bytes: [UInt8]) throws {
        var reader = ByteReader(bytes)
        func version() throws -> Version {
            let minor = Int(try reader.read(UInt16.self))
            let major = Int(try reader.read(UInt16.self))
            let date = try reader.readString().trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
            return Version(major: major, minor: minor, date: date)
        }
        bootLoader = try version()
        firmware = try version()
    }
}

/// Channel-to-energy calibration as stored by the device (VS.ENERGY_CALIB): E(keV) = a0 + a1·c + a2·c².
public struct EnergyCalibration: Equatable, Sendable {
    public var a0: Double
    public var a1: Double
    public var a2: Double

    init(a0: Double, a1: Double, a2: Double) {
        (self.a0, self.a1, self.a2) = (a0, a1, a2)
    }

    public func energy(ofChannel channel: Int) -> Double {
        let c = Double(channel)
        return a0 + a1 * c + a2 * c * c
    }

    init(decoding bytes: [UInt8]) throws {
        var reader = ByteReader(bytes)
        a0 = Double(try reader.readFloat())
        a1 = Double(try reader.readFloat())
        a2 = Double(try reader.readFloat())
    }
}

/// The microcontroller's unique id (GET_SERIAL): u32 byte count, then u32 groups shown as hexadecimal.
func decodeHardwareSerial(_ bytes: [UInt8]) throws -> String {
    var reader = ByteReader(bytes)
    let length = Int(try reader.read(UInt32.self))
    guard length % 4 == 0, length == reader.remaining else {
        throw RadiacodeError.malformedResponse("identifiant matériel de \(length) octets")
    }
    return try (0..<length / 4).map { _ in String(format: "%08X", try reader.read(UInt32.self)) }.joined(separator: "-")
}

// MARK: - Setting writes

/// Encodings of the setters of the reference library, one register write each unless stated.
extension DeviceRequest {
    static func setSoundEnabled(_ on: Bool) -> DeviceRequest {
        .writeRegister(DeviceRegister.soundOn.rawValue, on ? 1 : 0)
    }

    static func setVibrationEnabled(_ on: Bool) -> DeviceRequest {
        .writeRegister(DeviceRegister.vibrationOn.rawValue, on ? 1 : 0)
    }

    static func setSoundTriggers(_ triggers: AlertTriggers) -> DeviceRequest {
        .writeRegister(DeviceRegister.soundTriggers.rawValue, triggers.rawValue)
    }

    /// The reference refuses to add particle clicks to vibration; a bit already set on the device is kept.
    static func setVibrationTriggers(_ triggers: AlertTriggers, current: AlertTriggers? = nil) throws -> DeviceRequest {
        if triggers.contains(.clicks), current?.contains(.clicks) != true {
            throw RadiacodeError.invalidArgument("clics par vibration")
        }
        return .writeRegister(DeviceRegister.vibrationTriggers.rawValue, triggers.rawValue)
    }

    static func setDisplayBrightness(_ level: Int) throws -> DeviceRequest {
        guard (0...9).contains(level) else { throw RadiacodeError.invalidArgument("luminosité \(level)") }
        return .writeRegister(DeviceRegister.displayBrightness.rawValue, UInt32(level))
    }

    static func setDisplayOffTime(_ time: DisplayOffTime) -> DeviceRequest {
        .writeRegister(DeviceRegister.displayOffTime.rawValue, time.rawValue)
    }

    static func setDisplayDirection(_ direction: DisplayDirection) -> DeviceRequest {
        .writeRegister(DeviceRegister.displayDirection.rawValue, direction.rawValue)
    }

    static func setLanguage(_ language: DeviceLanguage) -> DeviceRequest {
        .writeRegister(DeviceRegister.language.rawValue, language == .english ? 1 : 0)
    }

    /// Vibration and the locator sound.
    static func playSignal() -> DeviceRequest {
        .writeRegister(DeviceRegister.playSignal, 1)
    }

    /// One batch write of the six thresholds, without touching the display units.
    static func setAlarmLimits(_ limits: AlarmLimits) throws -> DeviceRequest {
        .writeRegisters(try limits.registerValues())
    }

    static func setDisplayUnits(_ units: DisplayUnits) -> DeviceRequest {
        .writeRegisters([
            (DeviceRegister.doseUnits.rawValue, units.doseInSieverts ? 1 : 0),
            (DeviceRegister.countUnits.rawValue, units.countsPerMinute ? 1 : 0),
        ])
    }
}
