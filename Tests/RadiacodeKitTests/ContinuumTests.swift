import XCTest
@testable import RadiacodeKit

final class ContinuumTests: XCTestCase {
    func testSnipRemovesAPeakAndKeepsTheSlope() {
        let sigma = GammaLibrary.fwhm(at: 661.7) / 2.355
        let slope = { (channel: Int) in 2000 * exp(-Double(channel) / 300) + 20 }
        let values = (0..<1024).map { channel -> Double in
            let e = 3.0 * Double(channel)
            return slope(channel) + 4000 * exp(-(e - 661.7) * (e - 661.7) / (2 * sigma * sigma))
        }
        let calibration = Spectrum(duration: 1, a0: 0, a1: 3, a2: 0, counts: values.map { Int($0) })
        let continuum = Continuum.snip(values, calibration: calibration)
        // Under the peak (channel 220), the peak is gone; far from it, the continuum is untouched.
        XCTAssertEqual(continuum[220], slope(220), accuracy: slope(220) * 0.10)
        XCTAssertEqual(continuum[600], slope(600), accuracy: slope(600) * 0.05)
        XCTAssertTrue(zip(continuum, values).allSatisfy { $0 <= $1 + 1e-6 })
    }
}
