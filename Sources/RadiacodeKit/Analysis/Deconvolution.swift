import Foundation

public enum Deconvolution {
    /// Share of the detector's peak width that is removed. Taking all of it would turn every statistical
    /// fluctuation of the continuum into a spike; at 80 %, a peak keeps 60 % of its width.
    static let widthShare = 0.8

    /// The spectrum with most of the detector's blur removed, by the Richardson-Lucy iteration (Richardson
    /// 1972, Lucy 1974): the estimate is blurred again by the peak shape, compared with the data, and each
    /// channel corrected by the ratio, which keeps every value positive and the total number of counts.
    /// The peak shape is a Gaussian whose width follows the detector's resolution along the energy scale.
    ///
    /// Peaks the crystal merges come apart when they are about one width from each other and well counted.
    /// It is a way of looking at the spectrum, not a measurement: areas move between neighbouring channels
    /// and the noise is amplified, so the peak search and the identification never use it.
    public static func sharpen(_ values: [Double], calibration: Spectrum, iterations: Int = 20) -> [Double] {
        let count = values.count
        guard count > 2, iterations > 0 else { return values }
        let data = values.map { max($0, 0) }
        let kernels: [(start: Int, weights: [Double])] = (0..<count).map { channel in
            let keVPerChannel = calibration.keVPerChannel(at: channel)
            let width = widthShare * GammaLibrary.fwhm(at: calibration.energy(ofChannel: channel)) / fwhmPerSigma
            let sigma = keVPerChannel > 0 ? max(width / keVPerChannel, 0.3) : 0.3
            let reach = Int((3 * sigma).rounded(.up))
            let start = max(0, channel - reach), end = min(count - 1, channel + reach)
            let shape = (start...end).map { exp(-0.5 * pow(Double($0 - channel) / sigma, 2)) }
            let sum = shape.reduce(0, +)
            return (start, shape.map { $0 / sum })
        }
        var estimate = data
        var blurred = [Double](repeating: 0, count: count)
        for _ in 0..<iterations {
            for index in blurred.indices { blurred[index] = 0 }
            for channel in 0..<count where estimate[channel] > 0 {
                let kernel = kernels[channel]
                for (offset, weight) in kernel.weights.enumerated() { blurred[kernel.start + offset] += estimate[channel] * weight }
            }
            for channel in 0..<count where estimate[channel] > 0 {
                let kernel = kernels[channel]
                var correction = 0.0
                for (offset, weight) in kernel.weights.enumerated() where blurred[kernel.start + offset] > 0 {
                    correction += weight * data[kernel.start + offset] / blurred[kernel.start + offset]
                }
                estimate[channel] *= correction
            }
        }
        return estimate
    }
}

extension SourceScreening {
    /// Measurement time still needed for a source that shows below the threshold to reach it, if it goes on
    /// showing at the same rate: the significance of a steady signal grows as the square root of the time.
    /// Nil for a detected source, one whose pattern does not hold, or one below 2 σ, where the estimate
    /// would only extrapolate noise.
    public func remainingTime(for sourceID: String, measured duration: TimeInterval) -> TimeInterval? {
        guard duration > 0, let evidence = sources.first(where: { $0.id == sourceID }),
              !evidence.isDetected, evidence.matchesPattern, evidence.significance >= 2, evidence.significance < threshold else { return nil }
        let ratio = threshold / evidence.significance
        return duration * (ratio * ratio - 1)
    }
}
