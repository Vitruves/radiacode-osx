import Foundation

/// The detector's peak width as measured on the clean lines of a spectrum, against the width the analysis
/// assumes (8.4 % at 662 keV, see `GammaLibrary.fwhm`).
public struct ResolutionEstimate: Sendable, Equatable {
    /// Measured width over assumed width, taken as the same at every energy.
    public let scale: Double
    public let sigma: Double
    /// Lines the width was measured on.
    public let lineCount: Int
    /// Relative width (FWHM / E) at 662 keV.
    public var relativeWidth: Double { GammaLibrary.nominalRelativeWidth * scale }
}

/// Measures the width of the peaks. Crystals differ, and a CsI(Tl) crystal widens with temperature and age:
/// every fit of a line shape, and the grouping of lines the detector cannot separate, is better with the
/// width this detector really has.
///
/// The lines are those the calibration check trusts (`CalibrationRefinement.anchors`: clean groups at 5 σ
/// above 100 keV, placed where they are actually seen), and among them only those that stand alone: with a
/// neighbour less than three and a half widths away, from another source or worth a fifth of the line, the width and the
/// two positions cannot be told apart (the pair of Co-60 reads 20 % too narrow). Around each line, the counts
/// are fitted by the group's shape over a straight continuum, its faint neighbours fitted alongside, for a
/// range of widths; the width that fits best and its uncertainty (Δχ² = 1) come from a parabola through the
/// χ² curve. The lines are then combined, weighted by their uncertainties, after dropping those that disagree at 3 σ.
public enum Resolution {
    static let scales = stride(from: 0.6, through: 1.8, by: 0.04).map { $0 }
    /// What an imperfect continuum and peak shape add to each line's uncertainty.
    static let systematic = 0.03
    static let maximumLineSigma = 0.15
    /// Expected strength of a neighbour of the same source, relative to the line, above which the line is left out.
    static let maximumNeighbour = 0.2

    public static func measure(_ spectrum: Spectrum, analysis: SpectrumAnalysis) -> ResolutionEstimate? {
        measure(spectrum, sources: analysis.isotopes.filter(\.isProbable).map(\.source))
    }

    public static func measure(_ spectrum: Spectrum, sources: [GammaSource]) -> ResolutionEstimate? {
        // Measured against the assumed width itself, whatever correction is in force around this call.
        GammaLibrary.$resolutionScale.withValue(1) {
            guard let data = FitData(spectrum) else { return nil }
            let range = data.energies[data.usable.lowerBound]...data.energies[data.usable.upperBound]
            let groups = sources.map { LineGroup.groups(of: $0, in: range) }
            var widths: [(scale: Double, sigma: Double)] = CalibrationRefinement.anchors(in: data, sources: sources).compactMap { anchor in
                guard let source = groups.firstIndex(where: { $0.contains { $0.lines.first?.id == anchor.line.id } }),
                      let index = groups[source].firstIndex(where: { $0.lines.first?.id == anchor.line.id }) else { return nil }
                let group = groups[source][index]
                // The fit window reaches two widths out, and a neighbour's own flank one and a half more.
                let reach = 3.5 * GammaLibrary.fwhm(at: group.energy)
                let window = (group.low - reach)...(group.high + reach)
                func isNear(_ other: LineGroup) -> Bool { other.parts.contains { window.contains($0.energy) } }
                let foreign = groups.enumerated().filter { $0.offset != source }.flatMap(\.element)
                let own = groups[source].enumerated().filter { $0.offset != index && isNear($0.element) }.map(\.element)
                guard !foreign.contains(where: isNear), own.allSatisfy({ $0.strength <= maximumNeighbour * group.strength }) else { return nil }
                return width(of: group, shift: anchor.offset, neighbours: own, in: data)
            }
            while widths.count > 2 {
                let mean = combine(widths)
                let pulls = widths.map { abs($0.scale - mean.scale) / $0.sigma }
                guard let worst = pulls.indices.max(by: { pulls[$0] < pulls[$1] }), pulls[worst] > 3 else { break }
                widths.remove(at: worst)
            }
            guard !widths.isEmpty else { return nil }
            let result = combine(widths)
            return ResolutionEstimate(scale: result.scale, sigma: result.sigma, lineCount: widths.count)
        }
    }

    private static func combine(_ widths: [(scale: Double, sigma: Double)]) -> (scale: Double, sigma: Double) {
        let weights = widths.map { 1 / ($0.sigma * $0.sigma) }
        let total = weights.reduce(0, +)
        return (zip(widths, weights).reduce(0) { $0 + $1.0.scale * $1.1 } / total, (1 / total).squareRoot())
    }

    /// The width scale that best fits `group`, seen `shift` keV below its nominal energy.
    static func width(of group: LineGroup, shift: Double, neighbours: [LineGroup], in data: FitData) -> (scale: Double, sigma: Double)? {
        let reach = 2 * GammaLibrary.fwhm(at: group.energy)
        let first = max(data.usable.lowerBound, data.channel(atOrAbove: group.low - shift - reach))
        let last = min(data.usable.upperBound, data.channel(atOrAbove: group.high - shift + reach) - 1)
        guard last - first >= 8 else { return nil }

        func chiSquare(_ scale: Double) -> (value: Double, area: Double)? {
            GammaLibrary.$resolutionScale.withValue(scale) {
                let shapes = [group] + neighbours
                let size = shapes.count + 2
                var normal = [Double](repeating: 0, count: size * size), right = [Double](repeating: 0, count: size)
                var rows: [[Double]] = []
                for channel in first...last {
                    let energy = data.energies[channel]
                    var row = shapes.map { $0.density(at: energy, shift: shift).value * data.keVPerChannel[channel] }
                    row += [1, (energy - group.energy) / reach]
                    rows.append(row)
                    let weight = 1 / data.variances[channel]
                    for i in 0..<size {
                        right[i] += weight * row[i] * data.counts[channel]
                        for j in 0..<size { normal[i * size + j] += weight * row[i] * row[j] }
                    }
                }
                guard let solution = Cholesky(normal, size: size)?.solve(right), solution[0] > 0 else { return nil }
                var sum = 0.0
                for (offset, row) in rows.enumerated() {
                    let channel = first + offset
                    let residual = data.counts[channel] - zip(row, solution).reduce(0) { $0 + $1.0 * $1.1 }
                    sum += residual * residual / data.variances[channel]
                }
                return (sum, solution[0])
            }
        }

        let curve = scales.map { chiSquare($0)?.value ?? .infinity }
        guard let best = curve.indices.min(by: { curve[$0] < curve[$1] }), best > 0, best < curve.count - 1,
              curve[best - 1].isFinite, curve[best + 1].isFinite else { return nil }
        // Parabola through the minimum and its two neighbours.
        let step = scales[1] - scales[0]
        let curvature = (curve[best - 1] - 2 * curve[best] + curve[best + 1]) / (step * step)
        guard curvature > 0 else { return nil }
        let scale = scales[best] - (curve[best + 1] - curve[best - 1]) / (2 * step * curvature)
        // Where the continuum or the shape fits badly, χ² per degree is above 1 and the uncertainty grows with it.
        let degrees = Double(last - first + 1 - neighbours.count - 4)
        let inflation = max(1, degrees > 0 ? curve[best] / degrees : 1)
        let sigma = ((2 * inflation / curvature) + systematic * systematic).squareRoot()
        return sigma <= maximumLineSigma ? (scale, sigma) : nil
    }
}
