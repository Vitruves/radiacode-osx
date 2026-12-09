@testable import Radiactive
@testable import RadiacodeKit
import XCTest

final class ReferenceInferenceTests: XCTestCase {
    // Independent SÚRO RC-101 recording 30, with its office background (training uses recording 33).
    // Jan Helebrant / SÚRO, CC BY-SA 4.0, github.com/juhele/opengeodata, amateur_spectrometry/_SURO_data.
    @MainActor
    func testSwitchReanalyzesCurrentArchiveAndPersistsAcrossLaunches() throws {
        let defaults = UserDefaults.standard
        let key = "referenceInferenceEnabled"
        let initial = defaults.object(forKey: key)
        defer { defaults.set(initial, forKey: key) }

        func spectrum(_ seconds: Double, _ counts: [Int]) -> Spectrum {
            Spectrum(duration: seconds, a0: 1.9060767, a1: 9.45942, a2: 0.00813342, counts: counts)
        }
        let ambient = spectrum(4333, [
            0, 0, 162, 410, 611, 959, 1359, 1653, 1954, 2035, 2031, 1795, 1614, 1380, 1247, 1020,
            956, 851, 734, 635, 537, 478, 447, 384, 318, 280, 294, 213, 212, 159, 144, 150,
            114, 126, 91, 113, 91, 80, 67, 60, 63, 43, 54, 56, 41, 47, 38, 45,
            37, 46, 33, 38, 24, 23, 42, 27, 27, 21, 36, 33, 31, 21, 22, 12,
            22, 17, 18, 18, 21, 19, 17, 15, 12, 15, 15, 13, 9, 17, 6, 11,
            17, 10, 12, 16, 11, 14, 9, 11, 12, 13, 8, 10, 8, 15, 11, 15,
            12, 8, 11, 8, 12, 11, 7, 9, 8, 7, 7, 7, 9, 7, 12, 4,
            13, 9, 12, 9, 7, 3, 9, 5, 9, 4, 3, 3, 8, 4, 3, 4,
            5, 3, 5, 5, 4, 4, 7, 3, 7, 3, 4, 3, 3, 5, 5, 2,
            6, 4, 2, 0, 4, 1, 1, 2, 1, 1, 7, 3, 2, 2, 2, 0,
            2, 2, 2, 0, 2, 1, 2, 1, 1, 2, 1, 1, 2, 0, 0, 1,
            1, 2, 1, 3, 0, 0, 2, 0, 1, 2, 1, 2, 0, 0, 0, 0,
            0, 0, 3, 1, 1, 2, 1, 0, 2, 0, 2, 0, 1, 0, 0, 1,
            2, 1, 0, 0, 1, 1, 0, 1, 1, 2, 0, 1, 1, 2, 0, 2,
            1, 1, 0, 2, 0, 2, 0, 0, 2, 0, 0, 1, 1, 1, 0, 0,
            3, 0, 1, 0, 1, 1, 2, 1, 3, 0, 1, 1, 1, 0, 1, 103,
        ])
        let sample = spectrum(626, [
            0, 0, 287, 707, 865, 923, 1068, 1098, 1145, 1088, 1123, 1091, 1124, 1166, 1091, 1089,
            1183, 1038, 1035, 985, 1063, 1141, 1320, 1343, 1483, 1399, 1299, 1193, 1084, 924, 883, 837,
            803, 642, 658, 619, 603, 551, 535, 555, 543, 493, 528, 468, 504, 493, 533, 513,
            459, 466, 459, 479, 482, 455, 461, 471, 461, 424, 448, 446, 477, 447, 474, 418,
            505, 515, 463, 433, 466, 455, 492, 484, 473, 464, 498, 454, 441, 496, 527, 520,
            508, 544, 553, 539, 557, 582, 625, 584, 544, 530, 488, 483, 443, 407, 430, 380,
            400, 342, 371, 343, 293, 323, 319, 335, 312, 351, 348, 349, 357, 356, 337, 347,
            297, 294, 245, 234, 185, 178, 169, 176, 171, 210, 200, 219, 228, 194, 167, 181,
            149, 107, 110, 63, 51, 44, 26, 26, 13, 23, 11, 7, 10, 13, 6, 6,
            5, 7, 2, 3, 3, 2, 4, 3, 1, 3, 1, 2, 3, 0, 5, 4,
            3, 0, 0, 2, 0, 0, 0, 0, 2, 1, 0, 0, 0, 0, 0, 2,
            0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
            0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 0, 0, 0,
            0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0,
            0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0,
            0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 13,
        ])
        let model = AppModel(background: BackgroundRecord(spectrum: ambient, recordedAt: .now))
        model.referenceInferenceEnabled = false
        model.show(SampleFile(savedAt: .now, serialNumber: "RC-101-test", spectrum: sample), named: "Co-60")
        model.subtractBackground = true
        let baseline = model.analysis.isotopes.map(\.confidence)
        XCTAssertNil(model.referenceCandidate)
        XCTAssertFalse(baseline.contains(.present))

        model.referenceInferenceEnabled = true
        XCTAssertEqual(model.referenceCandidate?.isotopeID, "Co-60")
        XCTAssertEqual(model.analysis.isotopes.first { $0.id == "Co-60" }?.confidence, .present)
        XCTAssertTrue(AppModel(background: nil).referenceInferenceEnabled)
        model.referenceInferenceEnabled = false
        XCTAssertNil(model.referenceCandidate)
        XCTAssertEqual(model.analysis.isotopes.map(\.confidence), baseline)
        XCTAssertFalse(AppModel(background: nil).referenceInferenceEnabled)
    }
}
