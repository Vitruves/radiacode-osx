import XCTest
@testable import RadiacodeKit

final class CalibrationRefinementTests: XCTestCase {
    typealias Detector = SyntheticDetector

    private func measure(_ lines: [(energy: Double, rate: Double)], _ duration: TimeInterval, drift: @escaping (Double) -> Double = Detector.drift,
                         _ generator: inout SeededGenerator) -> Spectrum {
        Detector.spectrum(Detector.add(Detector.expected(lines: lines, duration: duration, drift: drift), Detector.background(duration: duration)),
                          duration: duration, generator: &generator)
    }

    private let thorium = Detector.lines(of: "Th-232", decays: 75, extra: Detector.thoriumXRays)

    /// Fractional channel where the device reports `energy`.
    private func channel(reporting energy: Double) -> Double {
        var channel = (energy - Detector.a0) / Detector.a1
        for _ in 0..<8 {
            channel -= (Detector.a0 + Detector.a1 * channel + Detector.a2 * channel * channel - energy) / (Detector.a1 + 2 * Detector.a2 * channel)
        }
        return channel
    }

    func testCorrectsTheHighEnergyDrift() throws {
        var generator = SeededGenerator(seed: 5)
        let spectrum = measure(thorium, 3600, &generator)
        let fit = try XCTUnwrap(CalibrationRefinement.refine(spectrum, sources: [try XCTUnwrap(GammaLibrary.source(id: "Th-232"))]))
        // The device reports 2614.5 keV about 33 keV low, as the real RC-103 does.
        let tlChannel = channel(reporting: Detector.drift(2614.51))
        XCTAssertEqual(spectrum.energy(ofChannel: Int(tlChannel.rounded())), 2581, accuracy: 3)
        XCTAssertEqual(fit.energy(ofChannel: tlChannel), 2614.51, accuracy: 6)
        XCTAssertEqual(fit.energy(ofChannel: channel(reporting: Detector.drift(1460.8))), 1460.8, accuracy: 6)
        XCTAssertLessThan(fit.rmsAfter, fit.rmsBefore / 4)
        XCTAssertLessThan(fit.chiSquarePerDegree, 4)
        let anchors = fit.anchors.map(\.line.energy)
        XCTAssertTrue(anchors.contains(2614.51))
        XCTAssertFalse(anchors.contains(911.20), "911 keV is merged with 965 and 969 keV: not an anchor")
        XCTAssertEqual(fit.applied(to: spectrum).a1, fit.a1)
        XCTAssertEqual(fit.applied(to: spectrum).counts, spectrum.counts)
        var recalibrated = spectrum
        recalibrated.a1 += 0.1
        XCTAssertFalse(fit.applies(to: recalibrated))
        XCTAssertEqual(fit.applied(to: recalibrated), recalibrated)
        var resized = spectrum
        resized.counts.removeLast()
        XCTAssertFalse(fit.applies(to: resized))
        // The same through the identification.
        XCTAssertNotNil(CalibrationRefinement.refine(spectrum, analysis: SpectrumAnalyzer.analyze(spectrum)))
    }

    func testCorrectCalibrationIsLeftAlone() throws {
        var generator = SeededGenerator(seed: 9)
        let spectrum = measure(thorium, 3600, drift: { $0 }, &generator)
        let fit = try XCTUnwrap(CalibrationRefinement.refine(spectrum, sources: [try XCTUnwrap(GammaLibrary.source(id: "Th-232"))]))
        for channel in stride(from: 50.0, through: 1000, by: 50) {
            let before = spectrum.a0 + spectrum.a1 * channel + spectrum.a2 * channel * channel
            XCTAssertEqual(fit.energy(ofChannel: channel), before, accuracy: max(4, 0.004 * before))
        }
    }

    func testRefusesWithoutEnoughWellSpreadAnchors() throws {
        var generator = SeededGenerator(seed: 1)
        let thoriumSource = try XCTUnwrap(GammaLibrary.source(id: "Th-232"))
        // One minute: only the 238 keV group stands at 5 σ.
        XCTAssertNil(CalibrationRefinement.refine(measure(thorium, 60, &generator), sources: [thoriumSource]))
        // A single line.
        let caesium = measure(Detector.lines(of: "Cs-137", decays: 150), 3600, &generator)
        XCTAssertNil(CalibrationRefinement.refine(caesium, sources: [try XCTUnwrap(GammaLibrary.source(id: "Cs-137"))]))
        // Nothing identified.
        XCTAssertNil(CalibrationRefinement.refine(caesium, sources: []))
    }

    func testMisassignedLinesAreNotFollowed() throws {
        // Two lines 3 % above cobalt's are taken for Co-60: they disagree with thorium's anchors and must not
        // bend the calibration.
        var generator = SeededGenerator(seed: 12)
        let impostor = Detector.lines(of: "Co-60", decays: 20).map { (energy: $0.energy * 1.03, rate: $0.rate) }
        let spectrum = measure(thorium + impostor, 3600, &generator)
        let sources = try ["Th-232", "Co-60"].map { try XCTUnwrap(GammaLibrary.source(id: $0)) }
        if let fit = CalibrationRefinement.refine(spectrum, sources: sources) {
            XCTAssertFalse(fit.anchors.contains { $0.line.sourceID == "Co-60" })
            XCTAssertEqual(fit.energy(ofChannel: channel(reporting: Detector.drift(2614.51))), 2614.51, accuracy: 6)
        }
    }

    func testPolynomialFitRecoversAKnownLine() throws {
        let x = [0.1, 0.3, 0.5, 0.9], y = x.map { 2 + 3 * $0 }
        let fit = try XCTUnwrap(CalibrationRefinement.polynomialFit(x: x, y: y, sigma: [1, 1, 1, 1], degree: 1))
        XCTAssertEqual(fit.coefficients[0], 2, accuracy: 1e-9)
        XCTAssertEqual(fit.coefficients[1], 3, accuracy: 1e-9)
    }
}
