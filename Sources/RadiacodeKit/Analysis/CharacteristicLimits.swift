import Foundation

/// What ISO 11929 says of a measured quantity that cannot be negative (a net count, an activity), from its
/// value and standard uncertainty: the best estimate, the interval that holds the true value with 95 %
/// probability, and the limit it stays under with 95 % probability. Unlike value ± uncertainty, none of
/// them goes below zero, which matters exactly when the signal is weak.
public struct CharacteristicLimits: Sendable, Equatable {
    public let bestEstimate: Double
    public let lower: Double
    public let upper: Double
    /// One-sided: the true value is below it with 95 % probability. What to report when nothing is detected.
    public let upperLimit: Double

    /// `value` and `sigma` in any one unit. Nil without a positive uncertainty.
    public init?(value: Double, sigma: Double, coverage: Double = 0.95) {
        guard sigma > 0, value.isFinite else { return nil }
        let gamma = 1 - coverage
        // Probability that the quantity is positive given the measurement: the normal law cut at zero.
        let omega = Self.normalCDF(value / sigma)
        guard omega > 0 else { return nil }
        bestEstimate = value + sigma * exp(-value * value / (2 * sigma * sigma)) / (omega * (2 * Double.pi).squareRoot())
        lower = max(0, value - sigma * Self.normalQuantile(omega * (1 - gamma / 2)))
        upper = value + sigma * Self.normalQuantile(1 - omega * gamma / 2)
        upperLimit = value + sigma * Self.normalQuantile(1 - omega * gamma)
    }

    static func normalCDF(_ x: Double) -> Double { 0.5 * erfc(-x / 2.squareRoot()) }

    /// Inverse of the normal distribution function (Acklam's rational approximation, relative error 1e-9
    /// after one Halley step).
    static func normalQuantile(_ p: Double) -> Double {
        guard p > 0 else { return -.infinity }
        guard p < 1 else { return .infinity }
        let a = [-3.969683028665376e+01, 2.209460984245205e+02, -2.759285104469687e+02, 1.383577518672690e+02, -3.066479806614716e+01, 2.506628277459239e+00]
        let b = [-5.447609879822406e+01, 1.615858368580409e+02, -1.556989798598866e+02, 6.680131188771972e+01, -1.328068155288572e+01]
        let c = [-7.784894002430293e-03, -3.223964580411365e-01, -2.400758277161838e+00, -2.549732539343734e+00, 4.374664141464968e+00, 2.938163982698783e+00]
        let d = [7.784695709041462e-03, 3.224671290700398e-01, 2.445134137142996e+00, 3.754408661907416e+00]
        var x: Double
        if p < 0.02425 {
            let q = (-2 * log(p)).squareRoot()
            x = (((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) / ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1)
        } else if p > 1 - 0.02425 {
            let q = (-2 * log(1 - p)).squareRoot()
            x = -(((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) / ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1)
        } else {
            let q = p - 0.5, r = q * q
            x = (((((a[0] * r + a[1]) * r + a[2]) * r + a[3]) * r + a[4]) * r + a[5]) * q / (((((b[0] * r + b[1]) * r + b[2]) * r + b[3]) * r + b[4]) * r + 1)
        }
        let error = normalCDF(x) - p
        let step = error * (2 * Double.pi).squareRoot() * exp(x * x / 2)
        return x - step / (1 + x * step / 2)
    }
}

extension LineFit {
    /// ISO 11929 limits of the line's net counts.
    public var limits: CharacteristicLimits? { CharacteristicLimits(value: area, sigma: sigma) }
}
