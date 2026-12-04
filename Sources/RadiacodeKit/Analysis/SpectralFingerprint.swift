import Foundation

/// A measured source shape, with its own ambient background removed after grouping in energy.
/// The common band boundaries allow different RC-10x channel calibrations to be compared.
public struct SpectralFingerprint: Sendable {
    public struct Match: Equatable, Sendable {
        public enum Origin: Sendable { case measured, openGamma, calculated, personal }
        public let name: String
        public let origin: Origin
        /// Only a labelled, measured isotope standard can corroborate an isotope identification.
        public let isotopeID: String?
    }

    private let identity: Match?
    let probabilities: [Double]

    // Shared 25–1600 keV interval covered by the RC and HPGe spectra used for inference.
    // Width grows approximately as sqrt(E), like the scintillator's energy resolution.
    static let edges = (0...48).map { i in
        let root = 5 + Double(i) * (40 - 5) / 48
        return root * root
    }

    public init?(name: String, spectrum: Spectrum, background: Spectrum) {
        self.init(name: name, spectrum: spectrum, background: background, origin: .personal, isotopeID: nil)
    }

    init?(name: String, spectrum: Spectrum, background: Spectrum, origin: Match.Origin, isotopeID: String?) {
        guard spectrum.backgroundMismatch(with: background) == nil,
              let source = Self.bands(spectrum), let ambient = Self.bands(background) else { return nil }
        let scale = spectrum.duration / background.duration
        let on = source.reduce(0, +), off = ambient.reduce(0, +)
        guard on - scale * off > 5 * sqrt(on + scale * scale * off) else { return nil }
        let net = zip(source, ambient).map { max(0, $0 - scale * $1) }
        let total = net.reduce(0, +)
        guard total > 0 else { return nil }
        identity = Match(name: name, origin: origin, isotopeID: isotopeID)
        probabilities = net.map { $0 / total }
    }

    /// An alternative ambient environment can explain a change without suggesting an isotope.
    init?(ambient: Spectrum) {
        guard let counts = Self.bands(ambient) else { return nil }
        let total = counts.reduce(0, +)
        guard total > 0 else { return nil }
        identity = nil
        probabilities = counts.map { $0 / total }
    }

    init?(name: String, origin: Match.Origin, isotopeID: String?, weights: [Double]) {
        guard weights.count == Self.edges.count - 1 else { return nil }
        let net = weights.map { max(0, $0) }
        let total = net.reduce(0, +)
        guard total.isFinite, total > 0 else { return nil }
        identity = Match(name: name, origin: origin, isotopeID: isotopeID)
        probabilities = net.map { $0 / total }
    }

    private static func bands(_ spectrum: Spectrum) -> [Double]? {
        let n = spectrum.counts.count
        guard spectrum.duration.isFinite, spectrum.duration > 0, n >= 3 else { return nil }
        func energy(_ c: Double) -> Double { spectrum.a0 + c * (spectrum.a1 + c * spectrum.a2) }
        let last = Double(n) - 1.5 // exclude overflow
        guard spectrum.a1 - spectrum.a2 > 0, spectrum.a1 + 2 * last * spectrum.a2 > 0,
              energy(-0.5) <= edges[0], energy(last) >= edges[edges.count - 1] else { return nil }
        var result = [Double](repeating: 0, count: edges.count - 1)
        var band = 0
        for channel in 0..<(n - 1) {
            let lo = energy(Double(channel) - 0.5), hi = energy(Double(channel) + 0.5)
            while band < result.count, edges[band + 1] <= lo { band += 1 }
            if band == result.count { break }
            var i = band
            while i < result.count, edges[i] < hi {
                let overlap = min(hi, edges[i + 1]) - max(lo, edges[i])
                if overlap > 0 { result[i] += Double(spectrum.counts[channel]) * overlap / (hi - lo) }
                i += 1
            }
        }
        return result
    }

    /// Early lead, independent of the line identifier. Scores describe the shape of the counts
    /// conditional on their total. Compare a background/source mixture to background alone and to
    /// competing labels; a winner that fits poorly is left undecided (e.g. an unknown mixture).
    public static func candidate(for spectrum: Spectrum, background: Spectrum,
                                 personal: [Self] = [], includePublished: Bool = true) -> String? {
        match(for: spectrum, background: background, personal: personal, includePublished: includePublished)?.name
    }

    public static func match(for spectrum: Spectrum, background: Spectrum,
                             personal: [Self] = [], includePublished: Bool = true) -> Match? {
        guard spectrum.backgroundMismatch(with: background) == nil,
              let observed = bands(spectrum), let off = bands(background) else { return nil }
        let total = observed.reduce(0, +), offTotal = off.reduce(0, +)
        let scale = spectrum.duration / background.duration
        guard offTotal >= Double(off.count) * 5, total - scale * offTotal > 3 * sqrt(total + scale * scale * offTotal) else { return nil }

        // Half a count per background band avoids infinite evidence from an empty reference bin.
        let ambient = off.map { ($0 + 0.5) / (offTotal + Double(off.count) / 2) }
        // An ambient spectrum can harden or soften with shielding, location or scattering.
        // Let the background-only model freely change its level in each broad energy region.
        // A template must explain structure within those regions before it can name a source.
        var continuumScore = 0.0
        for start in stride(from: 0, to: observed.count, by: 6) {
            let band = start..<min(start + 6, observed.count)
            let measured = observed[band].reduce(0, +)
            let expected = total * ambient[band].reduce(0, +)
            if measured > 0 { continuumScore += measured * log(measured / expected) }
        }
        var scores: [String: Double] = [:]
        var backgroundScore = continuumScore
        var best = 0.0, residual = Double.infinity, winner: Match?
        let references = (includePublished ? catalogue : []) + personal
        for reference in references {
            // Profile over source fraction. A finite grid also keeps the null comparison stable with few counts.
            for step in 1...32 {
                let fraction = Double(step) / 32
                var score = 0.0, error = 0.0
                for i in observed.indices {
                    let p = max(1e-12, ambient[i] + fraction * (reference.probabilities[i] - ambient[i]))
                    score += observed[i] * log(p / ambient[i])
                    let expected = total * p
                    // Allow for gain, geometry and reference statistics as well as counting noise.
                    let difference = observed[i] - expected
                    error += difference * difference / (1 + expected + pow(0.1 * expected, 2))
                }
                if let identity = reference.identity {
                    let name = identity.name
                    if score > scores[name, default: 0] { scores[name] = score }
                    if score > best {
                        best = score
                        residual = error
                        winner = identity
                    }
                } else {
                    backgroundScore = max(backgroundScore, score)
                }
            }
        }
        guard let winner, best - backgroundScore >= log(1000 * Double(references.count)),
              residual <= 3 * Double(observed.count - 2) else { return nil }
        let competitor = scores.filter { $0.key != winner.name }.values.max() ?? 0
        return best - competitor >= log(20.0) ? winner : nil
    }
}
