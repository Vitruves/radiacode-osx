import Foundation

/// Total count rate of a measurement against a recorded background: the quickest sign that a strong source
/// is near, before any line can be told apart.
public struct RateExcess: Sendable, Equatable {
    /// Counts per second over the usable energy range (above 25 keV, overflow channel excluded).
    public let sampleRate: Double
    public let backgroundRate: Double
    /// Likelihood-ratio significance of the difference (Li & Ma 1983, eq. 17), in σ, negative for a deficit.
    /// It treats both counts as Poisson, which holds as long as the background has not changed since it
    /// was recorded (radon varies over hours).
    public let significance: Double
    public var ratio: Double { backgroundRate > 0 ? sampleRate / backgroundRate : .infinity }
}

/// What one group of lines of a source contributes to the screening.
public struct GroupEvidence: Sendable, Equatable {
    /// Lines fitted together as one shape (closer than a peak width), strongest first.
    public let lines: [GammaLine]
    /// Net counts in the group's peak, and their standard deviation. Zero for a shared group.
    public let area: Double
    public let sigma: Double
    /// The group coincides with a line of another detected source, or with the backscatter peak or Compton
    /// edge of one of its strong lines: it cannot be told apart and is not counted for this source.
    public let isShared: Bool
    public var energy: Double { lines[0].energy }
    public var significance: Double { sigma > 0 ? area / sigma : 0 }
}

/// The evidence for one library source in a spectrum.
public struct SourceEvidence: Identifiable, Sendable {
    public let source: GammaSource
    /// Its line groups that the spectrum lets one test, strongest expected signal first.
    public let groups: [GroupEvidence]
    /// Net counts per second in the source's strongest line group, estimated from all its unshared groups
    /// at once, and the standard deviation of that rate.
    public let rate: Double
    public let rateSigma: Double
    /// One-sided significance (σ) of the source's whole line pattern against the local continuum (or
    /// against the recorded background), given the other detected sources.
    public let significance: Double
    /// Unshared groups standing at 3 σ or more on their own.
    public let supportingGroups: Int
    /// Significance (σ) of the pattern without its most significant group: what the other lines confirm.
    public let confirmation: Double
    /// No unshared group is far below zero (−5 σ), and the group expected to show the source
    /// best (largest expected strength over its noise) stands at 3 σ.
    public let matchesPattern: Bool
    /// The source's line pattern holds up once the detected sources are accounted for, whatever its
    /// significance: it matches the pattern, and its other groups confirm the most significant one at 3 σ
    /// (or its only testable group stands at 3 σ).
    public let isConsistent: Bool
    public let isDetected: Bool
    public var id: String { source.id }
}

public struct SourceScreening: Sendable {
    /// The significance a source had to reach (σ).
    public var threshold = SourceScreener.defaultThreshold
    /// Energies the screening could test (above 25 keV, overflow channel excluded).
    public var energyRange: ClosedRange<Double> = 0...0
    /// Nil without a usable background.
    public var rateExcess: RateExcess?
    /// Every source with a testable line, most significant first.
    public var sources: [SourceEvidence] = []
    public var detected: [SourceEvidence] { sources.filter(\.isDetected) }
    public init() {}
}

/// Fast identification by template matching: each library source is tested through all its lines at once.
///
/// For every group of lines (lines closer than a peak width form one group: 911 + 965 + 969 keV of Ac-228
/// are one shape, as they are one peak), the area of the expected peak shape is fitted by weighted least
/// squares on a local straight continuum, with neighbouring lines fitted alongside. The group areas are then
/// combined by generalised least squares into the amplitude of the source's whole pattern, with the
/// expected strength of each group (intensity × rough efficiency) as template and the exact covariance of
/// the fits (their windows overlap). This is the matched filter for the source: it weighs every line by
/// what it can tell, so that a strong source is recognised as soon as its lines together stand out,
/// long before each one reaches 4 σ on its own. A wrong efficiency or a chain out of equilibrium only costs
/// sensitivity: without the source, the amplitude is centred on zero whatever the template.
///
/// Sources are selected stepwise: the most significant is accepted, then those accepted before are judged
/// again given all the others and dropped if they no longer hold. Each accepted source explains away what it
/// can put in the others: a group that lies within half a peak width of one of its lines, or within a peak
/// width of the backscatter peak, Compton edge or escape peaks of one of its groups, is not counted when that
/// contribution, scaled from the source's fitted amplitude, reaches the group's standard deviation; its
/// groups are also fitted as neighbours. Groups below 150 keV, where X-rays and backscatter crowd the
/// spectrum, are not fitted. A source with several testable groups must also be confirmed by the others
/// without its most significant group (3 σ), may have no group below −5 σ, and must show at 3 σ the group
/// expected to show it best. This keeps the lone peak of an unlisted source, or the Compton edge of a
/// strong one, from naming a source.
///
/// Each group's variance also carries 1 % of the counts in its fit window, for the imperfect line shape and
/// continuum, so that a million-count spectrum does not turn shape errors into sources.
///
/// False alarms: for one source without signal the significance is close to a standard normal variable (on
/// synthetic RC-103 backgrounds of 30 s to 1 h: mean within 0.1, spread 0.5 to 1.0, narrower at few counts),
/// so at 5 σ each test errs with a probability below 3·10⁻⁷, and the whole library (47 sources) in about
/// 10⁻⁵ of the evaluations, before the confirmation rule cuts this further. The channel variances are local
/// means of the counts, which keeps this true at a few counts per channel. With a background whose
/// conditions match the measurement, natural lines cancel; without one, a long measurement legitimately
/// shows the natural sources (K-40, radon and thoron daughters).
public enum SourceScreener {
    public static let defaultThreshold = 5.0
    /// Threshold for a source detected in the previous evaluation (hysteresis, see `screen`).
    public static let holdThreshold = 3.0
    static let supportThreshold = 3.0
    /// A group this many σ below zero contradicts the source. Not 3: between two strong peaks, a line shape
    /// slightly narrower than the detector's leaves dips of a few σ.
    static let contradictionThreshold = 5.0
    /// Share of a fit window's counts added to the group's standard deviation, for the imperfect line shape.
    static let modelUncertainty = 0.01
    static let lowEnergyLimit = 150.0
    /// Size of a backscatter peak, Compton edge feature or escape peak relative to its line, generously.
    static let artefactShare = 0.1
    /// Next to a line of a detected source, within `flankReach` peak widths, a group smaller than this share
    /// of that line cannot be told from the line's own flank.
    static let flankShare = 0.25
    /// How far that flank reaches, in peak widths: a peak read 1 % off its line (15 keV at 1.5 MeV) leaves
    /// its residue beyond one width.
    static let flankReach = 1.25
    static let electronMass = 510.999 // keV

    /// Screens `spectrum` (minus `background` scaled to the same duration, when given) against the whole
    /// library. `peaks` found in the same values are fitted as neighbours. Sources in `holding`, those
    /// detected in the previous evaluation of a sliding window, stay detected down to `holdThreshold`
    /// rather than `threshold` (the other rules still apply): without this hysteresis, a source near the
    /// threshold would blink.
    public static func screen(
        _ spectrum: Spectrum,
        background: Spectrum? = nil,
        peaks: [Peak] = [],
        threshold: Double = defaultThreshold,
        holding: Set<String> = []
    ) -> SourceScreening {
        var result = SourceScreening()
        result.threshold = threshold
        let usableBackground = background.flatMap { spectrum.backgroundMismatch(with: $0) == nil ? $0 : nil }
        guard spectrum.duration > 0, let data = FitData(spectrum, subtracting: usableBackground) else { return result }
        if let usableBackground { result.rateExcess = rateExcess(spectrum, background: usableBackground, usable: data.usable) }

        let range = data.energies[data.usable.lowerBound]...data.energies[data.usable.upperBound]
        result.energyRange = range
        let candidates = GammaLibrary.sources.compactMap { source -> Candidate? in
            let groups = LineGroup.groups(of: source, in: range)
            return groups.isEmpty ? nil : Candidate(source: source, groups: groups)
        }
        let context = Context(data: data, peaks: peaks.map { LineGroup(energy: $0.energy) }, threshold: threshold, holding: holding)

        // Stepwise selection: the most significant source is accepted, then every source accepted before is
        // judged again given all the others and dropped (for good) if it no longer holds. A source that
        // borrowed the line of one not yet accepted, beside its own, loses it once the owner is in.
        var accepted: [(candidate: Candidate, evidence: SourceEvidence)] = []
        var dropped = Set<String>()
        var latest: [String: SourceEvidence] = [:]
        for _ in candidates.indices {
            let open = candidates.filter { candidate in
                !dropped.contains(candidate.source.id) && !accepted.contains { $0.candidate.source.id == candidate.source.id }
            }
            for candidate in open { latest[candidate.source.id] = context.evaluate(candidate, given: accepted) }
            let best = open
                .compactMap { candidate in latest[candidate.source.id].map { (candidate: candidate, evidence: $0) } }
                .filter(\.evidence.isDetected)
                .max { $0.evidence.significance < $1.evidence.significance }
            guard let best else { break }
            accepted.append(best)
            while accepted.count > 1 {
                let again = accepted.indices.map { index in
                    context.evaluate(accepted[index].candidate, given: accepted.enumerated().filter { $0.offset != index }.map(\.element))
                }
                for index in accepted.indices { accepted[index].evidence = again[index] }
                guard let weakest = accepted.indices.filter({ !again[$0].isDetected }).min(by: { again[$0].significance < again[$1].significance }) else { break }
                dropped.insert(accepted[weakest].candidate.source.id)
                latest[accepted[weakest].candidate.source.id] = again[weakest]
                accepted.remove(at: weakest)
            }
            for (candidate, evidence) in accepted { latest[candidate.source.id] = evidence }
        }
        result.sources = latest.values
            .filter { !$0.groups.isEmpty }
            .sorted { ($0.significance, $1.source.id) > ($1.significance, $0.source.id) }
        return result
    }

    /// Features that a line at `energy` leaves elsewhere in the spectrum, which a line shape on a straight
    /// continuum does not describe: the backscatter peak (photons turned back by 180° outside the crystal,
    /// E/(1 + 2E/mc²)), the Compton edge (E minus that), and above 1022 keV the single and double escape
    /// peaks and the 511 keV annihilation line of pair production.
    static func artefacts(of energy: Double) -> [Double] {
        let backscatter = energy / (1 + 2 * energy / electronMass)
        var result = [backscatter, energy - backscatter]
        if energy > 2 * electronMass { result += [energy - electronMass, energy - 2 * electronMass, electronMass] }
        return result
    }

    /// The total count rate of `spectrum` against `background`, whether or not the background is subtracted
    /// for the analysis. Nil when the two cannot be compared (different channel counts, no duration).
    public static func rateExcess(of spectrum: Spectrum, over background: Spectrum) -> RateExcess? {
        guard spectrum.duration > 0, spectrum.backgroundMismatch(with: background) == nil,
              let data = FitData(spectrum) else { return nil }
        return rateExcess(spectrum, background: background, usable: data.usable)
    }

    /// Li & Ma (1983), eq. 17, with α the ratio of the measurement's duration to the background's.
    static func rateExcess(_ spectrum: Spectrum, background: Spectrum, usable: ClosedRange<Int>) -> RateExcess {
        let on = Double(spectrum.counts[usable].reduce(0, +)), off = Double(background.counts[usable].reduce(0, +))
        let alpha = spectrum.duration / background.duration
        func term(_ count: Double, _ ratio: Double) -> Double { count > 0 ? count * log(ratio) : 0 }
        let total = on + off
        var significance = 0.0
        if total > 0 {
            let statistic = term(on, (1 + alpha) / alpha * on / total) + term(off, (1 + alpha) * off / total)
            significance = (2 * max(statistic, 0)).squareRoot() * (on >= alpha * off ? 1 : -1)
        }
        return RateExcess(sampleRate: on / spectrum.duration, backgroundRate: off / background.duration, significance: significance)
    }

    private struct Candidate {
        let source: GammaSource
        let groups: [LineGroup]
    }

    private final class Context {
        let data: FitData
        let peaks: [LineGroup]
        let threshold: Double
        let holding: Set<String>
        /// Group fits already made, by source, group and neighbours: most survive from one round to the next.
        var fits: [String: AreaFit?] = [:]

        init(data: FitData, peaks: [LineGroup], threshold: Double, holding: Set<String>) {
            (self.data, self.peaks, self.threshold, self.holding) = (data, peaks, threshold, holding)
        }

        func evaluate(_ candidate: Candidate, given accepted: [(candidate: Candidate, evidence: SourceEvidence)]) -> SourceEvidence {
            // What each accepted source should put where: its lines' expected areas, scaled from its fitted
            // amplitude (counts in its strongest group), and a share of that for the features its groups
            // leave elsewhere.
            var lines: [(energy: Double, area: Double)] = [], artefacts: [(energy: Double, area: Double)] = []
            for (other, found) in accepted {
                let counts = max(found.rate * data.duration, 0), main = other.groups[0].strength
                lines += other.source.lines.map { ($0.energy, counts * IsotopeIdentifier.weight($0) / main) }
                for group in other.groups {
                    let size = SourceScreener.artefactShare * counts * group.strength / main
                    artefacts += SourceScreener.artefacts(of: group.energy).map { ($0, size) }
                }
            }
            let acceptedGroups = accepted.flatMap(\.candidate.groups)

            var evidence: [GroupEvidence] = [], fitted: [AreaFit] = [], strengths: [Double] = [], systematic: [Double] = []
            var testable = 0
            for (index, group) in candidate.groups.enumerated() where data.covers(group) {
                testable += 1
                // Below 150 keV, X-rays and backscatter crowd the spectrum: such groups are not fitted, but
                // they still count among the groups the source should show.
                guard group.energy >= SourceScreener.lowEnergyLimit else { continue }
                let others = candidate.groups.enumerated().filter { $0.offset != index }.map(\.element) + acceptedGroups + peaks
                guard let fit = fit(group, of: candidate.source.id, index: index, others: others) else { continue }
                let modelError = SourceScreener.modelUncertainty * fit.windowCounts
                let sigma = (fit.variance + modelError * modelError).squareRoot()
                // A group is another source's when that source can put a standard deviation's worth there.
                // So is a group on the flank of a much stronger line of that source: the device's calibration
                // drifts by a few keV and its peaks are not exactly the assumed width, which leaves on the
                // flank a residue the size of a small line (609 keV of Bi-214 read as 570 keV of Bi-207).
                let isShared = lines.contains { $0.area >= sigma && group.overlaps([$0.energy], widths: 0.5) }
                    || lines.contains { fit.area < SourceScreener.flankShare * $0.area && group.overlaps([$0.energy], widths: SourceScreener.flankReach) }
                    || artefacts.contains { $0.area >= sigma && group.overlaps([$0.energy], widths: 1) }
                if isShared {
                    evidence.append(GroupEvidence(lines: group.lines, area: 0, sigma: 0, isShared: true))
                    continue
                }
                evidence.append(GroupEvidence(lines: group.lines, area: fit.area, sigma: sigma, isShared: false))
                fitted.append(fit)
                strengths.append(group.strength / candidate.groups[0].strength)
                systematic.append(modelError * modelError)
            }

            var rate = 0.0, rateSigma = 0.0, significance = 0.0
            let n = fitted.count
            var covariance = data.covariance(fitted)
            for (index, variance) in systematic.enumerated() { covariance[index * n + index] += variance }
            if let combined = combineAmplitude(fitted.map(\.area), strengths: strengths, covariance: covariance) {
                rate = combined.value / data.duration
                rateSigma = combined.variance.squareRoot() / data.duration
                significance = combined.value / combined.variance.squareRoot()
            }
            // Lines of other sources may add to a group, nothing may take from it: a group far below zero, or
            // the group that should show the source best (largest expected strength over noise) missing,
            // contradicts the source. Groups larger than expected are let be: they may hold another source.
            let unshared = evidence.filter { !$0.isShared }
            let mostTelling = zip(unshared, strengths).max { $0.1 / $0.0.sigma < $1.1 / $1.0.sigma }?.0
            let matchesPattern = unshared.allSatisfy { $0.significance > -SourceScreener.contradictionThreshold }
                && (mostTelling.map { $0.significance >= SourceScreener.supportThreshold } ?? false)
            let supporting = unshared.filter { $0.significance >= SourceScreener.supportThreshold }
            // The rest of the pattern must confirm the most significant group on its own: otherwise one
            // peak, of an unlisted source say, could name any source that has a line there.
            var confirmation = 0.0
            if let strongest = unshared.indices.max(by: { unshared[$0].significance < unshared[$1].significance }), n > 1 {
                let rest = (0..<n).filter { $0 != strongest }
                let restCovariance = rest.flatMap { i in rest.map { j in covariance[i * n + j] } }
                if let combined = combineAmplitude(rest.map { fitted[$0].area }, strengths: rest.map { strengths[$0] }, covariance: restCovariance) {
                    confirmation = combined.value / combined.variance.squareRoot()
                }
            }
            let isEligible = testable == 1 ? supporting.count == 1 : confirmation >= SourceScreener.supportThreshold
            let required = holding.contains(candidate.source.id) ? min(SourceScreener.holdThreshold, threshold) : threshold
            return SourceEvidence(
                source: candidate.source,
                groups: evidence,
                rate: rate,
                rateSigma: rateSigma,
                significance: significance,
                supportingGroups: supporting.count,
                confirmation: confirmation,
                matchesPattern: matchesPattern,
                isConsistent: isEligible && matchesPattern,
                isDetected: isEligible && matchesPattern && significance >= required
            )
        }

        private func fit(_ group: LineGroup, of sourceID: String, index: Int, others: [LineGroup]) -> AreaFit? {
            // Only the shapes that reach the window matter to the fit, and so to the cache key.
            let reach = (group.low - 2.5 * GammaLibrary.fwhm(at: group.low))...(group.high + 2.5 * GammaLibrary.fwhm(at: group.high))
            let relevant = others.filter { $0.parts.contains { reach.contains($0.energy) } }
            let key = "\(sourceID)#\(index)|" + relevant.map { String(format: "%.2f", $0.energy) }.joined(separator: ",")
            if let cached = fits[key] { return cached }
            let result = data.fit(group, others: relevant)
            fits[key] = result
            return result
        }
    }
}
