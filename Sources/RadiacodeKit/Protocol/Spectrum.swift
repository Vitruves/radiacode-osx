// Spectrum encoding ported from the radiacode Python library (https://github.com/cdump/radiacode),
// Copyright (c) 2021 Maxim Andreev, MIT License: see LICENSES/radiacode-MIT.txt.

import Foundation

/// An energy spectrum as accumulated by the device: counts per channel and the channel-to-energy calibration.
public struct Spectrum: Codable, Equatable, Sendable {
    public var duration: TimeInterval
    /// Energy calibration: E(keV) = a0 + a1·channel + a2·channel².
    public var a0: Double
    public var a1: Double
    public var a2: Double
    public var counts: [Int]

    public init(duration: TimeInterval, a0: Double, a1: Double, a2: Double, counts: [Int]) {
        (self.duration, self.a0, self.a1, self.a2, self.counts) = (duration, a0, a1, a2, counts)
    }

    public var total: Int { counts.reduce(0, +) }

    public var energyCalibration: EnergyCalibration { EnergyCalibration(a0: a0, a1: a1, a2: a2) }

    public enum BackgroundMismatch: Equatable, Sendable {
        case channelCount, calibration, duration
    }

    /// Channel-by-channel subtraction needs the same native energy grid and a timed reference.
    public func backgroundMismatch(with background: Spectrum) -> BackgroundMismatch? {
        guard !counts.isEmpty, counts.count == background.counts.count else { return .channelCount }
        guard energyCalibration == background.energyCalibration else { return .calibration }
        guard background.duration.isFinite, background.duration > 0 else { return .duration }
        return nil
    }

    /// Mean count rate over the measurement, in counts per second.
    public var countRate: Double { duration > 0 ? Double(total) / duration : 0 }

    public func energy(ofChannel channel: Int) -> Double {
        let c = Double(channel)
        return a0 + a1 * c + a2 * c * c
    }

    /// Width of one channel in keV at `channel` (derivative of the calibration).
    public func keVPerChannel(at channel: Int) -> Double {
        a1 + 2 * a2 * Double(channel)
    }

    public var energyRange: ClosedRange<Double> {
        guard !counts.isEmpty else { return 0...0 }
        let first = energy(ofChannel: 0), last = energy(ofChannel: counts.count - 1)
        return min(first, last)...max(first, last)
    }

    /// Counts with a background removed after scaling it to this measurement's duration, and each value's
    /// variance (Poisson). Without a usable background, returns the raw counts.
    public func netCounts(subtracting background: Spectrum?) -> (values: [Double], variances: [Double]) {
        let raw = counts.map(Double.init)
        guard let background, backgroundMismatch(with: background) == nil else {
            return (raw, raw.map { max($0, 1) })
        }
        let scale = duration / background.duration
        let values = zip(raw, background.counts).map { $0 - scale * Double($1) }
        let variances = zip(raw, background.counts).map { max($0 + scale * scale * Double($1), 1) }
        return (values, variances)
    }

    /// What was accumulated since `earlier`, a previous reading of the same measurement.
    /// Nil when nothing was added or the spectrum was reset in between.
    public func added(since earlier: Spectrum) -> Spectrum? {
        guard duration > earlier.duration, counts.count == earlier.counts.count else { return nil }
        var delta: [Int] = []
        delta.reserveCapacity(counts.count)
        for (now, before) in zip(counts, earlier.counts) {
            guard now >= before else { return nil }
            delta.append(now - before)
        }
        return Spectrum(duration: duration - earlier.duration, a0: a0, a1: a1, a2: a2, counts: delta)
    }

    /// Decodes VS.SPECTRUM. `formatVersion` is the device's SpecFormatVersion: 0 stores raw u32 counts,
    /// 1 stores run-length groups of deltas.
    init(decoding bytes: [UInt8], formatVersion: Int) throws {
        var reader = ByteReader(bytes)
        duration = TimeInterval(try reader.read(UInt32.self))
        a0 = Double(try reader.readFloat())
        a1 = Double(try reader.readFloat())
        a2 = Double(try reader.readFloat())
        switch formatVersion {
        case 0:
            counts = []
            while reader.remaining > 0 { counts.append(Int(try reader.read(UInt32.self))) }
        case 1:
            counts = try Self.decodeRunLength(&reader)
        default:
            throw RadiacodeError.malformedResponse("format de spectre \(formatVersion) inconnu")
        }
    }

    /// Each u16 header holds a group size (12 bits) and a value width (4 bits). Width 0 means zero, width 1
    /// an absolute byte; wider values are signed deltas from the previous count.
    private static func decodeRunLength(_ reader: inout ByteReader) throws -> [Int] {
        var counts: [Int] = []
        var last = 0
        while reader.remaining > 0 {
            let header = try reader.read(UInt16.self)
            let width = Int(header & 0x0F)
            for _ in 0..<Int((header >> 4) & 0x0FFF) {
                switch width {
                case 0: last = 0
                case 1: last = Int(try reader.read(UInt8.self))
                case 2: last += Int(try reader.read(Int8.self))
                case 3: last += Int(try reader.read(Int16.self))
                case 4:
                    let low = Int(try reader.read(UInt16.self))
                    let high = Int(try reader.read(Int8.self))
                    last += (high << 16) | low
                case 5: last += Int(try reader.read(Int32.self))
                default: throw RadiacodeError.malformedResponse("encodage de spectre \(width) inconnu")
                }
                counts.append(last)
            }
        }
        return counts
    }
}
