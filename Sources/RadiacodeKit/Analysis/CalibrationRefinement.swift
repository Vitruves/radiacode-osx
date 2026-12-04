import Foundation

/// A library line whose position in the spectrum was measured, used to correct the energy calibration.
public struct CalibrationAnchor: Sendable, Equatable {
    /// The strongest line of the group fitted (weaker lines closer than a peak width are fitted with it).
    public let line: GammaLine
    /// Fractional channel where the line is seen.
    public let channel: Double
    /// Energy the spectrum's calibration gives at `channel`.
    public let measuredEnergy: Double
    /// Standard deviation of the position, in keV.
    public let sigma: Double
    /// Line energy minus the energy given at its channel, before and after the correction.
    public let residualBefore: Double
    public let residualAfter: Double
}

/// A corrected energy calibration, E(keV) = a0 + a1·channel + a2·channel².
public struct CalibrationFit: Sendable {
    let originalCalibration: EnergyCalibration
    let channelCount: Int
    public let a0: Double
    public let a1: Double
    public let a2: Double
    /// Whether the correction needed a quadratic term (otherwise it is an offset and a gain change).
    public let isQuadratic: Bool
    public let anchors: [CalibrationAnchor]
    /// Root mean square of the anchors' residuals, in keV, before and after the correction.
    public let rmsBefore: Double
    public let rmsAfter: Double
    /// χ² of the residuals after the correction per degree of freedom: about 1 when the anchors agree within
    /// their uncertainties.
    public let chiSquarePerDegree: Double

    public func energy(ofChannel channel: Double) -> Double { a0 + a1 * channel + a2 * channel * channel }

    public func applies(to spectrum: Spectrum) -> Bool {
        spectrum.energyCalibration == originalCalibration && spectrum.counts.count == channelCount
    }

    /// Applies this fit only to spectra on the grid used to fit it.
    public func applied(to spectrum: Spectrum) -> Spectrum {
        guard applies(to: spectrum) else { return spectrum }
        return Spectrum(duration: spectrum.duration, a0: a0, a1: a1, a2: a2, counts: spectrum.counts)
    }
}

/// Correction of the device's energy calibration from lines of identified sources.
///
/// The RC-103's calibration drifts away from the lines at high energy (2614.5 keV of Tl-208 seen near
/// 2579 keV). Each clean line group of the given sources is fitted with its position free (Gauss-Newton on
/// the detector's peak shape over a straight continuum, neighbouring lines fitted alongside), which gives the
/// offset between the line and the calibration and its uncertainty. A correction ΔE(channel) is then fitted
/// to these offsets by weighted least squares, linear (offset and gain) or, when the anchors span a wide
/// range and the data call for it at 3 σ, quadratic, and added to the calibration.
///
/// The fit refuses rather than guesses: a group is an anchor only if it stands at 5 σ, lies above 100 keV
/// (below, X-rays crowd the spectrum and CsI(Tl)'s light yield is least proportional), and is not a
/// blend: more than 35 % of its expected signal outside the main line, or a line of another of the given
/// sources within one peak width, and it is left out. Anchors that disagree with the others by more than
/// 4 σ are dropped one at a time. The result is nil with fewer than three anchors, anchors spanning less than
/// a factor 2.5 in energy, a χ² per degree of freedom above 4, a correction beyond 5 % (at least 10 keV)
/// anywhere in the range, or a calibration that would not increase with the channel.
public enum CalibrationRefinement {
    static let minimumEnergy = 100.0
    static let minimumSignificance = 5.0
    static let maximumBlend = 0.35
    static let outlierLimit = 4.0
    static let maximumChiSquarePerDegree = 4.0

    /// Refines the calibration from the sources identified at least as probable in `analysis`.
    public static func refine(_ spectrum: Spectrum, analysis: SpectrumAnalysis) -> CalibrationFit? {
        refine(spectrum, sources: analysis.isotopes.filter(\.isProbable).map(\.source))
    }

    /// Refines the calibration of `spectrum` from the lines of `sources`, which must be present in it.
    public static func refine(_ spectrum: Spectrum, sources: [GammaSource]) -> CalibrationFit? {
        guard let data = FitData(spectrum) else { return nil }
        return solveCorrection(spectrum, data: data, anchors: anchors(in: data, sources: sources))
    }

    typealias Anchor = (line: GammaLine, channel: Double, measured: Double, offset: Double, sigma: Double)

    /// Positions of the clean line groups of `sources` that stand out in `data`.
    static func anchors(in data: FitData, sources: [GammaSource]) -> [Anchor] {
        let range = data.energies[data.usable.lowerBound]...data.energies[data.usable.upperBound]
        let groupsBySource = sources.map { LineGroup.groups(of: $0, in: range) }
        var anchors: [Anchor] = []
        for index in sources.indices {
            let foreignLines = sources.enumerated().filter { $0.offset != index }.flatMap { other -> [Double] in
                let strongest = other.element.lines.map(IsotopeIdentifier.weight).max() ?? 0
                return other.element.lines.filter { IsotopeIdentifier.weight($0) >= 0.02 * strongest }.map(\.energy)
            }
            let foreignGroups = groupsBySource.enumerated().filter { $0.offset != index }.flatMap(\.element)
            for (groupIndex, group) in groupsBySource[index].enumerated() where group.energy >= minimumEnergy {
                guard group.secondaryShare <= maximumBlend, !group.overlaps(foreignLines, widths: 1) else { continue }
                let others = groupsBySource[index].enumerated().filter { $0.offset != groupIndex }.map(\.element) + foreignGroups
                guard let fit = data.fit(group, others: others, fitShift: true), fit.significance >= minimumSignificance else { continue }
                let main = group.energy
                // The weaker lines of the group pull the centroid by their share times their distance; their
                // expected share may be off by half, so half that pull is the uncertainty it adds.
                let blend = 0.5 * group.parts.dropFirst().reduce(0) { $0 + $1.strength / group.strength * abs($1.energy - main) }
                let shape = 0.03 * GammaLibrary.fwhm(at: main) // asymmetric peaks, curved continuum
                let sigma = (fit.shiftSigma * fit.shiftSigma + blend * blend + shape * shape).squareRoot()
                let measured = main - fit.shift
                anchors.append((group.lines[0], data.position(ofEnergy: measured), measured, fit.shift, sigma))
            }
        }
        return anchors
    }

    private static func solveCorrection(_ spectrum: Spectrum, data: FitData, anchors: [Anchor]) -> CalibrationFit? {
        var anchors = anchors
        let lastChannel = Double(spectrum.counts.count - 1)
        while anchors.count >= 3 {
            let energies = anchors.map(\.line.energy)
            guard let low = energies.min(), let high = energies.max(), high / low >= 2.5 else { return nil }
            let x = anchors.map { $0.channel / lastChannel }, y = anchors.map(\.offset), s = anchors.map(\.sigma)
            guard var correction = polynomialFit(x: x, y: y, sigma: s, degree: 1) else { return nil }
            if anchors.count >= 4, high / low >= 5, let quadratic = polynomialFit(x: x, y: y, sigma: s, degree: 2),
               abs(quadratic.coefficients[2]) >= 3 * quadratic.sigmas[2] {
                correction = quadratic
            }
            let normalised = anchors.indices.map { abs(y[$0] - correction.value(at: x[$0])) / s[$0] }
            if let worst = normalised.indices.max(by: { normalised[$0] < normalised[$1] }), normalised[worst] > outlierLimit {
                anchors.remove(at: worst)
                continue
            }
            let degrees = anchors.count - correction.coefficients.count
            let chiSquare = normalised.reduce(0) { $0 + $1 * $1 }
            guard degrees >= 1, chiSquare / Double(degrees) <= maximumChiSquarePerDegree else { return nil }

            let d = correction.coefficients + [0, 0]
            let fit = CalibrationFit(
                originalCalibration: spectrum.energyCalibration, channelCount: spectrum.counts.count,
                a0: spectrum.a0 + d[0],
                a1: spectrum.a1 + d[1] / lastChannel,
                a2: spectrum.a2 + d[2] / (lastChannel * lastChannel),
                isQuadratic: correction.coefficients.count == 3,
                anchors: anchors.indices.map { k in
                    CalibrationAnchor(line: anchors[k].line, channel: anchors[k].channel, measuredEnergy: anchors[k].measured,
                                      sigma: s[k], residualBefore: y[k], residualAfter: y[k] - correction.value(at: x[k]))
                },
                rmsBefore: rms(y),
                rmsAfter: rms(anchors.indices.map { y[$0] - correction.value(at: x[$0]) }),
                chiSquarePerDegree: chiSquare / Double(degrees)
            )
            return isReasonable(fit, spectrum: spectrum, usable: data.usable) ? fit : nil
        }
        return nil
    }

    /// The corrected calibration increases across the spectrum and moves no usable channel by more than 5 %
    /// of its energy (10 keV at least).
    private static func isReasonable(_ fit: CalibrationFit, spectrum: Spectrum, usable: ClosedRange<Int>) -> Bool {
        let last = Double(spectrum.counts.count - 1)
        guard fit.a1 > 0, fit.a1 + 2 * fit.a2 * last > 0 else { return false }
        return usable.allSatisfy { channel in
            let before = spectrum.energy(ofChannel: channel), after = fit.energy(ofChannel: Double(channel))
            return abs(after - before) <= max(10, 0.05 * before)
        }
    }

    private static func rms(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : (values.reduce(0) { $0 + $1 * $1 } / Double(values.count)).squareRoot()
    }

    struct Polynomial {
        let coefficients: [Double]
        let sigmas: [Double]
        func value(at x: Double) -> Double {
            coefficients.enumerated().reduce(0) { $0 + $1.element * pow(x, Double($1.offset)) }
        }
    }

    /// Weighted least-squares polynomial of `degree` through (x, y) with standard deviations `sigma`.
    static func polynomialFit(x: [Double], y: [Double], sigma: [Double], degree: Int) -> Polynomial? {
        let size = degree + 1
        guard x.count >= size else { return nil }
        var normal = [Double](repeating: 0, count: size * size), right = [Double](repeating: 0, count: size)
        for k in x.indices {
            let powers = (0..<size).map { pow(x[k], Double($0)) }, weight = 1 / (sigma[k] * sigma[k])
            for i in 0..<size {
                right[i] += weight * powers[i] * y[k]
                for j in 0..<size { normal[i * size + j] += weight * powers[i] * powers[j] }
            }
        }
        guard let factor = Cholesky(normal, size: size), let coefficients = factor.solve(right) else { return nil }
        let sigmas = (0..<size).compactMap { i -> Double? in
            var unit = [Double](repeating: 0, count: size)
            unit[i] = 1
            return factor.solve(unit).map { $0[i].squareRoot() }
        }
        return sigmas.count == size ? Polynomial(coefficients: coefficients, sigmas: sigmas) : nil
    }
}
