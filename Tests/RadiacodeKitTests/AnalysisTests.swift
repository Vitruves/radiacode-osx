@testable import RadiacodeKit
import XCTest

final class AnalysisTests: XCTestCase {
    /// A noiseless synthetic spectrum: falling continuum plus Gaussian peaks of the given areas,
    /// with the RC-103's resolution and 3 keV per channel.
    private func spectrum(peaks: [(energy: Double, area: Double)], duration: TimeInterval = 3600) -> Spectrum {
        let counts = (0..<1024).map { channel -> Int in
            let energy = 3.0 * Double(channel)
            var value = 400 * exp(-energy / 300) + 30
            for peak in peaks {
                let sigma = GammaLibrary.fwhm(at: peak.energy) / 2.355
                value += peak.area * 3 / (sigma * (2 * .pi).squareRoot()) * exp(-pow(energy - peak.energy, 2) / (2 * sigma * sigma))
            }
            return Int(value.rounded())
        }
        return Spectrum(duration: duration, a0: 0, a1: 3, a2: 0, counts: counts)
    }

    func testFindsCaesiumPeakAndIdentifiesIt() throws {
        let analysis = SpectrumAnalyzer.analyze(spectrum(peaks: [(661.66, 4000)]))
        let peak = try XCTUnwrap(analysis.peaks.first { abs($0.energy - 661.66) < 6 })
        XCTAssertEqual(peak.assignment?.emitter, "Cs-137")
        XCTAssertTrue(peak.isConfirmed)
        XCTAssertEqual(analysis.isotopes.first?.id, "Cs-137")
    }

    func testIdentifiesThoriumChainFromSeveralPeaks() {
        let analysis = SpectrumAnalyzer.analyze(spectrum(peaks: [(238.63, 6000), (338.32, 1500), (583.19, 2500), (911.20, 1800), (968.97, 1000), (2614.51, 600)]))
        let thorium = analysis.isotopes.first { $0.id == "Th-232" }
        XCTAssertNotNil(thorium)
        XCTAssertGreaterThanOrEqual(thorium?.matchedLines.count ?? 0, 4)
        let leadPeak = analysis.peaks.first { abs($0.energy - 238.63) < 6 }
        XCTAssertEqual(leadPeak?.assignment?.emitter, "Pb-212")
    }

    func testSingleUnexplainedPeakOfMultiLineSourceIsNotIdentified() {
        // 1001 keV alone is Pa-234m's strongest line in range only together with other U-238 lines.
        let analysis = SpectrumAnalyzer.analyze(spectrum(peaks: [(1332.49, 3000)]))
        XCTAssertNil(analysis.isotopes.first { $0.id == "Co-60" }, "Co-60 needs both of its lines")
    }

    func testSubtractingMatchingBackgroundLeavesNoPeaks() {
        let background = spectrum(peaks: [(609.31, 3000)], duration: 3600)
        let measurement = spectrum(peaks: [(609.31, 3000)], duration: 3600)
        XCTAssertTrue(SpectrumAnalyzer.analyze(measurement, background: background).peaks.isEmpty)
    }

    func testFlatSpectrumHasNoPeaks() {
        XCTAssertTrue(SpectrumAnalyzer.analyze(spectrum(peaks: [])).peaks.isEmpty)
    }

    func testEmptyAndBelowThresholdSpectraHaveNoIdentificationsOrFits() throws {
        let source = try XCTUnwrap(GammaLibrary.source(id: "Cs-137"))
        for counts in [[], [3, 5, 2]] as [[Int]] {
            let spectrum = Spectrum(duration: 1, a0: 0, a1: 3, a2: 0, counts: counts)
            let analysis = SpectrumAnalyzer.analyze(spectrum)
            XCTAssertTrue(analysis.isotopes.isEmpty)
            XCTAssertTrue(analysis.peaks.isEmpty)
            XCTAssertTrue(Detection.search(spectrum, source: source).fits.isEmpty)
        }
    }
}
