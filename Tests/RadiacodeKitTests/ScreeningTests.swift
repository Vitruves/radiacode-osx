import XCTest
@testable import RadiacodeKit

final class ScreeningTests: XCTestCase {
    typealias Detector = SyntheticDetector

    /// About 110 counts per second from a thorium source (8.5 times the background), with the device's
    /// high-energy drift and the chain's X-rays.
    private func thorium(_ duration: TimeInterval, generator: inout SeededGenerator) -> Spectrum {
        let lines = Detector.lines(of: "Th-232", decays: 75, extra: Detector.thoriumXRays)
        return Detector.spectrum(Detector.add(Detector.expected(lines: lines, duration: duration, drift: Detector.drift),
                                              Detector.background(duration: duration)), duration: duration, generator: &generator)
    }

    private func background(_ duration: TimeInterval, generator: inout SeededGenerator) -> Spectrum {
        Detector.spectrum(Detector.background(duration: duration), duration: duration, generator: &generator)
    }

    func testStrongThoriumIsRecognisedInSeconds() {
        // On such spectra the screening names thorium in about 60 % of 10 s windows, 90 % at 15 s and all
        // at 30 s; the peaks alone make it probable in none at 10 s and 70 % at 30 s.
        var generator = SeededGenerator(seed: 1)
        let reference = background(1427, generator: &generator)
        for duration in [20.0, 30] {
            let sample = thorium(duration, generator: &generator)
            for subtracted in [nil, reference] {
                let screening = SourceScreener.screen(sample, background: subtracted)
                XCTAssertEqual(screening.detected.map(\.id), ["Th-232"], "\(duration) s, background: \(subtracted != nil)")
                XCTAssertGreaterThanOrEqual(screening.detected.first?.significance ?? 0, 5)
            }
            // The total rate alone already says "a source", at many σ.
            let rate = try? XCTUnwrap(SourceScreener.screen(sample, background: reference).rateExcess)
            XCTAssertGreaterThan(rate?.ratio ?? 0, 5)
            XCTAssertGreaterThan(rate?.significance ?? 0, 20)
        }
        // Where the peaks alone are not enough yet, the screening brings the thorium into the identification.
        var promoted = 0
        for _ in 0..<10 {
            let sample = thorium(20, generator: &generator)
            let analysis = SpectrumAnalyzer.analyze(sample)
            let fromPeaks = IsotopeIdentifier.identify(peaks: analysis.peaks, energyRange: sample.energyRange)
            XCTAssertTrue(analysis.isotopes.filter(\.isProbable).allSatisfy { $0.id == "Th-232" })
            if analysis.isotopes.contains(where: { $0.id == "Th-232" && $0.isProbable }), !fromPeaks.contains(where: { $0.id == "Th-232" && $0.isProbable }) {
                promoted += 1
            }
        }
        XCTAssertGreaterThan(promoted, 3)
    }

    func testPureBackgroundStaysQuiet() {
        var generator = SeededGenerator(seed: 7)
        var rates: [Double] = []
        for (duration, withReference) in [(60.0, false), (60, true), (600, true)] {
            for _ in 0..<40 {
                let sample = background(duration, generator: &generator)
                let reference = withReference ? background(1427, generator: &generator) : nil
                let analysis = SpectrumAnalyzer.analyze(sample, background: reference)
                XCTAssertTrue(analysis.screening.detected.isEmpty, analysis.screening.detected.map(\.id).joined())
                XCTAssertLessThan(analysis.screening.sources.first?.significance ?? 0, 5)
                XCTAssertTrue(analysis.isotopes.allSatisfy { !$0.isProbable }, analysis.isotopes.map(\.id).joined())
                if let rate = analysis.screening.rateExcess { rates.append(rate.significance) }
            }
        }
        // Li & Ma's significance of the total rate behaves as a standard normal variable without a source.
        let mean = rates.reduce(0, +) / Double(rates.count)
        let deviation = (rates.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(rates.count)).squareRoot()
        XCTAssertEqual(mean, 0, accuracy: 0.3)
        XCTAssertEqual(deviation, 1, accuracy: 0.3)
        XCTAssertLessThan(rates.map(abs).max() ?? 0, 4)
    }

    func testSignificanceIsCloseToStandardNormalWithoutSignal() {
        // The weights come from local means, not from each channel's own count, so the significance of a
        // source that is absent stays centred, with a spread close to one, down to a few counts per channel.
        var generator = SeededGenerator(seed: 11)
        var values: [String: [Double]] = [:]
        for _ in 0..<120 {
            let sample = background(300, generator: &generator), reference = background(900, generator: &generator)
            for evidence in SourceScreener.screen(sample, background: reference).sources where ["Cs-137", "Th-232", "K-40"].contains(evidence.id) {
                values[evidence.id, default: []].append(evidence.significance)
            }
        }
        for (id, z) in values {
            let mean = z.reduce(0, +) / Double(z.count)
            let deviation = (z.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(z.count)).squareRoot()
            XCTAssertEqual(mean, 0, accuracy: 0.25, id)
            XCTAssertEqual(deviation, 0.95, accuracy: 0.3, id)
        }
    }

    func testComptonEdgeAndBackscatterOfCaesiumNameNoOtherSource() {
        // Be-7 (477.6 keV) sits on caesium's Compton edge and U-235 (185.7 keV) on its backscatter peak.
        var generator = SeededGenerator(seed: 3)
        for duration in [60.0, 3600] {
            let lines = Detector.lines(of: "Cs-137", decays: 150, extra: [(32.0, 0.07)])
            let sample = Detector.spectrum(Detector.add(Detector.expected(lines: lines, duration: duration, drift: Detector.drift),
                                                        Detector.background(duration: duration)), duration: duration, generator: &generator)
            let analysis = SpectrumAnalyzer.analyze(sample)
            XCTAssertEqual(analysis.screening.detected.map(\.id), ["Cs-137"], "\(duration) s")
            XCTAssertEqual(analysis.isotopes.filter(\.isProbable).map(\.id), ["Cs-137"], "\(duration) s")
        }
    }

    func testMixtureIsUntangled() {
        // Thorium and radium daughters share several lines (238/242, 583/609, 911/934 keV): each must be
        // found through the lines it does not share, and nothing else named.
        var generator = SeededGenerator(seed: 5)
        let lines = Detector.lines(of: "Th-232", decays: 50) + Detector.lines(of: "Rn-222", decays: 50) + Detector.lines(of: "K-40", decays: 100)
        let sample = Detector.spectrum(Detector.add(Detector.expected(lines: lines, duration: 3600, drift: Detector.drift),
                                                    Detector.background(duration: 3600)), duration: 3600, generator: &generator)
        let analysis = SpectrumAnalyzer.analyze(sample)
        XCTAssertEqual(Set(analysis.screening.detected.map(\.id)), ["Th-232", "Rn-222", "K-40"])
        XCTAssertEqual(Set(analysis.isotopes.filter(\.isProbable).map(\.id)), ["Th-232", "Rn-222", "K-40"])
    }

    func testLongThoriumSpectrumNamesOnlyThorium() {
        // With a million counts, Compton edges, escape peaks and the calibration drift make peaks that the
        // peak-by-peak identification reads as other sources; the screening explains them away.
        var generator = SeededGenerator(seed: 5)
        let analysis = SpectrumAnalyzer.analyze(thorium(3600, generator: &generator))
        XCTAssertEqual(analysis.screening.detected.map(\.id), ["Th-232"])
        XCTAssertEqual(analysis.isotopes.filter(\.isProbable).map(\.id), ["Th-232"])
        XCTAssertEqual(analysis.isotopes.first?.confidence, .highlyProbable)
    }

    func testHysteresisHoldsASourceBelowTheThreshold() throws {
        // A weak caesium source, drawn until its significance falls between the two thresholds.
        var generator = SeededGenerator(seed: 21)
        let lines = Detector.lines(of: "Cs-137", decays: 1)
        var sample: Spectrum?
        for _ in 0..<50 {
            let draw = Detector.spectrum(Detector.add(Detector.expected(lines: lines, duration: 600), Detector.background(duration: 600)),
                                         duration: 600, generator: &generator)
            let z = SourceScreener.screen(draw).sources.first { $0.id == "Cs-137" }?.significance ?? 0
            if (SourceScreener.holdThreshold + 0.2..<SourceScreener.defaultThreshold - 0.2).contains(z) { sample = draw; break }
        }
        let held = try XCTUnwrap(sample)
        XCTAssertFalse(SourceScreener.screen(held).detected.contains { $0.id == "Cs-137" })
        XCTAssertTrue(SourceScreener.screen(held, holding: ["Cs-137"]).detected.contains { $0.id == "Cs-137" })
    }

    func testCloseLinesFormOneGroup() throws {
        let thorium = try XCTUnwrap(GammaLibrary.source(id: "Th-232"))
        let groups = LineGroup.groups(of: thorium, in: 25...2800)
        let actinium = try XCTUnwrap(groups.first { $0.energy == 911.20 })
        XCTAssertTrue(actinium.lines.contains { $0.energy == 968.97 }, "911 and 969 keV are one peak for the RC-103")
        XCTAssertTrue(groups.contains { $0.energy == 2614.51 })
        // Groups are at least one peak width apart.
        for a in groups { for b in groups where a.energy < b.energy { XCTAssertGreaterThan(b.energy - a.energy, GammaLibrary.fwhm(at: a.energy) * 0.99) } }
    }

    func testLiMaSignificance() {
        // Equal rates give zero; the formula's known value for N_on = 130, N_off = 100, α = 1 is ≈ 1.98 σ.
        let usable = 0...1
        func spectrum(_ total: Int, _ duration: TimeInterval) -> Spectrum {
            Spectrum(duration: duration, a0: 0, a1: 1, a2: 0, counts: [total, 0, 0])
        }
        XCTAssertEqual(SourceScreener.rateExcess(spectrum(100, 10), background: spectrum(1000, 100), usable: usable).significance, 0, accuracy: 1e-9)
        let excess = SourceScreener.rateExcess(spectrum(130, 10), background: spectrum(100, 10), usable: usable)
        let on = 130.0, off = 100.0
        let expected = (2 * (on * log(2 * on / (on + off)) + off * log(2 * off / (on + off)))).squareRoot()
        XCTAssertEqual(excess.significance, expected, accuracy: 1e-9)
        XCTAssertEqual(excess.significance, 1.98, accuracy: 0.01)
        XCTAssertLessThan(SourceScreener.rateExcess(spectrum(70, 10), background: spectrum(100, 10), usable: usable).significance, 0)
    }
}
