@testable import RadiacodeKit
import XCTest

final class SpectralFingerprintTests: XCTestCase {
    func testOpenGammaPackIncludesAllExportsAndSkipsTheSubthresholdIronSpectrum() {
        let exports = SpectralFingerprint.exports
        XCTAssertEqual(Set(exports.map(\.id)).count, 36)
        XCTAssertTrue(exports.contains { $0.id == "Fe-55" })
        XCTAssertEqual(SpectralFingerprint.openGamma.count, exports.count - 1)
        let measured = Set(exports.map(\.id)).union(["Rn-222", "Th-232"])
        XCTAssertEqual(SpectralFingerprint.calculated.count, GammaLibrary.sources.filter { !measured.contains($0.id) }.count)
    }

    private func spectrum(seconds: Double, width: Double = 3, line: Double? = nil) -> Spectrum {
        let counts = (0..<Int(3000 / width)).map { channel -> Int in
            let energy = Double(channel) * width
            var density = 0.02
            if let line { density += 2 * exp(-0.5 * pow((energy - line) / 22, 2)) }
            return Int((seconds * density * width).rounded())
        }
        return Spectrum(duration: seconds, a0: 0, a1: width, a2: 0, counts: counts)
    }

    func testMatchAcrossCalibratedGridsLeavesAmbiguousAndUnknownShapesUndecided() throws {
        let training = spectrum(seconds: 600, width: 9, line: 662)
        let off = spectrum(seconds: 600, width: 9)
        let ref = try XCTUnwrap(SpectralFingerprint(name: "check source", spectrum: training, background: off))
        let duplicate = try XCTUnwrap(SpectralFingerprint(name: "different label", spectrum: training, background: off))
        let sample = spectrum(seconds: 8, line: 662)
        let background = spectrum(seconds: 900)
        func candidate(_ s: Spectrum, _ refs: [SpectralFingerprint]) -> String? {
            SpectralFingerprint.candidate(for: s, background: background, personal: refs, includePublished: false)
        }
        XCTAssertEqual(candidate(sample, [ref]), "check source")
        XCTAssertNil(candidate(sample, [ref, duplicate]))
        XCTAssertNil(candidate(spectrum(seconds: 8, line: 1200), [ref]))
        XCTAssertNil(candidate(spectrum(seconds: 10), [ref]))
        XCTAssertNil(SpectralFingerprint(name: "background", spectrum: off, background: off))
        XCTAssertNil(SpectralFingerprint.candidate(for: sample, background: off, personal: [ref]))
    }

    func testAnUnchangedShapeAtAHigherRateDoesNotNameASource() {
        let background = spectrum(seconds: 100)
        var sample = background
        sample.duration = 10
        XCTAssertNil(SpectralFingerprint.candidate(for: sample, background: background))
    }
}
