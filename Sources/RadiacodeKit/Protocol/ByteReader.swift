import Foundation

/// Sequential little-endian reader over a device response.
struct ByteReader {
    private let bytes: [UInt8]
    private var position = 0

    init<S: Sequence>(_ bytes: S) where S.Element == UInt8 {
        self.bytes = Array(bytes)
    }

    var remaining: Int { bytes.count - position }

    /// The byte `offset` bytes ahead of the read position, without consuming anything.
    func peek(_ offset: Int) -> UInt8? {
        position + offset < bytes.count ? bytes[position + offset] : nil
    }

    mutating func read<T: FixedWidthInteger>(_: T.Type = T.self) throws -> T {
        let size = MemoryLayout<T>.size
        try require(size)
        var raw: UInt64 = 0
        for index in 0..<size {
            raw |= UInt64(bytes[position + index]) << (8 * index)
        }
        position += size
        return T(truncatingIfNeeded: raw)
    }

    mutating func readFloat() throws -> Float {
        Float(bitPattern: try read(UInt32.self))
    }

    mutating func readBytes(_ count: Int) throws -> [UInt8] {
        try require(count)
        defer { position += count }
        return Array(bytes[position..<position + count])
    }

    mutating func skip(_ count: Int) throws {
        try require(count)
        position += count
    }

    /// A string prefixed by its one-byte length.
    mutating func readString() throws -> String {
        let length = Int(try read(UInt8.self))
        return String(decoding: try readBytes(length), as: UTF8.self)
    }

    mutating func readRest() -> [UInt8] {
        defer { position = bytes.count }
        return Array(bytes[position...])
    }

    private func require(_ count: Int) throws {
        guard count <= remaining else {
            throw RadiacodeError.malformedResponse("\(count) octets attendus, \(remaining) reçus")
        }
    }
}

extension Array where Element == UInt8 {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
