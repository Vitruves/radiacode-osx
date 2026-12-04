import Foundation

/// How much of a line's rate the sample brings, and how much the ambient background already had.
public struct Excess: Sendable, Equatable {
    /// Net line counts per second in the measurement (sample and ambient background together), and its
    /// standard deviation.
    public let measurementRate: Double
    public let measurementSigma: Double
    /// The same in the background measurement.
    public let backgroundRate: Double
    public let backgroundSigma: Double

    /// What the sample adds: the difference of the two rates, and its standard deviation (the two
    /// measurements are independent, so their variances add).
    public var excessRate: Double { measurementRate - backgroundRate }
    public var excessSigma: Double { (measurementSigma * measurementSigma + backgroundSigma * backgroundSigma).squareRoot() }
    /// Significance of the excess (σ), negative when the measurement has less than the background, as when
    /// a sample shields the detector.
    public var significance: Double { excessSigma > 0 ? excessRate / excessSigma : 0 }
    /// Share of the measured line rate that the background accounts for; nil when the measured rate is not
    /// positive. Above 1 when the measurement has less than the background.
    public var backgroundShare: Double? { measurementRate > 0 ? backgroundRate / measurementRate : nil }

    /// Where the line comes from, each statement at 3 σ.
    public var origin: Origin {
        let fromSample = significance >= Self.decisionLevel
        let inBackground = backgroundSigma > 0 && backgroundRate / backgroundSigma >= Self.decisionLevel
        switch (fromSample, inBackground) {
        case (true, false): return .sample
        case (true, true): return .sampleAndBackground
        case (false, true): return .background
        case (false, false): return .undetermined
        }
    }

    public static let decisionLevel = 3.0

    public enum Origin: Sendable, Equatable {
        /// Significant excess over a background that does not show the line.
        case sample
        /// Significant excess over a background that shows the line too.
        case sampleAndBackground
        /// The background shows the line and accounts for it: no significant excess.
        case background
        /// Neither measurement is precise enough to say.
        case undetermined
    }
}

public struct PeakExcess: Identifiable, Sendable {
    public let peak: Peak
    public let excess: Excess
    public var id: Int { peak.id }
}

public struct SourceExcess: Identifiable, Sendable {
    public let source: GammaSource
    /// Rates of the source's strongest line group, estimated from all its line groups at once.
    public let excess: Excess
    /// Line groups used (testable in both spectra).
    public let groups: Int
    public var id: String { source.id }
}

/// Compares a measurement with a background of another duration, line by line. Each line is fitted in both
/// spectra separately (Gaussian of the detector's width on a straight continuum, neighbouring peaks fitted
/// alongside), which keeps the continuum under the line out of the comparison: a sample raises the Compton
/// continuum everywhere, so subtracting the background counts channel by channel would not isolate the
/// line. The rates are then compared with their variances added. Fitting both spectra the same way also
/// makes errors of the line shape, proportional to the counts, cancel in the rates.
public enum BackgroundComparison {
    /// For each of `peaks`, found in `measurement` (analysed without subtracting the background, so that
    /// lines of the background are among them), the line rate in the measurement and in `background`.
    /// Peaks too close to the edges of either spectrum are left out.
    public static func peaks(_ peaks: [Peak], measurement: Spectrum, background: Spectrum) -> [PeakExcess] {
        guard measurement.duration > 0, background.duration > 0,
              let sample = FitData(measurement), let reference = FitData(background) else { return [] }
        let shapes = peaks.map { LineGroup(energy: $0.energy) }
        return peaks.indices.compactMap { index in
            let others = shapes.enumerated().filter { $0.offset != index }.map(\.element)
            guard let inSample = sample.fit(shapes[index], others: others),
                  let inBackground = reference.fit(shapes[index], others: others) else { return nil }
            return PeakExcess(peak: peaks[index], excess: Excess(
                measurementRate: inSample.area / measurement.duration,
                measurementSigma: inSample.sigma / measurement.duration,
                backgroundRate: inBackground.area / background.duration,
                backgroundSigma: inBackground.sigma / background.duration
            ))
        }
    }

    /// The rates of `source`'s line pattern in the measurement and in the background. Its line groups are
    /// fitted in both spectra and combined by generalised least squares with the expected strengths as
    /// template, with weights chosen for the most precise excess and applied to both rates alike, so that
    /// the excess is exactly their difference. `peaks` found in the measurement are fitted as neighbours.
    /// Nil when no line group can be fitted in both spectra.
    public static func source(_ source: GammaSource, measurement: Spectrum, background: Spectrum, peaks: [Peak] = []) -> SourceExcess? {
        guard measurement.duration > 0, background.duration > 0,
              let sample = FitData(measurement), let reference = FitData(background) else { return nil }
        let range = max(measurement.energyRange.lowerBound, background.energyRange.lowerBound, PeakFinder.minimumEnergy)
            ... min(measurement.energyRange.upperBound, background.energyRange.upperBound)
        guard range.lowerBound < range.upperBound else { return nil }
        let groups = LineGroup.groups(of: source, in: range)
        guard let strongest = groups.first?.strength else { return nil }
        let neighbours = peaks.map { LineGroup(energy: $0.energy) }

        var sampleFits: [AreaFit] = [], backgroundFits: [AreaFit] = [], strengths: [Double] = []
        for (index, group) in groups.enumerated() {
            let others = groups.enumerated().filter { $0.offset != index }.map(\.element) + neighbours
            guard let inSample = sample.fit(group, others: others), let inBackground = reference.fit(group, others: others) else { continue }
            sampleFits.append(inSample)
            backgroundFits.append(inBackground)
            strengths.append(group.strength / strongest)
        }
        let n = sampleFits.count
        guard n > 0 else { return nil }
        let ts = measurement.duration, tb = background.duration
        let sampleCovariance = sample.covariance(sampleFits).map { $0 / (ts * ts) }
        let backgroundCovariance = reference.covariance(backgroundFits).map { $0 / (tb * tb) }
        let differences = (0..<n).map { sampleFits[$0].area / ts - backgroundFits[$0].area / tb }
        guard let combined = combineAmplitude(differences, strengths: strengths, covariance: zip(sampleCovariance, backgroundCovariance).map(+)) else { return nil }
        let w = combined.weights
        func quadratic(_ matrix: [Double]) -> Double {
            var sum = 0.0
            for i in 0..<n { for j in 0..<n { sum += w[i] * matrix[i * n + j] * w[j] } }
            return sum
        }
        return SourceExcess(source: source, excess: Excess(
            measurementRate: zip(w, sampleFits).reduce(0) { $0 + $1.0 * $1.1.area } / ts,
            measurementSigma: quadratic(sampleCovariance).squareRoot(),
            backgroundRate: zip(w, backgroundFits).reduce(0) { $0 + $1.0 * $1.1.area } / tb,
            backgroundSigma: quadratic(backgroundCovariance).squareRoot()
        ), groups: n)
    }
}
