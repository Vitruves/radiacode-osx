// Command set ported from the radiacode Python library (https://github.com/cdump/radiacode),
// Copyright (c) 2021 Maxim Andreev, MIT License: see LICENSES/radiacode-MIT.txt.

import Foundation

/// An open session with a Radiacode over USB. Not thread-safe: use it from a single queue.
/// The USB interface is released when the session is deallocated.
public final class RadiacodeDevice {
    public struct Info: Equatable, Sendable {
        public var serialNumber: String
        public var firmware: String
    }

    public private(set) var info = Info(serialNumber: "", firmware: "")
    private let transport: USBTransport
    private var sequence: UInt8 = 0
    private var spectrumFormat = 0

    private enum Register {
        static let deviceTime: UInt32 = 0x0504
        static let doseReset: UInt32 = 0x8007
    }

    /// Opens the first Radiacode found on USB and runs the connection handshake.
    public init() throws {
        transport = try USBTransport()
        try execute(DeviceRequest(command: .setExchange, arguments: [0x01, 0xFF, 0x12, 0xFF]))
        try setClock(to: Date())
        try write(.writeRegister(Register.deviceTime, 0), "écriture de l'heure de l'appareil")

        let firmware = try readVersions().firmware
        guard firmware.major > 4 || (firmware.major == 4 && firmware.minor >= 8) else {
            throw RadiacodeError.unsupportedFirmware(firmware.number)
        }
        spectrumFormat = Self.spectrumFormat(inConfiguration: try readConfiguration())
        let serialNumber = String(decoding: try readString(.serialNumber), as: UTF8.self)
        info = Info(serialNumber: serialNumber, firmware: firmware.number)
    }

    // MARK: - Measurements

    /// Measurements recorded since the previous call. Every reader drains the same buffer, so a phone
    /// connected over Bluetooth at the same time takes some of the records.
    public func readDataBuffer() throws -> [DeviceRecord] {
        try readDataBufferContents().records
    }

    /// Everything recorded since the previous read: measurements, dose-rate history and events. Drains the
    /// buffer like `readDataBuffer()`, so call one or the other.
    public func readDataBufferContents() throws -> DataBuffer {
        DataBuffer(decoding: try readString(.dataBuffer))
    }

    /// The spectrum accumulated since the last reset.
    public func readSpectrum() throws -> Spectrum {
        try Spectrum(decoding: try readString(.spectrum), formatVersion: spectrumFormat)
    }

    /// The spectrum accumulated since power-on (SPEC_ACCUM), unaffected by spectrum resets.
    public func readAccumulatedSpectrum() throws -> Spectrum {
        try Spectrum(decoding: try readString(.accumulatedSpectrum), formatVersion: spectrumFormat)
    }

    public func resetSpectrum() throws {
        let reply = try execute(DeviceRequest(command: .writeString, arguments: DeviceRequest.littleEndian([VirtualString.spectrum.rawValue, 0])))
        guard Self.returnCode(reply) == 1 else { throw RadiacodeError.rejected("réinitialisation du spectre") }
    }

    public func resetDose() throws {
        let reply = try execute(DeviceRequest(command: .writeRegister, arguments: DeviceRequest.littleEndian([Register.doseReset])))
        guard Self.returnCode(reply) == 1 else { throw RadiacodeError.rejected("réinitialisation de la dose") }
    }

    // MARK: - Identity and state

    public func readVersions() throws -> DeviceVersions {
        try DeviceVersions(decoding: try execute(DeviceRequest(command: .getVersion)))
    }

    /// The microcontroller's unique id, as hexadecimal groups.
    public func readHardwareSerial() throws -> String {
        try decodeHardwareSerial(try execute(DeviceRequest(command: .getSerial)))
    }

    /// The device's status word (GET_STATUS); its bits are not documented.
    public func readStatusFlags() throws -> UInt32 {
        var reader = ByteReader(try execute(DeviceRequest(command: .getStatus)))
        return try reader.read(UInt32.self)
    }

    /// The device's configuration file (CP1251 text): limits, defaults, data layouts.
    public func readConfiguration() throws -> String {
        String(bytes: try readString(.configuration), encoding: .windowsCP1251) ?? ""
    }

    /// The device's text log (VS.TEXT_MESSAGE); on firmware 4.15, internal diagnostics.
    public func readTextMessage() throws -> String {
        String(decoding: try readString(.textMessage), as: UTF8.self)
    }

    public func readEnergyCalibration() throws -> EnergyCalibration {
        try EnergyCalibration(decoding: try readString(.energyCalibration))
    }

    /// Values of the registers the device could read; the others are left out (some, such as the
    /// accelerometer on an RC-103, are never readable).
    public func readRegisters(_ registers: [DeviceRegister]) throws -> [DeviceRegister: UInt32] {
        guard (1...32).contains(registers.count) else { throw RadiacodeError.invalidArgument("\(registers.count) registres") }
        let ids = registers.map(\.rawValue)
        let words = try DeviceRequest.decodeRegisters(try execute(.readRegisters(ids)), requested: ids)
        return Dictionary(uniqueKeysWithValues: registers.compactMap { register in
            words[register.rawValue].map { (register, register.value(from: $0)) }
        })
    }

    public func readSettings() throws -> DeviceSettings {
        DeviceSettings(registers: try readRegisters(DeviceSettings.registers))
    }

    public func readAlarmLimits() throws -> AlarmLimits {
        guard let limits = AlarmLimits(registers: try readRegisters(AlarmLimits.registers)) else {
            throw RadiacodeError.malformedResponse("seuils d'alarme illisibles")
        }
        return limits
    }

    public func readDiagnostics() throws -> DeviceDiagnostics {
        DeviceDiagnostics(registers: try readRegisters(DeviceDiagnostics.registers))
    }

    // MARK: - Settings
    // Each writes device settings only, never measurements, and throws `rejected` unless the device confirms.

    public func setSoundEnabled(_ on: Bool) throws {
        try write(.setSoundEnabled(on), "son")
    }

    public func setVibrationEnabled(_ on: Bool) throws {
        try write(.setVibrationEnabled(on), "vibreur")
    }

    public func setSoundTriggers(_ triggers: AlertTriggers) throws {
        try write(.setSoundTriggers(triggers), "événements sonores")
    }

    /// Particle clicks cannot be added to vibration (the reference refuses them); a bit the device already
    /// has is written back unchanged.
    public func setVibrationTriggers(_ triggers: AlertTriggers) throws {
        let current = triggers.contains(.clicks) ? try readSettings().vibrationTriggers : nil
        try write(try .setVibrationTriggers(triggers, current: current), "événements du vibreur")
    }

    public func setDisplayBrightness(_ level: Int) throws {
        try write(try .setDisplayBrightness(level), "luminosité")
    }

    public func setDisplayOffTime(_ time: DisplayOffTime) throws {
        try write(.setDisplayOffTime(time), "extinction de l'écran")
    }

    public func setDisplayDirection(_ direction: DisplayDirection) throws {
        try write(.setDisplayDirection(direction), "orientation de l'écran")
    }

    public func setLanguage(_ language: DeviceLanguage) throws {
        try write(.setLanguage(language), "langue")
    }

    /// Makes the device vibrate and play its locator sound.
    public func playSignal() throws {
        try write(.playSignal(), "signal sonore")
    }

    public func setAlarmLimits(_ limits: AlarmLimits) throws {
        let reply = try execute(try .setAlarmLimits(limits))
        guard DeviceRequest.batchWriteSucceeded(reply, count: AlarmLimits.registers.count) else {
            throw RadiacodeError.rejected("seuils d'alarme")
        }
    }

    public func setDisplayUnits(_ units: DisplayUnits) throws {
        guard DeviceRequest.batchWriteSucceeded(try execute(.setDisplayUnits(units)), count: 2) else {
            throw RadiacodeError.rejected("unités affichées")
        }
    }

    // MARK: - Exchange

    /// Sends one request and returns the reply after checking that it echoes the request header.
    @discardableResult
    private func execute(_ request: DeviceRequest) throws -> [UInt8] {
        let header = DeviceRequest.header(request.command, sequence: sequence)
        let framed = request.framed(sequence: sequence)
        sequence = (sequence + 1) % 32

        var response = ByteReader(try transport.exchange(framed))
        let echoed = try response.readBytes(4)
        guard echoed == header else {
            throw RadiacodeError.malformedResponse("en-tête \(hex(echoed)) au lieu de \(hex(header))")
        }
        return response.readRest()
    }

    private func write(_ request: DeviceRequest, _ what: String) throws {
        guard DeviceRequest.writeSucceeded(try execute(request)) else { throw RadiacodeError.rejected(what) }
    }

    private func readString(_ id: VirtualString) throws -> [UInt8] {
        var response = ByteReader(try execute(.readString(id)))
        let status = try response.read(UInt32.self)
        let length = Int(try response.read(UInt32.self))
        guard status == 1 else { throw RadiacodeError.rejected("lecture de \(id)") }
        var payload = response.readRest()
        if payload.count == length + 1, payload.last == 0 { payload.removeLast() } // some firmwares append a NUL
        guard payload.count == length else {
            throw RadiacodeError.malformedResponse("\(id) : \(payload.count) octets au lieu de \(length)")
        }
        return payload
    }

    private func setClock(to date: Date) throws {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let fields = [c.day!, c.month!, c.year! - 2000, 0, c.second!, c.minute!, c.hour!, 0]
        try execute(DeviceRequest(command: .setTime, arguments: fields.map { UInt8(truncatingIfNeeded: $0) }))
    }

    private static func returnCode(_ reply: [UInt8]) -> UInt32? {
        var reader = ByteReader(reply)
        return try? reader.read(UInt32.self)
    }

    /// SpecFormatVersion from the device configuration; 0 when absent.
    static func spectrumFormat(inConfiguration configuration: String) -> Int {
        let line = configuration.split(whereSeparator: \.isNewline).first { $0.hasPrefix("SpecFormatVersion") }
        let value = line?.split(separator: "=").last?.trimmingCharacters(in: .whitespaces)
        return value.flatMap { Int($0) } ?? 0
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
