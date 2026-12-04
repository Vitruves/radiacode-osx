import Foundation
@testable import RadiacodeKit

/// SplitMix64: a seeded generator, so that every Monte Carlo test draws the same numbers on every run.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    mutating func uniform() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }

    /// Poisson draw by Knuth's product method, on pieces of mean 30 at most (a sum of independent Poisson
    /// draws is a Poisson draw of the summed mean), which keeps e^(−mean) far from underflow.
    mutating func poisson(_ mean: Double) -> Int {
        var remaining = mean, count = 0
        while remaining > 0 {
            let piece = min(remaining, 30)
            remaining -= piece
            let limit = exp(-piece)
            var product = uniform()
            while product > limit {
                count += 1
                product *= uniform()
            }
        }
        return count
    }
}

/// A crude RC-103 for tests: 1024 channels with the device's calibration, and for every gamma line a
/// photopeak, a Compton continuum up to the Compton edge and a backscatter bump from the surroundings.
/// Its resolution (8.8 % at 662 keV) and efficiency curve differ on purpose from those the analysis
/// assumes, as the real detector's do.
enum SyntheticDetector {
    static let a0 = 3.17, a1 = 2.368, a2 = 0.000323
    static let channels = 1024

    static func energy(ofChannel channel: Int) -> Double {
        let c = Double(channel)
        return a0 + a1 * c + a2 * c * c
    }

    static func fwhm(at energy: Double) -> Double { 0.088 * (661.66 * max(energy, 1)).squareRoot() }

    /// Share of the photons reaching the crystal that leave all their energy in it.
    static func photopeakEfficiency(_ energy: Double) -> Double { 0.6 / (1 + pow(energy / 250, 1.6)) }

    /// Share that interact at all.
    static func totalEfficiency(_ energy: Double) -> Double { min(0.95, photopeakEfficiency(energy) * (1 + pow(energy / 200, 0.9))) }

    /// Expected counts per channel for photons of the given energies and rates (photons per second reaching
    /// the crystal), over `duration`. `drift` maps a deposited energy to the energy the device reports.
    static func expected(lines: [(energy: Double, rate: Double)], duration: TimeInterval, drift: (Double) -> Double = { $0 }) -> [Double] {
        var counts = [Double](repeating: 0, count: channels)
        for channel in 0..<(channels - 1) {
            let e = energy(ofChannel: channel), width = a1 + 2 * a2 * Double(channel)
            var density = 0.0
            for line in lines {
                let photons = line.rate * duration
                let peak = photopeakEfficiency(line.energy), total = totalEfficiency(line.energy)
                let reported = drift(line.energy)
                let sigma = fwhm(at: line.energy) / 2.3548
                density += photons * peak * gaussian(e, reported, sigma)
                // Compton plateau from 20 keV to the edge, its edge blurred by the resolution.
                let backscatter = line.energy / (1 + 2 * line.energy / 511)
                let edge = drift(line.energy - backscatter)
                let plateau = photons * (total - peak) / max(edge - 20, 1)
                density += e > 20 ? plateau * 0.5 * erfc((e - edge) / (sigma * 2.squareRoot())) : 0
                // Photons scattered back into the crystal by what surrounds it.
                density += photons * 0.03 * total * gaussian(e, drift(backscatter), 1.5 * fwhm(at: backscatter) / 2.3548)
            }
            counts[channel] = density * width
        }
        return counts
    }

    /// Natural background in the shape of a real RC-103 indoor background (12.8 counts per second),
    /// as counts per keV per second at a few energies, interpolated logarithmically.
    static func background(duration: TimeInterval) -> [Double] {
        let table: [(Double, Double)] = [
            (15, 0.027), (37, 0.034), (65, 0.082), (100, 0.089), (140, 0.050), (180, 0.031), (250, 0.0124),
            (350, 0.0036), (500, 0.0013), (700, 0.00065), (900, 0.00032), (1150, 0.00019), (1450, 0.00012),
            (1800, 0.00004), (2200, 0.00003), (2600, 0.00001), (2800, 0.00001),
        ]
        return (0..<channels).map { channel in
            guard channel < channels - 1 else { return 0 }
            let e = energy(ofChannel: channel), width = a1 + 2 * a2 * Double(channel)
            let upper = table.firstIndex { $0.0 >= e } ?? table.count - 1
            let lower = max(upper - 1, 0)
            let (e0, d0) = table[lower], (e1, d1) = table[max(upper, 1)]
            let t = min(max((e - e0) / (e1 - e0), 0), 1)
            return exp(log(d0) + t * (log(d1) - log(d0))) * width * duration
        }
    }

    /// A Poisson draw of `expected` counts.
    static func spectrum(_ expected: [Double], duration: TimeInterval, generator: inout SeededGenerator) -> Spectrum {
        Spectrum(duration: duration, a0: a0, a1: a1, a2: a2, counts: expected.map { generator.poisson($0) })
    }

    /// The expected counts themselves, rounded: a noiseless spectrum.
    static func noiseless(_ expected: [Double], duration: TimeInterval) -> Spectrum {
        Spectrum(duration: duration, a0: a0, a1: a1, a2: a2, counts: expected.map { Int($0.rounded()) })
    }

    /// Photon rates of a library source's lines for `decays` per second, plus optional extra lines (X-rays).
    static func lines(of sourceID: String, decays: Double, extra: [(Double, Double)] = []) -> [(energy: Double, rate: Double)] {
        (GammaLibrary.source(id: sourceID)?.lines ?? []).map { ($0.energy, $0.intensity * decays) } + extra.map { ($0.0, $0.1 * decays) }
    }

    /// Lead, bismuth and thallium K X-rays that follow the thorium chain's decays (rounded yields).
    static let thoriumXRays: [(Double, Double)] = [(74.97, 0.10), (77.11, 0.17), (87.3, 0.06)]

    /// The device's error seen on the real RC-103: right at low energy, about 1.3 % low at 2.6 MeV.
    static func drift(_ energy: Double) -> Double { energy - 0.006 * energy - 0.000_002_5 * energy * energy }

    static func add(_ a: [Double], _ b: [Double]) -> [Double] { zip(a, b).map(+) }

    private static func gaussian(_ x: Double, _ centre: Double, _ sigma: Double) -> Double {
        let u = (x - centre) / sigma
        return abs(u) > 8 ? 0 : exp(-u * u / 2) / (sigma * (2 * Double.pi).squareRoot())
    }
}
