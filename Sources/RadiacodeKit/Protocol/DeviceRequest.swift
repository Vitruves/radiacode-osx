// Command set ported from the radiacode Python library (https://github.com/cdump/radiacode),
// Copyright (c) 2021 Maxim Andreev, MIT License: see LICENSES/radiacode-MIT.txt.

import Foundation

enum DeviceCommand: UInt16 {
    case getStatus = 0x0005
    case setExchange = 0x0007
    case getVersion = 0x000A
    case getSerial = 0x000B
    case writeRegister = 0x0825 // WR_VIRT_SFR
    case readString = 0x0826 // RD_VIRT_STRING
    case writeString = 0x0827 // WR_VIRT_STRING
    case readRegisters = 0x082A // RD_VIRT_SFR_BATCH
    case writeRegisters = 0x082B // WR_VIRT_SFR_BATCH
    case setTime = 0x0A04
}

/// Named device buffers ("virtual strings").
enum VirtualString: UInt32 {
    case configuration = 0x002
    case serialNumber = 0x008
    case textMessage = 0x00F
    case dataBuffer = 0x100
    case spectrum = 0x200
    case energyCalibration = 0x202
    case accumulatedSpectrum = 0x205
}

/// One command and its arguments, before framing.
struct DeviceRequest: Equatable {
    var command: DeviceCommand
    var arguments: [UInt8] = []

    /// u16 command, u8 0, u8 sequence (0x80 + n mod 32). The reply starts with the same 4 bytes.
    static func header(_ command: DeviceCommand, sequence: UInt8) -> [UInt8] {
        var header: [UInt8] = []
        header.appendLittleEndian(command.rawValue)
        return header + [0, 0x80 + sequence % 32]
    }

    /// u32 length of what follows, header, arguments.
    func framed(sequence: UInt8) -> [UInt8] {
        let header = Self.header(command, sequence: sequence)
        var bytes: [UInt8] = []
        bytes.appendLittleEndian(UInt32(header.count + arguments.count))
        return bytes + header + arguments
    }

    static func readString(_ id: VirtualString) -> DeviceRequest {
        DeviceRequest(command: .readString, arguments: littleEndian([id.rawValue]))
    }

    /// The register id, then its value as a u32 (the reference packs every written value as '<I').
    static func writeRegister(_ register: UInt32, _ value: UInt32) -> DeviceRequest {
        DeviceRequest(command: .writeRegister, arguments: littleEndian([register, value]))
    }

    /// u32 count, then the register ids.
    static func readRegisters(_ registers: [UInt32]) -> DeviceRequest {
        DeviceRequest(command: .readRegisters, arguments: littleEndian([UInt32(registers.count)] + registers))
    }

    /// u32 count, the register ids, then their values.
    static func writeRegisters(_ values: [(register: UInt32, value: UInt32)]) -> DeviceRequest {
        let words = [UInt32(values.count)] + values.map(\.register) + values.map(\.value)
        return DeviceRequest(command: .writeRegisters, arguments: littleEndian(words))
    }

    static func littleEndian(_ values: [UInt32]) -> [UInt8] {
        var bytes: [UInt8] = []
        values.forEach { bytes.appendLittleEndian($0) }
        return bytes
    }
}

// MARK: - Replies

extension DeviceRequest {
    /// A register write succeeded when the device answers return code 1 and nothing more.
    static func writeSucceeded(_ reply: [UInt8]) -> Bool {
        var reader = ByteReader(reply)
        return (try? reader.read(UInt32.self)) == 1 && reader.remaining == 0
    }

    /// A batch write answers a bit mask of the registers written: all of them must be set.
    static func batchWriteSucceeded(_ reply: [UInt8], count: Int) -> Bool {
        var reader = ByteReader(reply)
        return (try? reader.read(UInt32.self)) == UInt32((1 << count) - 1)
    }

    /// A batch read answers a bit mask of the registers it could read, then one u32 per set bit only (verified
    /// on firmware 4.15). Registers left out of the mask are left out of the result.
    static func decodeRegisters(_ reply: [UInt8], requested registers: [UInt32]) throws -> [UInt32: UInt32] {
        var reader = ByteReader(reply)
        let mask = try reader.read(UInt32.self)
        var values: [UInt32: UInt32] = [:]
        for (index, register) in registers.enumerated() where mask >> index & 1 == 1 {
            values[register] = try reader.read(UInt32.self)
        }
        guard reader.remaining == 0 else {
            throw RadiacodeError.malformedResponse("\(reader.remaining) octets de trop après les registres")
        }
        return values
    }
}
