import Foundation

/// A peak found in a spectrum.
public struct Peak: Identifiable, Sendable, Equatable {
    public let channel: Int
    public let energy: Double // keV, centroid
    public let netCounts: Double // counts above the local continuum
    public let significance: Double // net counts in standard deviations
    public let fwhm: Double // expected width at this energy, keV
    /// The line this peak most likely comes from, preferring sources identified in the same spectrum.
    public internal(set) var assignment: GammaLine?
    /// Whether `assignment` belongs to an identified source (otherwise it is only the closest line).
    public internal(set) var isConfirmed = false
    public var id: Int { channel }
}

/// A source whose lines are found among the peaks.
public struct IsotopeMatch: Identifiable, Sendable {
    public let source: GammaSource
    public let matchedLines: [GammaLine]
    /// The source's lines inside the detector's energy range.
    public let expectedLines: [GammaLine]
    /// Share of the expected signal that is found (0…1): line intensities weighted by detector efficiency.
    public let score: Double
    /// How convincing the match is, once the other sources found in the spectrum are taken into account.
    public internal(set) var confidence = Confidence.possible
    public var id: String { source.id }

    public enum Confidence: Int, Comparable, Sendable {
        case improbable, possible, probable, highlyProbable
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public var isProbable: Bool { confidence >= .probable }

    /// A source known by a single line below 150 keV: that region is crowded with X-rays and backscatter.
    var isLoneLowLine: Bool { expectedLines.count == 1 && expectedLines[0].energy < 150 }

    /// Most of the expected signal is found, and not through a lone low-energy line.
    var hasMostOfItsSignal: Bool { score >= 0.5 && !isLoneLowLine }
}

public struct SpectrumAnalysis: Sendable {
    public var peaks: [Peak] = [] // by energy
    public var isotopes: [IsotopeMatch] = [] // most convincing first
    /// Template screening of the whole library (see `SourceScreener`). Its detected sources are also in
    /// `isotopes`, at least as probable; probable sources whose lines it finds explained by the detected
    /// ones, or too few, are lowered to possible.
    public var screening = SourceScreening()
    public init() {}
}

public enum SpectrumAnalyzer {
    /// Finds peaks in `spectrum` (minus `background` when given, scaled to the same duration) and the sources
    /// that explain them.
    /// `threshold` is the peak significance required, in σ: 4 by default, 3 to dig for weak peaks at the
    /// price of more false ones.
    /// The sources are identified twice: from the peaks found, and by the template screening, which
    /// recognises a strong source in a short spectrum before its peaks stand out one by one. `holding` are
    /// the sources the screening detected in the previous update of the same sliding spectrum (hysteresis,
    /// see `SourceScreener.screen`).
    public static func analyze(_ spectrum: Spectrum, background: Spectrum? = nil, threshold: Double = PeakFinder.defaultThreshold, holding: Set<String> = []) -> SpectrumAnalysis {
        let (values, variances) = spectrum.netCounts(subtracting: background)
        var analysis = SpectrumAnalysis()
        analysis.peaks = PeakFinder.peaks(values: values, variances: variances, calibration: spectrum, threshold: threshold)
        analysis.isotopes = IsotopeIdentifier.identify(peaks: analysis.peaks, energyRange: spectrum.energyRange)
        analysis.screening = SourceScreener.screen(spectrum, background: background, peaks: analysis.peaks, holding: holding)
        IsotopeIdentifier.include(analysis.screening, in: &analysis.isotopes)
        IsotopeIdentifier.assign(&analysis.peaks, isotopes: analysis.isotopes)
        return analysis
    }
}

public enum Smoothing {
    /// Gaussian smoothing with a standard deviation of `sigma` channels (kernel cut at ±3σ).
    /// Returns the values unchanged when `sigma` is 0.
    public static func gaussian(_ values: [Double], sigma: Double) -> [Double] {
        guard sigma > 0, !values.isEmpty else { return values }
        let radius = Int((3 * sigma).rounded(.up))
        let kernel = (-radius...radius).map { exp(-Double($0 * $0) / (2 * sigma * sigma)) }
        return values.indices.map { index in
            var sum = 0.0, norm = 0.0
            for (offset, weight) in kernel.enumerated() {
                let neighbour = index + offset - radius
                guard values.indices.contains(neighbour) else { continue }
                sum += weight * values[neighbour]
                norm += weight
            }
            return sum / norm
        }
    }

    /// 5-channel triangular moving average (weights 1-2-3-2-1); edges use the neighbours available.
    public static func triangular(_ values: [Double]) -> [Double] {
        let weights: [Double] = [1, 2, 3, 2, 1]
        return values.indices.map { index in
            var sum = 0.0, norm = 0.0
            for (offset, weight) in weights.enumerated() {
                let neighbour = index + offset - 2
                guard values.indices.contains(neighbour) else { continue }
                sum += weight * values[neighbour]
                norm += weight
            }
            return sum / norm
        }
    }
}

public enum PeakFinder {
    static let minimumEnergy = 25.0 // below, the RC-103's threshold and electronic noise dominate
    public static let defaultThreshold = 4.0 // σ
    static let maximumPeaks = 30

    /// For every channel, the counts in a window about 1.2 peak widths wide are compared with the continuum
    /// interpolated linearly from the two side windows. Peaks are the local maxima of that significance
    /// profile above `threshold` σ. Unlike maxima of the raw curve, this does not drift down a falling continuum.
    static func peaks(values: [Double], variances: [Double], calibration: Spectrum, threshold: Double = defaultThreshold) -> [Peak] {
        let windows = values.indices.map { window(around: $0, values: values, variances: variances, calibration: calibration) }

        var found: [Peak] = []
        for channel in values.indices {
            guard let window = windows[channel], window.significance >= threshold else { continue }
            let neighbours = max(0, channel - window.half)...min(values.count - 1, channel + window.half)
            guard neighbours.allSatisfy({ (windows[$0]?.significance ?? 0) <= window.significance }) else { continue }
            let energy = centroid(startingAt: channel, values: values, variances: variances, calibration: calibration)
            found.append(Peak(
                channel: channel,
                energy: energy,
                netCounts: window.net,
                significance: window.significance,
                fwhm: GammaLibrary.fwhm(at: energy)
            ))
        }

        // Keep the most significant peak within each peak width.
        var kept: [Peak] = []
        for peak in found.sorted(by: { $0.significance > $1.significance }) where kept.count < maximumPeaks {
            if kept.allSatisfy({ abs($0.energy - peak.energy) > peak.fwhm }) { kept.append(peak) }
        }
        return kept.sorted { $0.energy < $1.energy }
    }

    private struct Window {
        let half: Int // channels on each side of the centre
        let net: Double
        let significance: Double
        let continuumAtCentre: Double
        let continuumSlope: Double // per channel
    }

    private static func window(around channel: Int, values: [Double], variances: [Double], calibration: Spectrum) -> Window? {
        let energy = calibration.energy(ofChannel: channel)
        let keVPerChannel = calibration.keVPerChannel(at: channel)
        guard energy >= minimumEnergy, keVPerChannel > 0 else { return nil }
        let half = max(1, Int((0.6 * GammaLibrary.fwhm(at: energy) / keVPerChannel).rounded()))
        let side = max(2, half)
        guard channel - half - side >= 0, channel + half + side < values.count else { return nil }

        let centre = (channel - half)...(channel + half)
        let left = (channel - half - side)..<(channel - half)
        let right = (channel + half + 1)...(channel + half + side)
        let leftMean = mean(values, left), rightMean = mean(values, right)
        let width = Double(centre.count)
        // A linear continuum through both side means sums, over the symmetric centre window, to its mid value.
        let continuum = (leftMean + rightMean) / 2
        let net = sum(values, centre) - continuum * width
        let continuumVariance = (sum(variances, left) / square(left.count) + sum(variances, right) / square(right.count)) / 4
        let significance = net / (sum(variances, centre) + width * width * continuumVariance).squareRoot()
        return Window(
            half: half,
            net: net,
            significance: significance,
            continuumAtCentre: continuum,
            continuumSlope: (rightMean - leftMean) / Double(half + side + 1)
        )
    }

    /// Energy centroid of the counts above the linear continuum, re-centring the window until it settles.
    private static func centroid(startingAt channel: Int, values: [Double], variances: [Double], calibration: Spectrum) -> Double {
        var centre = channel
        var energy = calibration.energy(ofChannel: channel)
        for _ in 0..<3 {
            guard let window = window(around: centre, values: values, variances: variances, calibration: calibration) else { break }
            var weight = 0.0, weightedChannel = 0.0
            for c in (centre - window.half)...(centre + window.half) {
                let continuum = window.continuumAtCentre + window.continuumSlope * Double(c - centre)
                let excess = max(values[c] - continuum, 0)
                weight += excess
                weightedChannel += excess * Double(c)
            }
            guard weight > 0 else { break }
            let position = weightedChannel / weight
            let low = Int(position.rounded(.down)), fraction = position - Double(low)
            energy = calibration.energy(ofChannel: low) * (1 - fraction) + calibration.energy(ofChannel: low + 1) * fraction
            let next = Int(position.rounded())
            if next == centre { break }
            centre = next
        }
        return energy
    }

    private static func sum<R: Sequence>(_ values: [Double], _ range: R) -> Double where R.Element == Int {
        range.reduce(0) { $0 + values[$1] }
    }

    private static func mean<R: Collection>(_ values: [Double], _ range: R) -> Double where R.Element == Int {
        sum(values, range) / Double(range.count)
    }

    private static func square(_ value: Int) -> Double { Double(value * value) }
}

enum IsotopeIdentifier {
    /// Greedy explanation of the peaks: the most convincing source is accepted first and claims its peaks;
    /// another source may use a claimed peak only if its own line is closer to it. A source is reported when
    /// its strongest expected line is found and, for multi-line sources, when its lines are found in at least
    /// two distinct peaks, because one peak alone cannot tell neighbouring lines apart.
    static func identify(peaks: [Peak], energyRange: ClosedRange<Double>) -> [IsotopeMatch] {
        let range = max(energyRange.lowerBound, PeakFinder.minimumEnergy)...energyRange.upperBound
        var accepted: [IsotopeMatch] = []
        var remaining = GammaLibrary.sources
        while let best = remaining
            .compactMap({ match($0, peaks: peaks, range: range, accepted: accepted) })
            .max(by: { ranking($0) < ranking($1) }) {
            accepted.append(best)
            remaining.removeAll { $0.id == best.id }
        }
        // Grade the matches. Three lines or more with most of the signal leave little room for a coincidence.
        // A lone low-energy line beside a well-identified source is most likely that source's X-rays or scatter.
        let anotherIsEstablished = accepted.contains(where: \.hasMostOfItsSignal)
        for index in accepted.indices {
            let match = accepted[index]
            accepted[index].confidence = if match.hasMostOfItsSignal {
                match.score >= 0.6 && match.matchedLines.count >= 3 ? .highlyProbable : .probable
            } else if match.score < 0.25 || (match.isLoneLowLine && anotherIsEstablished) {
                .improbable
            } else {
                .possible
            }
        }
        return accepted
    }

    /// Raises the sources the screening detected to at least probable, adding those the peaks missed with
    /// the lines of their supporting groups as matched lines. Lowers to possible or improbable the probable sources whose
    /// lines the screening could test but found explained by the detected sources, or too few: peaks on the
    /// Compton edge or backscatter peak of a strong source, or one source's lines read as another's.
    /// The order stays the most convincing first.
    static func include(_ screening: SourceScreening, in isotopes: inout [IsotopeMatch]) {
        var changed = false
        for index in isotopes.indices where isotopes[index].confidence >= .probable {
            guard let evidence = screening.sources.first(where: { $0.id == isotopes[index].id }), !evidence.isConsistent else { continue }
            // Beside a source the screening detected, such a match is most likely that source read as another;
            // with none detected, it is only too weak to confirm.
            isotopes[index].confidence = screening.detected.isEmpty ? .possible : .improbable
            changed = true
        }
        guard changed || !screening.detected.isEmpty else { return }
        for evidence in screening.detected {
            if let index = isotopes.firstIndex(where: { $0.id == evidence.id }) {
                isotopes[index].confidence = max(isotopes[index].confidence, .probable)
                continue
            }
            let range = max(screening.energyRange.lowerBound, PeakFinder.minimumEnergy)...screening.energyRange.upperBound
            let expected = evidence.source.lines.filter { range.contains($0.energy) }
            let matched = evidence.groups
                .filter { !$0.isShared && $0.significance >= SourceScreener.supportThreshold }
                .flatMap(\.lines)
                .sorted { $0.energy < $1.energy }
            let total = expected.reduce(0) { $0 + weight($1) }
            var match = IsotopeMatch(source: evidence.source, matchedLines: matched, expectedLines: expected,
                                     score: total > 0 ? matched.reduce(0) { $0 + weight($1) } / total : 0)
            match.confidence = .probable
            isotopes.append(match)
        }
        // Stable: within one confidence, the identifier's order is kept.
        isotopes = isotopes.enumerated()
            .sorted { ($0.element.confidence, -$0.offset) > ($1.element.confidence, -$1.offset) }
            .map(\.element)
    }

    /// Labels each peak with a line, preferring the best-ranked identified source, then the closest line.
    static func assign(_ peaks: inout [Peak], isotopes: [IsotopeMatch]) {
        let rank = Dictionary(uniqueKeysWithValues: isotopes.enumerated().map { ($1.id, $0) })
        let probable = Set(isotopes.filter(\.isProbable).map(\.id))
        for index in peaks.indices {
            let energy = peaks[index].energy
            let line = GammaLibrary.candidates(near: energy, limit: .max).min { a, b in
                let rankA = rank[a.sourceID] ?? .max, rankB = rank[b.sourceID] ?? .max
                return rankA != rankB ? rankA < rankB : abs(a.energy - energy) < abs(b.energy - energy)
            }
            peaks[index].assignment = line
            peaks[index].isConfirmed = line.map { probable.contains($0.sourceID) } ?? false
        }
    }

    private static func match(_ source: GammaSource, peaks: [Peak], range: ClosedRange<Double>, accepted: [IsotopeMatch]) -> IsotopeMatch? {
        let expected = source.lines.filter { range.contains($0.energy) }
        guard let strongest = expected.max(by: { weight($0) < weight($1) }) else { return nil }
        let claimedLines = accepted.flatMap(\.matchedLines)
        var matched: [GammaLine] = []
        var peakChannels = Set<Int>()
        for line in expected {
            let usable = peaks.filter { peak in
                let distance = abs(peak.energy - line.energy)
                return distance <= GammaLibrary.searchRadius(at: line.energy)
                    && claimedLines.allSatisfy { abs(peak.energy - $0.energy) > distance || $0.energy == line.energy }
            }
            guard let peak = usable.min(by: { abs($0.energy - line.energy) < abs($1.energy - line.energy) }) else { continue }
            matched.append(line)
            peakChannels.insert(peak.channel)
        }
        guard matched.contains(strongest), expected.count == 1 || peakChannels.count >= 2 else { return nil }
        let score = matched.reduce(0) { $0 + weight($1) } / expected.reduce(0) { $0 + weight($1) }
        return IsotopeMatch(source: source, matchedLines: matched, expectedLines: expected, score: score)
    }

    private static func ranking(_ match: IsotopeMatch) -> (Int, Double, Int) {
        (match.hasMostOfItsSignal ? 1 : 0, match.score, match.matchedLines.count)
    }

    /// How strongly a line should show: its intensity times a rough full-energy efficiency of the
    /// RC-103's small CsI(Tl) crystal, which falls off above ~150 keV.
    static func weight(_ line: GammaLine) -> Double {
        line.intensity * (line.energy <= 150 ? 1 : pow(150 / line.energy, 1.2))
    }
}
