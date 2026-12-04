import Foundation

/// Targeted search for one gamma line: net counts in a region of interest against the continuum
/// estimated from the two adjacent sidebands, judged with Currie's limits (95 % confidence).
public struct RegionDetection: Equatable, Sendable {
    public let energy: Double
    /// Region of interest, in keV and in channels.
    public let window: ClosedRange<Double>
    public let channels: ClosedRange<Int>
    public let duration: TimeInterval
    /// Counts in the region, and the continuum expected there from the sidebands.
    public let gross: Double
    public let continuum: Double
    public let net: Double
    /// Standard deviation of `net`.
    public let sigma: Double
    /// Standard deviation `net` would have with no line present (Currie's σ₀).
    public let sigmaNull: Double

    /// Currie's decision threshold L_C: a net count above it is a detection (5 % false positives).
    public var decisionThreshold: Double { 1.645 * sigmaNull }
    /// Currie's detection limit L_D: the true net count that would be detected 95 % of the time.
    public var detectionLimit: Double { 2.71 + 3.29 * sigmaNull }
    public var isDetected: Bool { net > decisionThreshold }
    public var netRate: Double { duration > 0 ? net / duration : 0 }

    /// Total measuring time at which the current net rate would cross the decision threshold,
    /// assuming the background was measured for a proportionally long time. Nil without a positive net,
    /// or when the net is so small that the answer exceeds a year: nothing practical to report.
    public var timeToDetection: TimeInterval? {
        guard net > 0, duration > 0 else { return nil }
        let ratio = decisionThreshold / net // σ₀ grows as √t and the net as t
        let time = duration * ratio * ratio
        return time <= 365 * 86400 ? time : nil
    }
}

public enum Detection {
    /// Analyses the line at `energy`. The region spans one FWHM on each side of the line and each
    /// sideband is half as wide as the region. Returns nil when they do not fit in the spectrum.
    public static func analyze(_ spectrum: Spectrum, subtracting background: Spectrum? = nil, energy: Double) -> RegionDetection? {
        let fwhm = GammaLibrary.fwhm(at: energy)
        let window = (energy - fwhm)...(energy + fwhm)
        let inside = spectrum.counts.indices.filter { window.contains(spectrum.energy(ofChannel: $0)) }
        guard let first = inside.first, let last = inside.last else { return nil }
        let side = max(2, inside.count / 2)
        let left = (first - side)..<first, right = (last + 1)..<(last + 1 + side)
        guard left.lowerBound >= 0, right.upperBound <= spectrum.counts.count else { return nil }

        let (values, variances) = spectrum.netCounts(subtracting: background)
        func sum(_ array: [Double], _ range: Range<Int>) -> Double { array[range].reduce(0, +) }
        let region = first..<(last + 1)
        let scale = Double(inside.count) / Double(2 * side)
        let gross = sum(values, region)
        let continuum = scale * (sum(values, left) + sum(values, right))
        let continuumVariance = scale * scale * (sum(variances, left) + sum(variances, right))
        let grossVariance = sum(variances, region)
        let net = gross - continuum
        // With no line, the region loses the Poisson variance the line itself contributes.
        let nullVariance = max(grossVariance - max(net, 0), 0) + continuumVariance

        return RegionDetection(
            energy: energy,
            window: window,
            channels: first...last,
            duration: spectrum.duration,
            gross: gross,
            continuum: continuum,
            net: net,
            sigma: (grossVariance + continuumVariance).squareRoot(),
            sigmaNull: nullVariance.squareRoot()
        )
    }
}

/// Area of one line, from a least-squares fit of the detector's peak shape.
public struct LineFit: Identifiable, Sendable, Equatable {
    public let line: GammaLine
    /// Net counts in the fitted peak, and their standard deviation.
    public let area: Double
    public let sigma: Double
    public var id: String { line.id }
    public var significance: Double { sigma > 0 ? area / sigma : 0 }
    /// Currie's limits for this fit, whose uncertainty barely depends on the signal when it is weak.
    public var decisionThreshold: Double { 1.645 * sigma }
    public var detectionLimit: Double { 2.71 + 3.29 * sigma }
    /// The fit channel by channel, for drawing it: empty for a fit made elsewhere.
    public var points: [FitPoint] = []
}

/// One channel of a line fit: what was measured, what the fit gives, and the continuum under the peaks.
public struct FitPoint: Sendable, Equatable {
    public let energy: Double
    public let value: Double
    /// Standard deviation expected of `value`.
    public let sigma: Double
    public let model: Double
    public let continuum: Double
    /// Measured minus fitted, in standard deviations.
    public var residual: Double { sigma > 0 ? (value - model) / sigma : 0 }
}

/// Search for one source through all its lines at once.
public struct SourceSearch: Sendable {
    public let source: GammaSource
    public let duration: TimeInterval
    /// One fit per usable line, strongest expected line first.
    public let fits: [LineFit]
    /// The fits combined into one significance (σ), each weighted by its expected signal-to-noise.
    public let combinedSignificance: Double
    /// Share (0…1) of the noise under the main line that comes from the subtracted background.
    /// Above one half, a longer background measurement helps more than a longer sample measurement.
    public let backgroundNoiseShare: Double

    /// Total measuring time at which the main line's current net rate would cross its decision threshold
    /// (the uncertainty grows as √t, the net as t). Nil without a positive net, or beyond a year.
    public var timeToDetection: TimeInterval? {
        guard let main = fits.first, main.area > 0, duration > 0 else { return nil }
        let ratio = main.decisionThreshold / main.area
        let time = duration * ratio * ratio
        return time <= 365 * 86400 ? time : nil
    }
}

extension Detection {
    static let maximumLines = 6
    static let maximumInterferers = 3

    /// Weighted least-squares fit, over ±1.5 FWHM, of a Gaussian of known position and width (those of
    /// the line and of the detector) on a straight continuum. Knowing the shape, the fit uses every channel
    /// with its proper weight: it is the most sensitive linear estimate of the peak area. Neighbouring peaks
    /// at the energies `interferers` are fitted at the same time, so that their flanks are not mistaken for
    /// continuum.
    public static func fit(_ spectrum: Spectrum, subtracting background: Spectrum? = nil, line: GammaLine, interferers: [Double] = []) -> LineFit? {
        let fwhm = GammaLibrary.fwhm(at: line.energy)
        // The last channel collects everything above the range: the window may stop short of it, as long as
        // the line itself (±1 FWHM) is inside. At the low end, the window must not reach channel 0.
        let lastUsable = spectrum.counts.count - 2
        guard lastUsable > 1, spectrum.energy(ofChannel: lastUsable) >= line.energy + fwhm else { return nil }
        let channels = spectrum.counts.indices.filter { $0 <= lastUsable && abs(spectrum.energy(ofChannel: $0) - line.energy) <= 1.5 * fwhm }
        let centres = [line.energy] + interferers
        let size = centres.count + 2
        guard channels.count >= size + 3, let first = channels.first, let last = channels.last, first > 0 else { return nil }
        // Weights from local means of the counts rather than from each channel's own count: with a few to a
        // few tens of counts per channel the latter misstate the uncertainty (at 10 counts per channel, 10 %
        // of empty regions instead of 5 % crossed Currie's decision threshold in simulations).
        let fitData = FitData(spectrum, subtracting: background)
        let (values, variances) = fitData.map { ($0.values, $0.variances) } ?? spectrum.netCounts(subtracting: background)
        let middle = Double(first + last) / 2, halfSpan = Double(last - first) / 2

        // Normal equations of y = A·g + Σ Aₖ·gₖ + b₀ + b₁·x, with g normalised so that A is the area in counts.
        var m = [[Double]](repeating: [Double](repeating: 0, count: size), count: size)
        var v = [Double](repeating: 0, count: size)
        for channel in channels {
            let energy = spectrum.energy(ofChannel: channel), keVPerChannel = spectrum.keVPerChannel(at: channel)
            let x = (Double(channel) - middle) / halfSpan
            var basis = centres.map { centre -> Double in
                let width = GammaLibrary.fwhm(at: centre) / 2.355
                return keVPerChannel * exp(-(energy - centre) * (energy - centre) / (2 * width * width)) / (width * (2 * Double.pi).squareRoot())
            }
            basis += [1, x] // a curved continuum would cost most of the sensitivity: it resembles the peak
            let weight = 1 / variances[channel]
            for i in 0..<size {
                v[i] += weight * basis[i] * values[channel]
                for j in 0..<size { m[i][j] += weight * basis[i] * basis[j] }
            }
        }
        var unit = [Double](repeating: 0, count: size)
        unit[0] = 1
        // The area is the first parameter; its variance is the first element of the inverse matrix.
        guard let parameters = solve(m, v), let inverseColumn = solve(m, unit), inverseColumn[0] > 0 else { return nil }
        let points = channels.map { channel -> FitPoint in
            let energy = spectrum.energy(ofChannel: channel), keVPerChannel = spectrum.keVPerChannel(at: channel)
            let continuum = parameters[size - 2] + parameters[size - 1] * (Double(channel) - middle) / halfSpan
            let peaks = zip(centres, parameters).reduce(0.0) { sum, item in
                let width = GammaLibrary.fwhm(at: item.0) / 2.355
                return sum + item.1 * keVPerChannel * exp(-(energy - item.0) * (energy - item.0) / (2 * width * width)) / (width * (2 * Double.pi).squareRoot())
            }
            return FitPoint(energy: energy, value: values[channel], sigma: variances[channel].squareRoot(), model: continuum + peaks, continuum: continuum)
        }
        return LineFit(line: line, area: parameters[0], sigma: inverseColumn[0].squareRoot(), points: points)
    }

    /// Solves the linear system by Gaussian elimination with partial pivoting. Nil when it is singular.
    private static func solve(_ matrix: [[Double]], _ vector: [Double]) -> [Double]? {
        var a = matrix, b = vector
        let n = b.count
        for column in 0..<n {
            guard let pivot = (column..<n).max(by: { abs(a[$0][column]) < abs(a[$1][column]) }), abs(a[pivot][column]) > 1e-300 else { return nil }
            a.swapAt(column, pivot)
            b.swapAt(column, pivot)
            for row in (column + 1)..<n {
                let factor = a[row][column] / a[column][column]
                guard factor != 0 else { continue }
                for k in column..<n { a[row][k] -= factor * a[column][k] }
                b[row] -= factor * b[column]
            }
        }
        var x = [Double](repeating: 0, count: n)
        for row in stride(from: n - 1, through: 0, by: -1) {
            var sum = b[row]
            for k in (row + 1)..<n { sum -= a[row][k] * x[k] }
            x[row] = sum / a[row][row]
        }
        return x.allSatisfy(\.isFinite) ? x : nil
    }

    /// Fits the strongest lines of `source` and combines them. Lines closer than half a peak width to a
    /// stronger one are merged into it: the detector cannot separate them. `peaks` are the peaks already
    /// found in the spectrum: those beside a searched line are fitted along with it.
    public static func search(_ spectrum: Spectrum, subtracting background: Spectrum? = nil, source: GammaSource, peaks: [Peak] = []) -> SourceSearch {
        let expected = source.expectedLines(in: spectrum.energyRange)
        var kept: [(line: GammaLine, strength: Double)] = []
        for line in expected.sorted(by: { IsotopeIdentifier.weight($0) > IsotopeIdentifier.weight($1) }) {
            if let index = kept.firstIndex(where: { abs($0.line.energy - line.energy) < GammaLibrary.fwhm(at: line.energy) / 2 }) {
                kept[index].strength += IsotopeIdentifier.weight(line)
            } else if kept.count < maximumLines {
                kept.append((line, IsotopeIdentifier.weight(line)))
            }
        }

        var fits: [LineFit] = [], weighted = 0.0, norm = 0.0
        for (line, strength) in kept {
            let fwhm = GammaLibrary.fwhm(at: line.energy)
            let interferers = peaks.map(\.energy)
                .filter { abs($0 - line.energy) > fwhm / 2 && abs($0 - line.energy) < 2.5 * fwhm }
                .sorted { abs($0 - line.energy) < abs($1 - line.energy) }
                .prefix(maximumInterferers)
            guard let fit = fit(spectrum, subtracting: background, line: line, interferers: Array(interferers)) else { continue }
            fits.append(fit)
            let weight = strength / fit.sigma // expected signal-to-noise, up to a common factor
            weighted += weight * fit.significance
            norm += weight * weight
        }

        var share = 0.0
        if let main = fits.first, let background, spectrum.backgroundMismatch(with: background) == nil {
            let fwhm = GammaLibrary.fwhm(at: main.line.energy)
            let channels = spectrum.counts.indices.filter { abs(spectrum.energy(ofChannel: $0) - main.line.energy) <= fwhm }
            let scale = spectrum.duration / background.duration
            let fromBackground = channels.reduce(0.0) { $0 + scale * scale * Double(background.counts[$1]) }
            let total = channels.reduce(0.0) { $0 + Double(spectrum.counts[$1]) } + fromBackground
            share = total > 0 ? fromBackground / total : 0
        }
        return SourceSearch(
            source: source,
            duration: spectrum.duration,
            fits: fits,
            combinedSignificance: norm > 0 ? weighted / norm.squareRoot() : 0,
            backgroundNoiseShare: share
        )
    }
}
