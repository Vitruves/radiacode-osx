import Foundation

/// A spectrum measured on a known source, used as a shape to look for in other spectra.
public struct ReferenceShape: Sendable {
    public let id: String
    /// Counts per second in each channel.
    public let rates: [Double]

    public init(id: String, rates: [Double]) {
        (self.id, self.rates) = (id, rates)
    }

    /// The shape of `spectrum`, less `background` when it is on the same energy grid. Channels the
    /// background exceeds are left at zero.
    public init?(id: String, spectrum: Spectrum, subtracting background: Spectrum? = nil) {
        guard spectrum.duration > 0 else { return nil }
        var rates = spectrum.counts.map { Double($0) / spectrum.duration }
        if let background, spectrum.backgroundMismatch(with: background) == nil {
            for channel in rates.indices { rates[channel] = max(0, rates[channel] - Double(background.counts[channel]) / background.duration) }
        }
        self.init(id: id, rates: rates)
    }
}

/// A spectrum explained as a sum of reference shapes.
public struct Decomposition: Sendable {
    public struct Part: Identifiable, Sendable {
        public let id: String
        /// How many times the reference is in the spectrum: 1 for the same source at the same place.
        public let amount: Double
        public let sigma: Double
        /// Counts per second it accounts for, and its share of the spectrum's counts (0…1).
        public let rate: Double
        public let share: Double
    }

    /// Largest share first; references the fit leaves out have an amount of zero.
    public let parts: [Part]
    /// χ² per degree of freedom: near 1 when the references explain the spectrum, well above when
    /// something in it is none of them.
    public let chiSquarePerDegree: Double
    /// Share of the counts the references leave unexplained (positive) or over-explain (negative).
    public let unexplained: Double
}

public enum SpectrumDecomposition {
    /// Fits `spectrum` as a sum of `references` with amounts that cannot be negative (Lawson and Hanson's
    /// non-negative least squares), on the usable channels gathered into bins half a peak width wide and
    /// weighted by their Poisson variance. It uses the whole spectrum, continuum included, where the line
    /// fits use the peaks alone: sources with few or blended lines are told apart by their overall shape.
    /// The references must come from the same detector and energy grid. Nil without a usable channel.
    public static func fit(_ spectrum: Spectrum, references: [ReferenceShape]) -> Decomposition? {
        let count = spectrum.counts.count
        let references = references.filter { $0.rates.count == count }
        guard spectrum.duration > 0, !references.isEmpty, count > 16,
              let first = (0..<count).first(where: { spectrum.energy(ofChannel: $0) >= PeakFinder.minimumEnergy }) else { return nil }
        var bins: [Range<Int>] = []
        var start = first
        while start < count - 1 {
            let width = spectrum.keVPerChannel(at: start)
            let size = width > 0 ? max(1, Int((0.5 * GammaLibrary.fwhm(at: spectrum.energy(ofChannel: start)) / width).rounded())) : 1
            let end = min(count - 1, start + size)
            bins.append(start..<end)
            start = end
        }
        guard bins.count > references.count else { return nil }
        let measured = bins.map { $0.reduce(0.0) { $0 + Double(spectrum.counts[$1]) } }
        let weights = measured.map { 1 / ($0 + 1).squareRoot() }
        let columns = references.map { reference in
            bins.indices.map { bin in bins[bin].reduce(0.0) { $0 + reference.rates[$1] } * spectrum.duration * weights[bin] }
        }
        let target = zip(measured, weights).map { $0 * $1 }
        guard let solution = NNLS.solve(columns: columns, target: target) else { return nil }

        let total = measured.reduce(0, +)
        var chiSquare = 0.0, explained = 0.0
        for bin in bins.indices {
            let model = references.indices.reduce(0.0) { $0 + solution.amounts[$1] * columns[$1][bin] }
            chiSquare += (target[bin] - model) * (target[bin] - model)
            explained += model / weights[bin]
        }
        let parts = references.indices.map { index -> Decomposition.Part in
            let rate = solution.amounts[index] * bins.reduce(0.0) { $0 + $1.reduce(0.0) { $0 + references[index].rates[$1] } }
            return .init(id: references[index].id, amount: solution.amounts[index], sigma: solution.sigmas[index], rate: rate, share: total > 0 ? rate * spectrum.duration / total : 0)
        }
        let degrees = bins.count - solution.amounts.filter { $0 > 0 }.count
        return Decomposition(parts: parts.sorted { $0.share > $1.share }, chiSquarePerDegree: degrees > 0 ? chiSquare / Double(degrees) : 0, unexplained: total > 0 ? 1 - explained / total : 0)
    }
}

/// Least squares with non-negative unknowns: minimise ‖Ax − b‖ subject to x ≥ 0 (Lawson and Hanson,
/// Solving Least Squares Problems, 1974, chapter 23). Unknowns enter the fit one at a time, the one the
/// residual calls for most; whenever the unconstrained solution on those in play turns one negative, the
/// step is cut short where the first reaches zero and that unknown leaves.
enum NNLS {
    /// `columns` are the columns of A. Returns the amounts and their standard deviations for unit-variance
    /// rows (zero for unknowns held at zero). Nil when the columns in play are dependent.
    static func solve(columns: [[Double]], target: [Double]) -> (amounts: [Double], sigmas: [Double])? {
        let n = columns.count
        func dot(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).reduce(0) { $0 + $1.0 * $1.1 } }
        let gram = columns.map { a in columns.map { dot(a, $0) } }
        let projection = columns.map { dot($0, target) }
        var x = [Double](repeating: 0, count: n)
        var passive: [Int] = []

        func leastSquares(_ set: [Int]) -> [Double]? {
            let matrix = set.flatMap { i in set.map { gram[i][$0] } }
            return Cholesky(matrix, size: set.count)?.solve(set.map { projection[$0] })
        }

        for _ in 0..<(3 * n + 3) {
            let gradient = (0..<n).map { i in projection[i] - (0..<n).reduce(0.0) { $0 + gram[i][$1] * x[$1] } }
            let scale = projection.map(abs).max() ?? 0
            guard let entering = (0..<n).filter({ !passive.contains($0) }).max(by: { gradient[$0] < gradient[$1] }),
                  gradient[entering] > 1e-10 * max(scale, 1) else { break }
            passive.append(entering)
            while true {
                guard let trial = leastSquares(passive) else {
                    passive.removeAll { $0 == entering }
                    return finish(x, passive, gram)
                }
                if trial.allSatisfy({ $0 > 0 }) {
                    for (k, i) in passive.enumerated() { x[i] = trial[k] }
                    break
                }
                var alpha = 1.0
                for (k, i) in passive.enumerated() where trial[k] <= 0 { alpha = min(alpha, x[i] / (x[i] - trial[k])) }
                for (k, i) in passive.enumerated() { x[i] += alpha * (trial[k] - x[i]) }
                let leaving = passive.filter { x[$0] <= 1e-12 }
                guard !leaving.isEmpty else { break }
                for i in leaving { x[i] = 0 }
                passive.removeAll(where: leaving.contains)
                if passive.isEmpty { break }
            }
        }
        return finish(x, passive, gram)
    }

    private static func finish(_ x: [Double], _ passive: [Int], _ gram: [[Double]]) -> (amounts: [Double], sigmas: [Double])? {
        var sigmas = [Double](repeating: 0, count: x.count)
        let set = passive.filter { x[$0] > 0 }
        if !set.isEmpty {
            guard let factor = Cholesky(set.flatMap { i in set.map { gram[i][$0] } }, size: set.count) else { return nil }
            for (k, i) in set.enumerated() {
                var unit = [Double](repeating: 0, count: set.count)
                unit[k] = 1
                sigmas[i] = (factor.solve(unit)?[k] ?? 0).squareRoot()
            }
        }
        return (x, sigmas)
    }
}
