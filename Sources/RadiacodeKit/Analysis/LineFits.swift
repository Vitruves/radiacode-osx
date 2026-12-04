import Foundation

// Building blocks shared by the source screening, the background comparison and the energy recalibration:
// lines grouped the way the detector sees them, Poisson variances that stay sound at a few counts per
// channel, and weighted least-squares fits of known line shapes on a local straight continuum.

/// Lines of one source that the detector cannot separate, fitted as one shape whose parts keep the ratio of
/// their expected strengths (intensity × rough efficiency). A line joins the group of a stronger line less
/// than one peak width (FWHM) away, so that 911 and 969 keV of Ac-228 are one group, as they are one peak.
struct LineGroup {
    /// Strongest first. Empty for a shape placed at a measured peak.
    let lines: [GammaLine]
    /// Energy and expected strength of each part of the shape, strongest first.
    let parts: [(energy: Double, strength: Double)]
    /// Whether the shape moves with an energy shift being fitted (library lines do, measured peaks do not).
    let followsShift: Bool

    init(lines: [GammaLine]) {
        let sorted = lines.sorted { IsotopeIdentifier.weight($0) > IsotopeIdentifier.weight($1) }
        self.lines = sorted
        parts = sorted.map { ($0.energy, IsotopeIdentifier.weight($0)) }
        followsShift = true
    }

    /// A single line shape at `energy`, e.g. a peak found in the spectrum.
    init(energy: Double) {
        lines = []
        parts = [(energy, 1)]
        followsShift = false
    }

    var energy: Double { parts[0].energy }
    var strength: Double { parts.reduce(0) { $0 + $1.strength } }
    var low: Double { parts.map(\.energy).min() ?? 0 }
    var high: Double { parts.map(\.energy).max() ?? 0 }

    /// Share of the expected signal outside the strongest line.
    var secondaryShare: Double { 1 - parts[0].strength / strength }

    /// Counts per keV at `energy` for a total area of one count, when the lines sit `shift` keV below their
    /// nominal energies; and the derivative of that density with respect to `shift`.
    func density(at energy: Double, shift: Double = 0) -> (value: Double, derivative: Double) {
        let total = strength
        var value = 0.0, derivative = 0.0
        for part in parts {
            let sigma = GammaLibrary.fwhm(at: part.energy) / fwhmPerSigma
            let u = (energy + shift - part.energy) / sigma
            guard abs(u) < 8 else { continue }
            let g = part.strength / total * exp(-u * u / 2) / (sigma * (2 * Double.pi).squareRoot())
            value += g
            derivative -= g * u / sigma
        }
        return (value, derivative)
    }

    /// Whether one of `energies` lies closer than `widths` peak widths to a part of this group.
    func overlaps(_ energies: [Double], widths: Double) -> Bool {
        parts.contains { part in energies.contains { abs($0 - part.energy) < widths * GammaLibrary.fwhm(at: part.energy) } }
    }

    /// The groups of `source` inside `range`, strongest expected signal first. Groups expected to give less
    /// than `minimumShare` of the strongest one are left out: they add noise and modelling risk, not power.
    static func groups(of source: GammaSource, in range: ClosedRange<Double>, minimumShare: Double = 0.01, limit: Int = 12) -> [LineGroup] {
        var members: [[GammaLine]] = []
        for line in source.lines.filter({ range.contains($0.energy) }).sorted(by: { IsotopeIdentifier.weight($0) > IsotopeIdentifier.weight($1) }) {
            let nearest = members.indices.min { abs(members[$0][0].energy - line.energy) < abs(members[$1][0].energy - line.energy) }
            if let nearest, abs(members[nearest][0].energy - line.energy) < GammaLibrary.fwhm(at: members[nearest][0].energy) {
                members[nearest].append(line)
            } else {
                members.append([line])
            }
        }
        let groups = members.map(LineGroup.init(lines:)).sorted { $0.strength > $1.strength }
        guard let strongest = groups.first?.strength else { return [] }
        return Array(groups.filter { $0.strength >= minimumShare * strongest }.prefix(limit))
    }
}

/// FWHM of a Gaussian divided by its standard deviation, 2·√(2 ln 2).
let fwhmPerSigma = 2.354_820_045

/// Area of a line shape fitted in a spectrum.
struct AreaFit {
    let area: Double
    let variance: Double
    /// The area is Σ weights[i]·values[first + i]: a linear estimate, whose covariance with another fit of the
    /// same data follows from the two weight vectors.
    let first: Int
    let weights: [Double]
    /// The measurement's counts in the fit window: what an imperfect line shape or continuum errs in proportion to.
    let windowCounts: Double
    /// For a fit of the shape's position: the fitted shift (keV, lines seen that much below their nominal
    /// energy) and its standard deviation.
    var shift = 0.0
    var shiftSigma = 0.0

    var sigma: Double { variance.squareRoot() }
    var significance: Double { variance > 0 ? area / variance.squareRoot() : 0 }
}

/// A spectrum prepared for line fits: the values fitted (counts, or counts minus a background scaled to the
/// same duration) and the variance expected in every channel.
struct FitData {
    let duration: TimeInterval
    let values: [Double]
    /// The measurement's own counts, before any background is removed.
    let counts: [Double]
    let variances: [Double]
    let energies: [Double]
    let keVPerChannel: [Double]
    /// Channels from `PeakFinder.minimumEnergy` up to the one before the last, which collects everything
    /// above the range.
    let usable: ClosedRange<Int>

    /// Nil when the calibration does not increase across the spectrum or too few channels are usable.
    init?(_ spectrum: Spectrum, subtracting background: Spectrum? = nil) {
        let count = spectrum.counts.count
        guard count > 16 else { return nil }
        energies = (0..<count).map(spectrum.energy(ofChannel:))
        keVPerChannel = (0..<count).map(spectrum.keVPerChannel(at:))
        guard keVPerChannel.allSatisfy({ $0 > 0 }),
              let first = energies.firstIndex(where: { $0 >= PeakFinder.minimumEnergy }), first < count - 10 else { return nil }
        usable = first...(count - 2)
        duration = spectrum.duration
        values = spectrum.netCounts(subtracting: background).values
        counts = spectrum.counts.map(Double.init)
        var variances = Self.localMean(spectrum.counts, energies: energies, keVPerChannel: keVPerChannel)
        if let background, background.counts.count == count, background.duration > 0 {
            let scale = spectrum.duration / background.duration
            let backgroundMean = Self.localMean(background.counts, energies: energies, keVPerChannel: keVPerChannel)
            for channel in variances.indices { variances[channel] += scale * scale * backgroundMean[channel] }
        }
        self.variances = variances
    }

    /// Expected counts of each channel, estimated from the counts within half a peak width (at least two
    /// channels on each side). Weighting a fit by the channel's own count (Neyman's χ²) favours the channels
    /// that fluctuated low and biases the result when counts are few; a local mean barely depends on the
    /// channel itself. The added count is the mean of the Poisson rate given the counts under a flat prior,
    /// which keeps empty regions from looking noiseless.
    static func localMean(_ counts: [Int], energies: [Double], keVPerChannel: [Double]) -> [Double] {
        let last = counts.count - 2 // the overflow channel is left out
        var prefix = [0.0]
        prefix.reserveCapacity(counts.count)
        for channel in 0...last { prefix.append(prefix[channel] + Double(counts[channel])) }
        return counts.indices.map { channel in
            let half = max(2, Int((0.5 * GammaLibrary.fwhm(at: energies[channel]) / keVPerChannel[channel]).rounded()))
            let low = max(0, min(channel, last) - half), high = min(last, channel + half)
            return (prefix[high + 1] - prefix[low] + 1) / Double(high - low + 1)
        }
    }

    /// First channel whose energy is at least `energy`.
    func channel(atOrAbove energy: Double) -> Int {
        var low = 0, high = energies.count
        while low < high {
            let middle = (low + high) / 2
            if energies[middle] < energy { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// Fractional channel where the calibration gives `energy`, by linear interpolation.
    func position(ofEnergy energy: Double) -> Double {
        let upper = min(max(channel(atOrAbove: energy), 1), energies.count - 1)
        return Double(upper - 1) + (energy - energies[upper - 1]) / (energies[upper] - energies[upper - 1])
    }

    /// Weighted least-squares area of `group` on a straight continuum over ±1.5 FWHM. `others` are fitted
    /// alongside with free areas, so that their flanks are not taken for continuum; those closer than half a
    /// peak width to the group cannot be told apart from it and are left to it. With `fitShift`, the group's
    /// position is fitted too (Gauss-Newton, starting from `shift`). Nil when the group is too close to the
    /// edges of the usable range or the fit is degenerate.
    func fit(_ group: LineGroup, others: [LineGroup] = [], shift: Double = 0, fitShift: Bool = false) -> AreaFit? {
        guard fitShift else { return fitOnce(group, others: others, shift: shift, fitShift: false) }
        let limit = 0.5 * GammaLibrary.fwhm(at: group.energy)
        var shift = shift
        for _ in 0..<12 {
            guard var step = fitOnce(group, others: others, shift: shift, fitShift: true) else { return nil }
            let next = shift + step.shift
            guard abs(next) < limit else { return nil } // ran away: no such line here
            if abs(next - shift) < 0.005 * GammaLibrary.fwhm(at: group.energy) {
                step.shift = next
                return step
            }
            shift = next
        }
        return nil // did not settle
    }

    /// The measurement's counts within one peak width of the group's lines.
    func counts(under group: LineGroup) -> Double {
        let first = max(usable.lowerBound, channel(atOrAbove: group.low - GammaLibrary.fwhm(at: group.low)))
        let last = min(usable.upperBound, channel(atOrAbove: group.high + GammaLibrary.fwhm(at: group.high)) - 1)
        return first <= last ? counts[first...last].reduce(0, +) : 0
    }

    /// Whether the core of `group` (±1 FWHM) lies inside the usable range, as a fit requires.
    func covers(_ group: LineGroup) -> Bool {
        group.low - GammaLibrary.fwhm(at: group.low) >= energies[usable.lowerBound]
            && group.high + GammaLibrary.fwhm(at: group.high) <= energies[usable.upperBound]
    }

    private func fitOnce(_ group: LineGroup, others: [LineGroup], shift: Double, fitShift: Bool) -> AreaFit? {
        let lowWidth = GammaLibrary.fwhm(at: group.low), highWidth = GammaLibrary.fwhm(at: group.high)
        let low = group.low - shift, high = group.high - shift
        // The core of the shape must lie inside the usable range, the window may be clipped at the edges.
        guard low - lowWidth >= energies[usable.lowerBound], high + highWidth <= energies[usable.upperBound] else { return nil }
        let first = max(usable.lowerBound, channel(atOrAbove: low - 1.5 * lowWidth))
        let last = min(usable.upperBound, channel(atOrAbove: high + 1.5 * highWidth) - 1)
        let span = (low - 1.5 * lowWidth - 0.5 * lowWidth)...(high + 1.5 * highWidth + 0.5 * highWidth)
        let ownEnergies = group.parts.map { $0.energy - shift }
        // Shapes closer than half a peak width to the group, or to a neighbour already kept, cannot be told apart.
        var taken = ownEnergies
        var neighbours: [LineGroup] = []
        for other in others {
            let energies = other.parts.map { $0.energy - (other.followsShift ? shift : 0) }
            guard energies.contains(where: span.contains),
                  !energies.contains(where: { e in taken.contains { abs(e - $0) < 0.5 * GammaLibrary.fwhm(at: $0) } }) else { continue }
            neighbours.append(other)
            taken += energies
        }
        let size = 1 + (fitShift ? 1 : 0) + neighbours.count + 2
        guard last - first + 1 >= size + 4 else { return nil }

        let middle = Double(first + last) / 2, halfSpan = Double(last - first) / 2
        // The design matrix, one row of `size` values per channel, in one buffer.
        var columns = [Double](repeating: 0, count: (last - first + 1) * size)
        var normal = [Double](repeating: 0, count: size * size), right = [Double](repeating: 0, count: size)
        for channel in first...last {
            let energy = energies[channel], width = keVPerChannel[channel], row = (channel - first) * size
            let own = group.density(at: energy, shift: shift)
            var k = row
            columns[k] = own.value * width
            k += 1
            if fitShift {
                columns[k] = own.derivative * width
                k += 1
            }
            for other in neighbours {
                columns[k] = other.density(at: energy, shift: other.followsShift ? shift : 0).value * width
                k += 1
            }
            columns[k] = 1
            columns[k + 1] = (Double(channel) - middle) / halfSpan // a curved continuum would resemble the peak
            let weight = 1 / variances[channel]
            for i in 0..<size {
                let wi = weight * columns[row + i]
                right[i] += wi * values[channel]
                for j in 0...i { normal[i * size + j] += wi * columns[row + j] }
            }
        }
        for i in 0..<size { for j in 0..<i { normal[j * size + i] = normal[i * size + j] } }
        guard let factor = Cholesky(normal, size: size), let parameters = factor.solve(right) else { return nil }
        var unit = [Double](repeating: 0, count: size)
        unit[0] = 1
        guard let areaRow = factor.solve(unit) else { return nil }
        let weights = (first...last).map { channel in
            let row = (channel - first) * size
            var sum = 0.0
            for i in 0..<size { sum += areaRow[i] * columns[row + i] }
            return sum / variances[channel]
        }
        let variance = zip(weights, first...last).reduce(0) { $0 + $1.0 * $1.0 * variances[$1.1] }
        var fit = AreaFit(area: parameters[0], variance: variance, first: first, weights: weights, windowCounts: counts[first...last].reduce(0, +))
        if fitShift, parameters[0] > 0 {
            unit = [Double](repeating: 0, count: size)
            unit[1] = 1
            guard let shiftRow = factor.solve(unit), shiftRow[1] > 0 else { return nil }
            // The derivative's coefficient is area × step.
            fit.shift = parameters[1] / parameters[0]
            fit.shiftSigma = shiftRow[1].squareRoot() / parameters[0]
        } else if fitShift {
            return nil
        }
        return fit
    }

    /// Covariance of two area estimates from this data.
    func covariance(_ a: AreaFit, _ b: AreaFit) -> Double {
        let first = max(a.first, b.first), last = min(a.first + a.weights.count, b.first + b.weights.count) - 1
        guard first <= last else { return 0 }
        return (first...last).reduce(0) { $0 + a.weights[$1 - a.first] * b.weights[$1 - b.first] * variances[$1] }
    }

    /// Covariance matrix of several area estimates from this data.
    func covariance(_ fits: [AreaFit]) -> [Double] {
        let n = fits.count
        var matrix = [Double](repeating: 0, count: n * n)
        for i in 0..<n {
            for j in 0...i {
                let value = i == j ? fits[i].variance : covariance(fits[i], fits[j])
                matrix[i * n + j] = value
                matrix[j * n + i] = value
            }
        }
        return matrix
    }
}

/// Generalised least-squares estimate of one amplitude A from estimates âₖ ≈ A·sₖ with covariance C:
/// A = sᵀC⁻¹â / sᵀC⁻¹s and Var A = 1 / sᵀC⁻¹s, the most precise unbiased linear combination. Returns the
/// combination weights too (A = Σ wₖ·âₖ). Nil when C is singular.
func combineAmplitude(_ estimates: [Double], strengths: [Double], covariance: [Double]) -> (value: Double, variance: Double, weights: [Double])? {
    guard !estimates.isEmpty, let factor = Cholesky(covariance, size: estimates.count), let inverseS = factor.solve(strengths) else { return nil }
    let information = zip(strengths, inverseS).reduce(0) { $0 + $1.0 * $1.1 }
    guard information > 0 else { return nil }
    let weights = inverseS.map { $0 / information }
    return (zip(weights, estimates).reduce(0) { $0 + $1.0 * $1.1 }, 1 / information, weights)
}

/// Cholesky factorisation of a symmetric positive-definite matrix stored row by row.
struct Cholesky {
    private let lower: [Double]
    private let size: Int

    init?(_ matrix: [Double], size: Int) {
        var l = [Double](repeating: 0, count: size * size)
        for i in 0..<size {
            for j in 0...i {
                var sum = matrix[i * size + j]
                for k in 0..<j { sum -= l[i * size + k] * l[j * size + k] }
                if i == j {
                    // Relative tolerance: a pivot this small means the columns are (nearly) dependent.
                    guard sum > 1e-12 * max(abs(matrix[i * size + i]), .leastNormalMagnitude) else { return nil }
                    l[i * size + i] = sum.squareRoot()
                } else {
                    l[i * size + j] = sum / l[j * size + j]
                }
            }
        }
        lower = l
        self.size = size
    }

    func solve(_ vector: [Double]) -> [Double]? {
        var y = vector
        for i in 0..<size {
            for k in 0..<i { y[i] -= lower[i * size + k] * y[k] }
            y[i] /= lower[i * size + i]
        }
        for i in stride(from: size - 1, through: 0, by: -1) {
            for k in (i + 1)..<size { y[i] -= lower[k * size + i] * y[k] }
            y[i] /= lower[i * size + i]
        }
        return y.allSatisfy(\.isFinite) ? y : nil
    }
}
