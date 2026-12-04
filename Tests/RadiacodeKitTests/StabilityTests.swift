import XCTest
@testable import RadiacodeKit

final class StabilityTests: XCTestCase {
    private func background(_ duration: TimeInterval) -> Spectrum {
        SyntheticDetector.noiseless(SyntheticDetector.background(duration: duration), duration: duration)
    }

    func testStandardLevelKeepsTheFormerBehaviour() {
        for duration in [60.0, 600, 1200, 3000] {
            let spectrum = background(duration)
            XCTAssertEqual(BackgroundStability.progress(of: spectrum), BackgroundStability.progress(of: spectrum, level: .standard))
        }
        XCTAssertEqual(BackgroundStability.minimumDuration, 600)
        XCTAssertEqual(BackgroundStability.Level.standard.countsPerBand, 400, accuracy: 1e-9)
    }

    func testLevelsTradePrecisionForTime() {
        let levels = BackgroundStability.Level.allCases
        XCTAssertEqual(levels.map(\.countsPerBand).map { $0.rounded() }, [100, 400, 1600])
        let spectrum = background(900)
        let progress = levels.map { BackgroundStability.progress(of: spectrum, level: $0) }
        XCTAssertEqual(progress[0], 1)
        XCTAssertLessThan(progress[1], 1)
        XCTAssertLessThan(progress[2], progress[1])
    }

    /// The synthetic background in 64 wide channels, so that rounding the expected counts to integers is
    /// negligible at any duration.
    private func coarse(_ duration: TimeInterval) -> Spectrum {
        let fine = SyntheticDetector.background(duration: duration), width = 16
        let counts = stride(from: 0, to: fine.count, by: width).map { Int(fine[$0..<($0 + width)].reduce(0, +).rounded()) }
        let (a0, a1, a2) = (SyntheticDetector.a0, SyntheticDetector.a1, SyntheticDetector.a2)
        let middle = Double(width - 1) / 2, w = Double(width)
        return Spectrum(duration: duration, a0: a0 + a1 * middle + a2 * middle * middle, a1: w * a1 + 2 * w * middle * a2, a2: w * w * a2, counts: counts)
    }

    func testRemainingTimeMatchesTheCountRates() throws {
        // Counting on at the same rates for the time announced reaches the level, and not much earlier.
        let early = coarse(240)
        for level in BackgroundStability.Level.allCases {
            let remaining = try XCTUnwrap(BackgroundStability.remainingTime(of: early, level: level))
            XCTAssertGreaterThan(remaining, 0)
            // Rounding the counts of the few wide channels in the weakest band costs up to a few percent.
            XCTAssertEqual(BackgroundStability.progress(of: coarse(240 + remaining), level: level), 1, accuracy: 0.03, "\(level)")
            XCTAssertLessThan(BackgroundStability.progress(of: coarse(240 + 0.5 * remaining), level: level), 0.9, "\(level)")
            XCTAssertEqual(try XCTUnwrap(BackgroundStability.remainingTime(of: coarse(240 + remaining), level: level)), 0, accuracy: 0.1 * remaining)
        }
        XCTAssertEqual(try XCTUnwrap(BackgroundStability.remainingTime(of: coarse(3600), level: .fast)), 0)
        // The synthetic background has the real one's shape: the weakest significant band gets about
        // 0.28 counts per second, so the standard level's 400 counts take about 24 minutes.
        XCTAssertEqual(240 + (try XCTUnwrap(BackgroundStability.remainingTime(of: early, level: .standard))), 24 * 60, accuracy: 180)
        XCTAssertNil(BackgroundStability.remainingTime(of: Spectrum(duration: 0, a0: 0, a1: 3, a2: 0, counts: [Int](repeating: 0, count: 1024))))
    }

    func testShortestDurationAppliesEvenWithManyCounts() throws {
        // A strong source fills every band in a minute, but radon swings need the level's shortest duration.
        let busy = SyntheticDetector.noiseless(SyntheticDetector.background(duration: 60).map { $0 * 100 }, duration: 60)
        XCTAssertEqual(BackgroundStability.progress(of: busy, level: .fast), 60.0 / 300, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(BackgroundStability.remainingTime(of: busy, level: .precise)), 1800 - 60, accuracy: 1e-6)
    }

    func testBandsCoverTheRangeAndFlagTheSmallOnes() throws {
        let spectrum = background(900)
        let bands = try XCTUnwrap(BackgroundStability.bands(of: spectrum))
        XCTAssertEqual(bands.count, 8)
        for (band, next) in zip(bands, bands.dropFirst()) { XCTAssertEqual(band.energies.upperBound, next.energies.lowerBound, accuracy: 1e-6) }
        XCTAssertEqual(bands[0].energies.lowerBound, PeakFinder.minimumEnergy, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(bands.last).energies.upperBound, spectrum.energyRange.upperBound, accuracy: 1e-6)
        let total = bands.reduce(0) { $0 + $1.counts }
        for band in bands { XCTAssertEqual(band.isSignificant, band.counts >= 0.02 * total) }
        // The weakest significant band is the one the progress follows.
        let weakest = try XCTUnwrap(bands.filter(\.isSignificant).map(\.counts).min())
        XCTAssertEqual(BackgroundStability.progress(of: spectrum, level: .precise), min(weakest / 1600, 900.0 / 1800), accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(BackgroundStability.Band(energies: 1...2, counts: 400, isSignificant: true).relativePrecision), 0.05, accuracy: 1e-12)
    }
}
