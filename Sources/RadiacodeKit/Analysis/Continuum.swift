import Foundation

public enum Continuum {
    /// Continuum under the peaks, by the SNIP algorithm (Ryan et al. 1988, as refined by Morháč et al. 1997):
    /// each channel is repeatedly replaced by the mean of its two neighbours `p` channels away whenever that
    /// mean is lower, which erodes anything narrower than the clipping window and leaves the slow continuum.
    /// The counts are first compressed by the LLS operator (log-log-square-root) so that large and small peaks
    /// are clipped alike. The window follows the detector's resolution: `widths` peak widths (FWHM) on each
    /// side, and it shrinks from its largest value down to one channel, which avoids eating into the edges of
    /// broad structures.
    public static func snip(_ values: [Double], calibration: Spectrum, widths: Double = 2) -> [Double] {
        guard values.count > 2 else { return values }
        var v = values.map { log(log(($0 < 0 ? 0 : $0 + 1).squareRoot() + 1) + 1) }
        let window: [Int] = values.indices.map { channel in
            let keVPerChannel = calibration.keVPerChannel(at: channel)
            guard keVPerChannel > 0 else { return 1 }
            return max(1, Int((widths * GammaLibrary.fwhm(at: calibration.energy(ofChannel: channel)) / keVPerChannel).rounded(.up)))
        }
        var p = window.max() ?? 1
        while p >= 1 {
            var next = v
            for channel in p..<(v.count - p) where window[channel] >= p {
                next[channel] = min(v[channel], (v[channel - p] + v[channel + p]) / 2)
            }
            v = next
            p -= 1
        }
        return v.map { value in
            let root = exp(exp(value) - 1) - 1
            return max(root * root - 1, 0)
        }
    }
}
