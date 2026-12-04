@testable import RadiacodeKit
import XCTest

final class AssociatedRadiationTests: XCTestCase {
    func testRadiumAndItsDaughters() throws {
        let radium = try XCTUnwrap(RadiationInference.infer(head: RadiationInference.head(of: "Rn-222")))
        XCTAssertEqual(radium.head.id, "Ra-226")
        // Ra-226, Rn-222, Po-218, Po-214 at once; Po-210 once lead 210 (22 years) has grown in.
        XCTAssertEqual(radium.count(.alpha, aged: false), 4, accuracy: 0.01)
        XCTAssertEqual(radium.count(.betaMinus, aged: false), 2, accuracy: 0.01)
        XCTAssertEqual(radium.count(.alpha, aged: true), 5, accuracy: 0.01)
        XCTAssertEqual(radium.count(.betaMinus, aged: true), 4, accuracy: 0.01)
        XCTAssertEqual(radium.emissions.first { $0.emitter.id == "Po-210" }?.gate?.id, "Pb-210")
    }

    func testWholeSeriesAndSimpleSources() throws {
        let uranium = try XCTUnwrap(RadiationInference.infer(head: RadiationInference.head(of: "Rn-222", withUranium: true)))
        XCTAssertEqual(uranium.count(.alpha, aged: true), 8, accuracy: 0.01)
        XCTAssertEqual(uranium.count(.betaMinus, aged: true), 6, accuracy: 0.01)
        XCTAssertEqual(uranium.count(.alpha, aged: false), 1, accuracy: 0.01)
        XCTAssertEqual(uranium.count(.betaMinus, aged: false), 2, accuracy: 0.01)

        let thorium = try XCTUnwrap(RadiationInference.infer(head: "Th-232"))
        XCTAssertEqual(thorium.count(.alpha, aged: true), 6, accuracy: 0.01)
        XCTAssertEqual(thorium.count(.betaMinus, aged: true), 4, accuracy: 0.01)

        let caesium = try XCTUnwrap(RadiationInference.infer(head: "Cs-137"))
        XCTAssertEqual(caesium.count(.alpha, aged: true), 0)
        XCTAssertEqual(caesium.count(.betaMinus, aged: true), 1, accuracy: 0.01)
        XCTAssertFalse(caesium.hasAgedPart)
    }
}

final class ActivityEstimateTests: XCTestCase {
    func testGeometryFollowsTheInverseSquareFarAway() {
        XCTAssertEqual(DetectorResponse.geometricShare(distance: 20), 1 / (4 * Double.pi * 400), accuracy: 2e-6)
        XCTAssertLessThan(DetectorResponse.geometricShare(distance: 0.1), 0.5)
        XCTAssertGreaterThan(DetectorResponse.geometricShare(distance: 0.1), 0.3)
    }

    /// 60 photons of 662 keV per second reach the crystal: at 10 cm that is a source of 60 / 0.851 decays per
    /// second towards the crystal, over the share of its photons that go there.
    func testCaesiumActivityIsFoundWithinTheEfficiencyModel() throws {
        var generator = SeededGenerator(seed: 8)
        var expected = SyntheticDetector.background(duration: 900)
        for (channel, value) in SyntheticDetector.expected(lines: [(energy: 661.66, rate: 60)], duration: 900).enumerated() { expected[channel] += value }
        let spectrum = SyntheticDetector.spectrum(expected, duration: 900, generator: &generator)
        let analysis = SpectrumAnalyzer.analyze(spectrum)
        let evidence = try XCTUnwrap(analysis.screening.sources.first { $0.id == "Cs-137" })
        let estimate = try XCTUnwrap(evidence.activity(atDistance: 10))
        let truth = 60 / 0.851 / DetectorResponse.geometricShare(distance: 10)
        XCTAssertTrue(estimate.isMeasured)
        // The synthetic crystal keeps 10 % of these photons in the peak, the model assumes 8 %.
        XCTAssertEqual(estimate.activity / truth, 1.3, accuracy: 0.15)
        XCTAssertLessThan(estimate.sigma / estimate.activity, 0.05)
    }
}
