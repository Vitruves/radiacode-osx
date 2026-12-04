@testable import RadiacodeKit
import XCTest

final class ResolutionTests: XCTestCase {
    /// The synthetic detector's peaks are 8.8 % wide at 662 keV, against the 8.4 % assumed.
    func testTheWidthOfCleanLinesIsMeasured() throws {
        var generator = SeededGenerator(seed: 11)
        let sources = ["Cs-137", "K-40"].compactMap(GammaLibrary.source(id:))
        var expected = SyntheticDetector.background(duration: 1800)
        let lines = [(661.66, 60.0), (1460.8, 60.0)].map { (energy: $0.0, rate: $0.1) }
        for (channel, value) in SyntheticDetector.expected(lines: lines, duration: 1800).enumerated() { expected[channel] += value }
        let spectrum = SyntheticDetector.spectrum(expected, duration: 1800, generator: &generator)

        let estimate = try XCTUnwrap(Resolution.measure(spectrum, sources: sources))
        XCTAssertEqual(estimate.relativeWidth, 0.088, accuracy: 0.004)
        XCTAssertGreaterThanOrEqual(estimate.lineCount, 2)
        XCTAssertLessThan(estimate.sigma, 0.05)
    }

    /// Two lines a width and a half apart: width and positions trade against each other, so neither is used.
    func testADoubletIsLeftOut() {
        var generator = SeededGenerator(seed: 5)
        var expected = SyntheticDetector.background(duration: 1800)
        let lines = [(1173.2, 40.0), (1332.5, 40.0)].map { (energy: $0.0, rate: $0.1) }
        for (channel, value) in SyntheticDetector.expected(lines: lines, duration: 1800).enumerated() { expected[channel] += value }
        let spectrum = SyntheticDetector.spectrum(expected, duration: 1800, generator: &generator)
        XCTAssertNil(Resolution.measure(spectrum, sources: [GammaLibrary.source(id: "Co-60")!]))
    }

    func testNothingIsMeasuredWithoutALine() {
        var generator = SeededGenerator(seed: 3)
        let spectrum = SyntheticDetector.spectrum(SyntheticDetector.background(duration: 600), duration: 600, generator: &generator)
        XCTAssertNil(Resolution.measure(spectrum, sources: [GammaLibrary.source(id: "Cs-137")!]))
    }
}
