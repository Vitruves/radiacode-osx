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
    /// Set for a peak no identified source has a line for, when a strong line of one of them leaves a
    /// feature there: the peak is then a by-product of that line, not a line of something else.
    public internal(set) var artefact: PeakArtefact?
    public var id: Int { channel }
}

/// What a strong gamma line leaves elsewhere in the spectrum besides its own peak.
public struct PeakArtefact: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// Photons turned back towards the crystal by what surrounds it: E / (1 + 2E / 511 keV).
        case backscatter
        /// The most energy a photon can leave in one Compton scattering: the line minus its backscatter energy.
        case comptonEdge
        /// Pair production above 1022 keV, with one or both annihilation photons leaving the crystal.
        case singleEscape, doubleEscape

        /// How far from its expected energy the peak search may place the feature, keV. Peaks sit where they
        /// should, within half a width. A Compton edge is a step blurred by the resolution: what the search
        /// finds is its shoulder, up to three quarters of a width below the edge itself.
        func tolerance(at energy: Double) -> ClosedRange<Double> {
            let width = GammaLibrary.fwhm(at: energy)
            return self == .comptonEdge ? (-0.75 * width)...(0.25 * width) : (-0.5 * width)...(0.5 * width)
        }
    }

    public let kind: Kind
    /// The line that makes it.
    public let line: GammaLine
    /// Where the feature is expected, keV.
    public let energy: Double

    /// The features of a line at `energy`.
    static func energies(of energy: Double) -> [(Kind, Double)] {
        let mass = SourceScreener.electronMass
        let backscatter = energy / (1 + 2 * energy / mass)
        var result: [(Kind, Double)] = [(.backscatter, backscatter), (.comptonEdge, energy - backscatter)]
        if energy > 2 * mass { result += [(.singleEscape, energy - mass), (.doubleEscape, energy - 2 * mass)] }
        return result
    }
}

/// A source whose lines are found among the peaks.
public struct IsotopeMatch: Identifiable, Sendable {
    public let source: GammaSource
    /// Lines found: on a detected peak, or at 3 σ in the fit of the source's whole pattern.
    public internal(set) var matchedLines: [GammaLine]
    /// The source's lines inside the detector's energy range.
    public let expectedLines: [GammaLine]
    /// Share of the expected signal that is found (0…1): line intensities weighted by detector efficiency.
    public internal(set) var score: Double
    /// Significance (σ) of each matched line, by line id: that of the peak it falls on, or of its group in
    /// the pattern fit when that is higher. Lines the detector merges share one value.
    public internal(set) var lineSignificance: [GammaLine.ID: Double] = [:]
    /// The source's companion X-rays that fall on a detected peak (see `GammaSource.xrays`).
    public internal(set) var matchedXRays: [GammaLine] = []
    /// How convincing the match is, once the other sources found in the spectrum are taken into account.
    public internal(set) var confidence = Confidence.possible
    public var id: String { source.id }

    public enum Confidence: Int, Comparable, Sendable {
        case improbable, possible, probable, highlyProbable, present
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public var isProbable: Bool { confidence >= .probable }

    /// How strongly `line` should show next to the source's strongest expected line (0…1): intensity times
    /// the detector's rough efficiency.
    public func expectedStrength(of line: GammaLine) -> Double {
        let strongest = expectedLines.map(IsotopeIdentifier.weight).max() ?? 0
        return strongest > 0 ? min(IsotopeIdentifier.weight(line) / strongest, 1) : 0
    }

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
    /// Set when the low-energy peak of the uranium series sits too high for radium daughters alone.
    public var uraniumParent: UraniumParentHint?
    public init() {}

    /// Concordance on this same acquisition, not independent probabilities. Require two resolved,
    /// unshared line groups and the normal detection threshold even if hysteresis held the source.
    public mutating func corroborate(with reference: SpectralFingerprint.Match?, excessPeaks: [Peak]) {
        guard let id = reference?.isotopeID,
              let evidence = screening.detected.first(where: { $0.id == id }),
              evidence.significance >= screening.threshold, evidence.supportingGroups >= 2,
              let index = isotopes.firstIndex(where: { $0.id == id && $0.isProbable }) else { return }
        // Count distinct peaks above ambient, emitted by the named nuclide. Daughter lines alone
        // cannot establish that their parent is present.
        let groups = evidence.groups.filter {
            !$0.isShared && $0.significance >= SourceScreener.supportThreshold && $0.lines.first?.emitter == id
        }
        let peaks = groups.compactMap { group in
            excessPeaks.filter { abs($0.energy - group.energy) <= GammaLibrary.searchRadius(at: group.energy) }
                .min { abs($0.energy - group.energy) < abs($1.energy - group.energy) }?.id
        }
        guard Set(peaks).count >= 2 else { return }
        var present = isotopes.remove(at: index)
        present.confidence = .present
        isotopes.insert(present, at: 0)
    }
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
        IsotopeIdentifier.attachXRays(to: &analysis.isotopes, peaks: analysis.peaks)
        IsotopeIdentifier.assign(&analysis.peaks, isotopes: analysis.isotopes)
        analysis.uraniumParent = UraniumParentHint.find(isotopes: analysis.isotopes, peaks: analysis.peaks)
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

extension GammaSource {
    func expectedLines(in range: ClosedRange<Double>) -> [GammaLine] {
        lines.filter { $0.energy >= PeakFinder.minimumEnergy && range.contains($0.energy) }
    }
}

enum IsotopeIdentifier {
    /// Greedy explanation of the peaks: the most convincing source is accepted first and claims its peaks;
    /// another source may use a claimed peak only if its own line is closer to it. A source is reported when
    /// its strongest expected line is found and, for multi-line sources, when its lines are found in at least
    /// two distinct peaks, because one peak alone cannot tell neighbouring lines apart.
    static func identify(peaks: [Peak], energyRange: ClosedRange<Double>) -> [IsotopeMatch] {
        var accepted: [IsotopeMatch] = []
        var remaining = GammaLibrary.sources
        while let best = remaining
            .compactMap({ match($0, peaks: peaks, range: energyRange, accepted: accepted) })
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
            let expected = evidence.source.expectedLines(in: screening.energyRange)
            var match = isotopes.first { $0.id == evidence.id }
                ?? IsotopeMatch(source: evidence.source, matchedLines: [], expectedLines: expected, score: 0)
            // The pattern fit separates lines that the peak search cannot: between two close peaks, each
            // sits in the other's side windows and neither stands out. Its groups at 3 σ are lines found.
            for group in evidence.groups where !group.isShared && group.significance >= SourceScreener.supportThreshold {
                for line in group.lines where expected.contains(line) {
                    if !match.matchedLines.contains(line) { match.matchedLines.append(line) }
                    match.lineSignificance[line.id] = max(match.lineSignificance[line.id] ?? 0, group.significance)
                }
            }
            match.matchedLines.sort { $0.energy < $1.energy }
            let total = expected.reduce(0) { $0 + weight($1) }
            match.score = total > 0 ? match.matchedLines.reduce(0) { $0 + weight($1) } / total : 0
            match.confidence = max(match.confidence, .probable)
            if let index = isotopes.firstIndex(where: { $0.id == evidence.id }) {
                isotopes[index] = match
            } else {
                isotopes.append(match)
            }
        }
        // Stable: within one confidence, the identifier's order is kept.
        isotopes = isotopes.enumerated()
            .sorted { ($0.element.confidence, -$0.offset) > ($1.element.confidence, -$1.offset) }
            .map(\.element)
    }

    /// Notes, for each probable source, which of its companion X-rays fall on a detected peak.
    static func attachXRays(to isotopes: inout [IsotopeMatch], peaks: [Peak]) {
        for index in isotopes.indices where isotopes[index].isProbable {
            for line in isotopes[index].source.xrays {
                let near = peaks.filter { abs($0.energy - line.energy) <= GammaLibrary.searchRadius(at: line.energy) }
                guard let peak = near.min(by: { abs($0.energy - line.energy) < abs($1.energy - line.energy) }) else { continue }
                isotopes[index].matchedXRays.append(line)
                isotopes[index].lineSignificance[line.id] = peak.significance
            }
        }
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
        // What is left unexplained may be the by-product of a strong line: its backscatter peak, its Compton
        // edge (not a peak, but the search flags the step when the line is strong), its escape peaks.
        // Only lines standing at 10 σ are asked, and of lines the detector merges only the strongest (the
        // others share its significance without earning it): a weaker line leaves nothing that could be found.
        let strong = isotopes.filter(\.isProbable).flatMap { match in
            match.matchedLines.compactMap { line -> (line: GammaLine, significance: Double)? in
                let isMain = !match.matchedLines.contains {
                    abs($0.energy - line.energy) < GammaLibrary.fwhm(at: line.energy) && IsotopeIdentifier.weight($0) > IsotopeIdentifier.weight(line)
                }
                return isMain ? match.lineSignificance[line.id].map { (line, $0) } : nil
            }
        }.filter { $0.significance >= 10 }
        for index in peaks.indices where !peaks[index].isConfirmed {
            let peak = peaks[index]
            let candidates = strong.filter { $0.significance > peak.significance }.flatMap { parent in
                PeakArtefact.energies(of: parent.line.energy)
                    .filter { $0.0.tolerance(at: $0.1).contains(peak.energy - $0.1) }
                    .map { (parent: parent, artefact: PeakArtefact(kind: $0.0, line: parent.line, energy: $0.1)) }
            }
            peaks[index].artefact = candidates.max { $0.parent.significance < $1.parent.significance }?.artefact
        }
    }

    private static func match(_ source: GammaSource, peaks: [Peak], range: ClosedRange<Double>, accepted: [IsotopeMatch]) -> IsotopeMatch? {
        let expected = source.expectedLines(in: range)
        guard let strongest = expected.max(by: { weight($0) < weight($1) }) else { return nil }
        let claimedLines = accepted.flatMap(\.matchedLines)
        var matched: [GammaLine] = []
        var significances: [GammaLine.ID: Double] = [:]
        var peakChannels = Set<Int>()
        for line in expected {
            let usable = peaks.filter { peak in
                let distance = abs(peak.energy - line.energy)
                return distance <= GammaLibrary.searchRadius(at: line.energy)
                    && claimedLines.allSatisfy { abs(peak.energy - $0.energy) > distance || $0.energy == line.energy }
            }
            guard let peak = usable.min(by: { abs($0.energy - line.energy) < abs($1.energy - line.energy) }) else { continue }
            matched.append(line)
            significances[line.id] = peak.significance
            peakChannels.insert(peak.channel)
        }
        guard matched.contains(strongest), expected.count == 1 || peakChannels.count >= 2 else { return nil }
        let score = matched.reduce(0) { $0 + weight($1) } / expected.reduce(0) { $0 + weight($1) }
        return IsotopeMatch(source: source, matchedLines: matched, expectedLines: expected, score: score, lineSignificance: significances)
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
