import Foundation

/// Whether a background spectrum has been counted long enough for its shape to have settled.
public enum BackgroundStability {
    /// How settled the background must be: a precision target for the count rate of every significant
    /// energy band, and a shortest duration.
    public enum Level: String, CaseIterable, Codable, Sendable {
        /// Every significant band's rate within 10 % (100 counts), after 5 min at least: about 6 min on an
        /// indoor RC-103 background of 13 counts per second, whose weakest significant band (about
        /// 470–850 keV) gets 0.28 counts per second. Enough to subtract from short measurements or
        /// from a strong sample; the background then adds noticeable noise to weak lines.
        case fast
        /// Within 5 % (400 counts), after 10 min at least: about 24 min on the same background. The default.
        case standard
        /// Within 2.5 % (1600 counts), after 30 min at least: about 1 h 35 min on the same background. For long searches
        /// of weak lines, where the background's own noise would otherwise dominate.
        case precise

        /// Relative standard deviation (Poisson) targeted for each significant band's count rate.
        public var relativePrecision: Double {
            switch self {
            case .fast: 0.10
            case .standard: 0.05
            case .precise: 0.025
            }
        }

        /// Counts each significant band needs: the relative precision of N counts is 1/√N.
        public var countsPerBand: Double { 1 / (relativePrecision * relativePrecision) }

        /// Shortest measurement accepted, whatever the count rate: radon and its daughters vary over minutes.
        public var minimumDuration: TimeInterval {
            switch self {
            case .fast: 300
            case .standard: 600
            case .precise: 1800
            }
        }
    }

    /// Bands of equal logarithmic width that the energy range is cut into.
    static let bandCount = 8
    /// Bands holding less than this share of the counts are ignored: they would take hours and weigh little.
    static let minimumShare = 0.02
    /// Shortest duration of the standard level.
    public static let minimumDuration: TimeInterval = Level.standard.minimumDuration

    /// Progress (0…1) towards a stable background at the standard level.
    public static func progress(of spectrum: Spectrum) -> Double {
        progress(of: spectrum, level: .standard)
    }

    /// Progress (0…1) towards a stable background. At 1, the count rate of every energy band holding at least
    /// 2 % of the counts is known within the level's precision (one standard deviation), and the measurement
    /// lasted at least the level's shortest duration.
    public static func progress(of spectrum: Spectrum, level: Level) -> Double {
        guard let bands = significantBands(of: spectrum), let weakest = bands.min() else { return 0 }
        return min(weakest / level.countsPerBand, spectrum.duration / level.minimumDuration, 1)
    }

    /// Time still needed to reach the level, at the count rates measured so far: the longer of what the
    /// slowest significant band needs and what the shortest duration requires. Zero once reached; nil before
    /// any count or time, when no rate is known. The estimate firms up as counts come in.
    public static func remainingTime(of spectrum: Spectrum, level: Level = .standard) -> TimeInterval? {
        guard spectrum.duration > 0, let bands = significantBands(of: spectrum), !bands.isEmpty else { return nil }
        let counting = bands.map { counts in max(level.countsPerBand - counts, 0) / (counts / spectrum.duration) }
        return max(counting.max() ?? 0, level.minimumDuration - spectrum.duration, 0)
    }

    /// One of the energy bands the stability is judged on.
    public struct Band: Equatable, Sendable {
        public let energies: ClosedRange<Double>
        public let counts: Double
        /// False for a band holding less than 2 % of the counts: it is ignored.
        public let isSignificant: Bool

        /// Relative standard deviation (Poisson) of the band's count rate. Nil without counts.
        public var relativePrecision: Double? { counts > 0 ? 1 / counts.squareRoot() : nil }
    }

    /// The bands of `spectrum`, lowest energy first. Nil without counts.
    public static func bands(of spectrum: Spectrum) -> [Band]? {
        let low = max(spectrum.energyRange.lowerBound, PeakFinder.minimumEnergy), high = spectrum.energyRange.upperBound
        guard high > low, low > 0 else { return nil }
        var counts = [Double](repeating: 0, count: bandCount)
        let scale = Double(bandCount) / log(high / low)
        // The last channel collects everything above the range: it is not part of the spectrum.
        for channel in spectrum.counts.indices.dropLast() {
            let energy = spectrum.energy(ofChannel: channel)
            guard energy >= low, energy < high else { continue }
            counts[min(Int(log(energy / low) * scale), bandCount - 1)] += Double(spectrum.counts[channel])
        }
        let total = counts.reduce(0, +)
        guard total > 0 else { return nil }
        let edge = { (index: Int) in low * exp(Double(index) / scale) }
        return counts.indices.map { Band(energies: edge($0)...edge($0 + 1), counts: counts[$0], isSignificant: counts[$0] >= minimumShare * total) }
    }

    /// Counts of the bands holding at least `minimumShare` of the total. Nil without counts.
    private static func significantBands(of spectrum: Spectrum) -> [Double]? {
        bands(of: spectrum)?.filter(\.isSignificant).map(\.counts)
    }
}
