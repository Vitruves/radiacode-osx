@testable import RadiacodeKit
import XCTest

final class DeconvolutionTests: XCTestCase {
    func testMergedLinesComeApartAndCountsAreKept() {
        let calibration = Spectrum(duration: 600, a0: 0, a1: 3, a2: 0, counts: [Int](repeating: 0, count: 1024))
        var values = [Double](repeating: 20, count: 1024)
        for (energy, area) in [(295.2, 6000.0), (351.9, 9000.0)] {
            let sigma = GammaLibrary.fwhm(at: energy) / fwhmPerSigma
            for channel in values.indices {
                let distance = (calibration.energy(ofChannel: channel) - energy) / sigma
                values[channel] += area * 3 / (sigma * (2 * Double.pi).squareRoot()) * exp(-0.5 * distance * distance)
            }
        }
        let sharp = Deconvolution.sharpen(values, calibration: calibration)
        XCTAssertEqual(sharp.reduce(0, +), values.reduce(0, +), accuracy: values.reduce(0, +) * 0.01)

        func valley(_ spectrum: [Double]) -> Double {
            let low = spectrum[98...117].min()!, peaks = min(spectrum[94...102].max()!, spectrum[113...121].max()!)
            return low / peaks
        }
        XCTAssertLessThan(valley(sharp), 0.5 * valley(values))
        let top = sharp.indices.max { sharp[$0] < sharp[$1] }!
        XCTAssertEqual(calibration.energy(ofChannel: top), 351.9, accuracy: 4)
    }
}
