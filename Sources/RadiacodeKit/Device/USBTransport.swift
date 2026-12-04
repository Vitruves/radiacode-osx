import Foundation
import IOKit
import IOUSBHost

/// Bulk link to the Radiacode's vendor interface: VID 0x0483, PID 0xF123, interface 0,
/// endpoint 0x01 out and 0x81 in. The interface is released when the transport is deallocated.
final class USBTransport {
    private let interface: IOUSBHostInterface
    private let outPipe: IOUSBHostPipe
    private let inPipe: IOUSBHostPipe

    private static let maxPacketSize = 64 // full-speed bulk endpoint
    private static let timeout: TimeInterval = 3

    init() throws {
        // Top-level idVendor/idProduct keys (as built by IOUSBHostInterface's matching helper) match
        // nothing from user space here; IOPropertyMatch does.
        let matching = IOServiceMatching("IOUSBHostInterface") as NSMutableDictionary
        matching[kIOPropertyMatchKey] = ["idVendor": 0x0483, "idProduct": 0xF123, "bInterfaceNumber": 0]
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != IO_OBJECT_NULL else { throw RadiacodeError.notFound }
        defer { IOObjectRelease(service) } // the interface object keeps its own reference

        do {
            interface = try IOUSBHostInterface(__ioService: service, options: [], queue: nil, interestHandler: nil)
            outPipe = try interface.copyPipe(withAddress: 0x01)
            inPipe = try interface.copyPipe(withAddress: 0x81)
        } catch {
            throw Self.describe(error)
        }
        discardStaleInput()
    }

    deinit {
        interface.destroy()
    }

    /// Sends one framed request and returns the response payload, without its 4-byte length prefix.
    func exchange(_ request: [UInt8]) throws -> [UInt8] {
        do {
            try write(request)

            var chunk: [UInt8] = []
            for _ in 0..<3 where chunk.isEmpty { // the device may first send zero-length packets
                chunk = try read(upTo: 256)
            }
            guard chunk.count >= 4 else { throw RadiacodeError.malformedResponse("réponse vide") }

            let length = Int(chunk[0]) | Int(chunk[1]) << 8 | Int(chunk[2]) << 16 | Int(chunk[3]) << 24
            var payload = Array(chunk.dropFirst(4))
            while payload.count < length {
                let more = try read(upTo: length - payload.count)
                guard !more.isEmpty else { throw RadiacodeError.malformedResponse("réponse incomplète") }
                payload += more
            }
            return Array(payload.prefix(length))
        } catch {
            throw Self.describe(error)
        }
    }

    private func write(_ bytes: [UInt8]) throws {
        let buffer = NSMutableData(bytes: bytes, length: bytes.count)
        var sent = 0
        try outPipe.__sendIORequest(with: buffer, bytesTransferred: &sent, completionTimeout: Self.timeout)
        guard sent == bytes.count else { throw RadiacodeError.malformedResponse("envoi incomplet") }
    }

    /// Reads one transfer. The buffer is rounded up to whole packets so a full packet never overflows it.
    private func read(upTo count: Int, timeout: TimeInterval = timeout) throws -> [UInt8] {
        let capacity = (count + Self.maxPacketSize - 1) / Self.maxPacketSize * Self.maxPacketSize
        guard let buffer = NSMutableData(length: capacity) else { throw RadiacodeError.malformedResponse("mémoire") }
        var received = 0
        try inPipe.__sendIORequest(with: buffer, bytesTransferred: &received, completionTimeout: timeout)
        return [UInt8](UnsafeRawBufferPointer(start: buffer.bytes, count: received))
    }

    /// Drops replies left over from an earlier session; stops at the first timeout.
    private func discardStaleInput() {
        for _ in 0..<64 {
            guard (try? read(upTo: 256, timeout: 0.1)) != nil else { return }
        }
    }

    /// Turns IOKit error codes into messages a user can act on.
    private static func describe(_ error: Error) -> Error {
        guard !(error is RadiacodeError) else { return error }
        let code = UInt32(truncatingIfNeeded: (error as NSError).code)
        switch code {
        case 0xE000_02C5: return RadiacodeError.busy // kIOReturnExclusiveAccess
        case 0xE000_02C0, 0xE000_02ED, 0xE000_02EB: return RadiacodeError.disconnected // NoDevice, NotResponding, Aborted
        case 0xE000_02D6: return RadiacodeError.timeout // kIOReturnTimeout
        default: return RadiacodeError.usb(code)
        }
    }
}
