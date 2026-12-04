import XCTest
@testable import RadiacodeKit

final class DetectionTests: XCTestCase {
    /// Flat continuum of `level` counts per channel at 3 keV per channel, plus an optional Gaussian line.
    private func spectrum(level: Double, lineArea: Double = 0, at energy: Double = 661.7, duration: TimeInterval = 3600) -> Spectrum {
        let sigma = GammaLibrary.fwhm(at: energy) / 2.355
        let counts = (0..<1024).map { channel -> Int in
            let e = 3.0 * Double(channel)
            let peak = lineArea * 3 / (sigma * (2 * Double.pi).squareRoot()) * exp(-(e - energy) * (e - energy) / (2 * sigma * sigma))
            return Int((level + peak).rounded())
        }
        return Spectrum(duration: duration, a0: 0, a1: 3, a2: 0, counts: counts)
    }

    func testFitPointsFollowTheLineOnItsContinuum() throws {
        let fit = try XCTUnwrap(Detection.fit(spectrum(level: 100, lineArea: 5000), line: GammaLine(energy: 661.7, emitter: "Cs-137", intensity: 0.85, sourceID: "Cs-137")))
        XCTAssertGreaterThan(fit.points.count, 8)
        for point in fit.points {
            XCTAssertEqual(point.continuum, 100, accuracy: 2)
            XCTAssertEqual(point.model, point.value, accuracy: 3)
            XCTAssertLessThan(abs(point.residual), 0.5)
        }
        // The fitted curve holds the area: summed over the window, 99.96 % of a Gaussian lies within ±1.5 FWHM.
        XCTAssertEqual(fit.points.reduce(0) { $0 + $1.model - $1.continuum }, fit.area, accuracy: 0.01 * fit.area)
    }

    func testFlatContinuumIsNotDetected() throws {
        let result = try XCTUnwrap(Detection.analyze(spectrum(level: 100), energy: 661.7))
        XCTAssertEqual(result.net, 0, accuracy: 1e-9)
        XCTAssertFalse(result.isDetected)
        XCTAssertNil(result.timeToDetection)
        // Poisson: σ₀² = B·(1 + n/2m), with n channels in the region and m in each sideband.
        let n = Double(result.channels.count), m = Double(max(2, result.channels.count / 2))
        XCTAssertEqual(result.sigmaNull, (100 * n * (1 + n / (2 * m))).squareRoot(), accuracy: 1e-6)
        XCTAssertEqual(result.detectionLimit, 2.71 + 2 * result.decisionThreshold, accuracy: 1e-9)
    }

    func testStrongLineIsDetectedWithItsArea() throws {
        let result = try XCTUnwrap(Detection.analyze(spectrum(level: 100, lineArea: 5000), energy: 661.7))
        XCTAssertTrue(result.isDetected)
        XCTAssertEqual(result.net, 5000, accuracy: 5000 * 0.05) // ±1 FWHM holds 98 % of the line
        XCTAssertEqual(result.netRate, result.net / 3600, accuracy: 1e-9)
        XCTAssertLessThan(try XCTUnwrap(result.timeToDetection), 3600)
    }

    func testWeakLineNeedsALongerMeasurement() throws {
        let result = try XCTUnwrap(Detection.analyze(spectrum(level: 400, lineArea: 150), energy: 661.7))
        XCTAssertFalse(result.isDetected)
        XCTAssertGreaterThan(try XCTUnwrap(result.timeToDetection), 3600)
    }

    func testMatchingBackgroundRemovesTheLine() throws {
        let sample = spectrum(level: 100, lineArea: 5000)
        let result = try XCTUnwrap(Detection.analyze(sample, subtracting: sample, energy: 661.7))
        XCTAssertEqual(result.net, 0, accuracy: 1e-6)
        XCTAssertFalse(result.isDetected)
    }

    func testLineAtTheEdgeOfTheSpectrumIsRejected() {
        XCTAssertNil(Detection.analyze(spectrum(level: 100), energy: 3060))
    }

    func testFitRecoversTheAreaOfALine() throws {
        let line = try XCTUnwrap(GammaLibrary.source(id: "Cs-137")?.lines.first)
        let fit = try XCTUnwrap(Detection.fit(spectrum(level: 100, lineArea: 5000, at: line.energy), line: line))
        XCTAssertEqual(fit.area, 5000, accuracy: 5000 * 0.02)
        XCTAssertGreaterThan(fit.significance, 20)
        let empty = try XCTUnwrap(Detection.fit(spectrum(level: 100), line: line))
        XCTAssertEqual(empty.area, 0, accuracy: 1e-6)
    }

    func testFitIsMoreSensitiveThanCountingTheRegion() throws {
        let line = try XCTUnwrap(GammaLibrary.source(id: "Cs-137")?.lines.first)
        let sample = spectrum(level: 400, lineArea: 600, at: line.energy)
        let fit = try XCTUnwrap(Detection.fit(sample, line: line))
        let region = try XCTUnwrap(Detection.analyze(sample, energy: line.energy))
        XCTAssertGreaterThan(fit.significance, region.net / region.sigma)
    }

    func testSearchCombinesTheLinesOfASource() throws {
        let source = try XCTUnwrap(GammaLibrary.source(id: "Cs-137"))
        let found = Detection.search(spectrum(level: 100, lineArea: 5000, at: source.lines[0].energy), source: source)
        XCTAssertGreaterThan(found.combinedSignificance, 20)
        XCTAssertEqual(found.backgroundNoiseShare, 0)
        let absent = Detection.search(spectrum(level: 100), source: source)
        XCTAssertEqual(absent.combinedSignificance, 0, accuracy: 1e-6)
        // An equally long background carries half of the noise.
        let flat = spectrum(level: 100)
        XCTAssertEqual(Detection.search(flat, subtracting: flat, source: source).backgroundNoiseShare, 0.5, accuracy: 1e-9)
    }

    func testNeighbouringPeakIsNotMistakenForContinuum() throws {
        // A strong peak 80 keV below an empty line: without fitting it too, the line's area comes out far from zero.
        let line = try XCTUnwrap(GammaLibrary.source(id: "Cs-137")?.lines.first)
        let sample = spectrum(level: 100, lineArea: 20000, at: 583.2)
        let alone = try XCTUnwrap(Detection.fit(sample, line: line))
        let together = try XCTUnwrap(Detection.fit(sample, line: line, interferers: [583.2]))
        XCTAssertGreaterThan(abs(alone.significance), 5)
        XCTAssertLessThan(abs(together.significance), 1)
    }

    func testBackgroundBecomesStableWithCounts() {
        // 100 counts per channel fill every band; 1 count per channel leaves the narrow low-energy bands short.
        XCTAssertEqual(BackgroundStability.progress(of: spectrum(level: 100, lineArea: 0, at: 661.66)), 1)
        XCTAssertLessThan(BackgroundStability.progress(of: spectrum(level: 1, lineArea: 0, at: 661.66)), 1)
    }

    func testLoneLowLineBesideAnIdentifiedSourceIsImprobable() throws {
        func peak(_ energy: Double) -> Peak {
            Peak(channel: Int(energy), energy: energy, netCounts: 1000, significance: 10, fwhm: GammaLibrary.fwhm(at: energy))
        }
        // Thorium's main lines, and a peak at 60 keV that only americium's single line could explain.
        let withThorium = IsotopeIdentifier.identify(peaks: [60, 238.6, 338.3, 583.2, 911.2, 2614.5].map(peak), energyRange: 20...2800)
        XCTAssertEqual(withThorium.first { $0.id == "Th-232" }?.confidence, .highlyProbable)
        XCTAssertEqual(withThorium.first { $0.id == "Am-241" }?.confidence, .improbable)
        // Alone, the same peak leaves americium possible.
        let alone = IsotopeIdentifier.identify(peaks: [peak(60)], energyRange: 20...2800)
        XCTAssertEqual(alone.first { $0.id == "Am-241" }?.confidence, .possible)
    }

    func testFitSignificanceIsCalibratedAtFewCountsPerChannel() throws {
        // Without a line, the fitted area over its standard deviation must cross Currie's decision threshold
        // (1.645) about 5 % of the time, whatever the counts per channel.
        let line = try XCTUnwrap(GammaLibrary.source(id: "Cs-137")?.lines.first)
        var generator = SeededGenerator(seed: 17)
        for level in [3.0, 10.0] {
            var values: [Double] = []
            for _ in 0..<400 {
                let spectrum = Spectrum(duration: 3600, a0: 0, a1: 3, a2: 0, counts: (0..<1024).map { _ in generator.poisson(level) })
                values.append(try XCTUnwrap(Detection.fit(spectrum, line: line)).significance)
            }
            let mean = values.reduce(0, +) / Double(values.count)
            let deviation = (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)).squareRoot()
            let crossings = Double(values.filter { $0 > 1.645 }.count) / Double(values.count)
            XCTAssertEqual(mean, 0, accuracy: 0.15, "\(level) counts per channel")
            XCTAssertEqual(deviation, 1, accuracy: 0.12, "\(level) counts per channel")
            XCTAssertEqual(crossings, 0.05, accuracy: 0.025, "\(level) counts per channel")
        }
    }

    func testFitReachesTheTopOfTheRange() throws {
        // With the RC-103's calibration, 2614.5 keV ± 1.5 FWHM runs into the overflow channel: the window is
        // cut short instead of the line being refused.
        let line = try XCTUnwrap(GammaLibrary.source(id: "Th-232")?.lines.first { $0.energy == 2614.51 })
        let lines = SyntheticDetector.lines(of: "Th-232", decays: 75)
        let spectrum = SyntheticDetector.noiseless(SyntheticDetector.add(SyntheticDetector.expected(lines: lines, duration: 3600),
                                                                         SyntheticDetector.background(duration: 3600)), duration: 3600)
        XCTAssertGreaterThan(try XCTUnwrap(Detection.fit(spectrum, line: line)).significance, 10)
    }
}
