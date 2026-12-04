import XCTest
@testable import RadiacodeKit

final class BackgroundComparisonTests: XCTestCase {
    typealias Detector = SyntheticDetector

    private func measure(_ lines: [(energy: Double, rate: Double)], _ duration: TimeInterval, _ generator: inout SeededGenerator) -> Spectrum {
        Detector.spectrum(Detector.add(Detector.expected(lines: lines, duration: duration), Detector.background(duration: duration)),
                          duration: duration, generator: &generator)
    }

    private let potassium = Detector.lines(of: "K-40", decays: 25)

    func testDisjointEnergyRangesHaveNoComparableLines() throws {
        let counts = Array(repeating: 1, count: 32)
        let sample = Spectrum(duration: 1, a0: 30, a1: 1, a2: 0, counts: counts)
        let background = Spectrum(duration: 1, a0: 100, a1: 1, a2: 0, counts: counts)
        let source = try XCTUnwrap(GammaLibrary.source(id: "K-40"))
        XCTAssertNil(BackgroundComparison.source(source, measurement: sample, background: background))
    }

    func testLineOnlyInTheSampleComesFromTheSample() throws {
        var generator = SeededGenerator(seed: 2)
        let background = measure(potassium, 3600, &generator)
        let sample = measure(potassium + Detector.lines(of: "Cs-137", decays: 4), 1200, &generator)
        let peaks = SpectrumAnalyzer.analyze(sample).peaks
        let compared = BackgroundComparison.peaks(peaks, measurement: sample, background: background)

        let caesium = try XCTUnwrap(compared.first { abs($0.peak.energy - 661.7) < 20 })
        XCTAssertEqual(caesium.excess.origin, .sample)
        XCTAssertLessThan(abs(caesium.excess.backgroundShare ?? 1), 0.1)
        let potassiumPeak = try XCTUnwrap(compared.first { abs($0.peak.energy - 1460.8) < 40 })
        XCTAssertEqual(potassiumPeak.excess.origin, .background)
        XCTAssertLessThan(abs(potassiumPeak.excess.significance), 3)
        XCTAssertEqual(potassiumPeak.excess.backgroundShare ?? 0, 1, accuracy: 0.3)
    }

    func testLineInBothIsSplitByRate() throws {
        var generator = SeededGenerator(seed: 4)
        let background = measure(Detector.lines(of: "Cs-137", decays: 4), 3600, &generator)
        let sample = measure(Detector.lines(of: "Cs-137", decays: 12), 900, &generator)
        let peak = try XCTUnwrap(SpectrumAnalyzer.analyze(sample).peaks.first { abs($0.energy - 661.7) < 20 })
        let excess = try XCTUnwrap(BackgroundComparison.peaks([peak], measurement: sample, background: background).first).excess
        XCTAssertEqual(excess.origin, .sampleAndBackground)
        XCTAssertEqual(excess.backgroundShare ?? 0, 1.0 / 3, accuracy: 0.06)
        XCTAssertEqual(excess.excessRate, excess.measurementRate - excess.backgroundRate, accuracy: 1e-12)
    }

    func testExcessSignificanceIsCalibrated() {
        // Same line rate in both: the excess divided by its standard deviation spreads like a standard normal.
        var generator = SeededGenerator(seed: 8)
        var values: [Double] = []
        for _ in 0..<150 {
            let background = measure(potassium, 1800, &generator), sample = measure(potassium, 600, &generator)
            let peak = Peak(channel: 0, energy: 1460.8, netCounts: 0, significance: 0, fwhm: GammaLibrary.fwhm(at: 1460.8))
            if let excess = BackgroundComparison.peaks([peak], measurement: sample, background: background).first?.excess {
                values.append(excess.significance)
            }
        }
        XCTAssertEqual(values.count, 150)
        let mean = values.reduce(0, +) / Double(values.count)
        let deviation = (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)).squareRoot()
        XCTAssertEqual(mean, 0, accuracy: 0.25)
        XCTAssertEqual(deviation, 1, accuracy: 0.25)
    }

    func testSourceExcessCombinesTheLines() throws {
        var generator = SeededGenerator(seed: 6)
        let background = measure(potassium, 3600, &generator)
        let sample = measure(potassium + Detector.lines(of: "Th-232", decays: 3), 1800, &generator)
        let peaks = SpectrumAnalyzer.analyze(sample).peaks
        let thorium = try XCTUnwrap(BackgroundComparison.source(try XCTUnwrap(GammaLibrary.source(id: "Th-232")), measurement: sample, background: background, peaks: peaks))
        XCTAssertEqual(thorium.excess.origin, .sample)
        XCTAssertGreaterThan(thorium.groups, 3)
        let k40 = try XCTUnwrap(BackgroundComparison.source(try XCTUnwrap(GammaLibrary.source(id: "K-40")), measurement: sample, background: background, peaks: peaks))
        XCTAssertEqual(k40.excess.origin, .background)
    }

    func testOriginRules() {
        func excess(_ m: Double, _ ms: Double, _ b: Double, _ bs: Double) -> Excess {
            Excess(measurementRate: m, measurementSigma: ms, backgroundRate: b, backgroundSigma: bs)
        }
        XCTAssertEqual(excess(10, 1, 0, 1).origin, .sample)
        XCTAssertEqual(excess(10, 1, 5, 1).origin, .sampleAndBackground)
        XCTAssertEqual(excess(5, 1, 5, 1).origin, .background)
        XCTAssertEqual(excess(1, 1, 1, 1).origin, .undetermined)
        XCTAssertEqual(excess(10, 0.3, 5, 0.4).excessSigma, 0.5, accuracy: 1e-12)
        XCTAssertNil(excess(0, 1, 1, 1).backgroundShare)
    }
}
