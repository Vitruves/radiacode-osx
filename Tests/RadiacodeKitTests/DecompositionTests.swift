@testable import RadiacodeKit
import XCTest

final class DecompositionTests: XCTestCase {
    func testCharacteristicLimitsStayAboveZero() throws {
        let strong = try XCTUnwrap(CharacteristicLimits(value: 100, sigma: 10))
        XCTAssertEqual(strong.bestEstimate, 100, accuracy: 0.01)
        XCTAssertEqual(strong.lower, 100 - 19.6, accuracy: 0.05)
        XCTAssertEqual(strong.upper, 100 + 19.6, accuracy: 0.05)
        XCTAssertEqual(strong.upperLimit, 100 + 16.45, accuracy: 0.05)

        // Nothing measured: the one-sided limit is that of a half-normal law, 1.96 σ.
        let none = try XCTUnwrap(CharacteristicLimits(value: 0, sigma: 10))
        XCTAssertEqual(none.upperLimit, 19.6, accuracy: 0.05)
        XCTAssertEqual(none.lower, 0.31, accuracy: 0.05)
        XCTAssertEqual(none.bestEstimate, 7.98, accuracy: 0.05)
        let negative = try XCTUnwrap(CharacteristicLimits(value: -15, sigma: 10))
        XCTAssertGreaterThan(negative.bestEstimate, 0)
        XCTAssertGreaterThan(negative.upperLimit, 0)
        XCTAssertEqual(CharacteristicLimits.normalQuantile(0.975), 1.959964, accuracy: 1e-5)
    }

    func testNNLSKeepsAmountsPositive() throws {
        let columns: [[Double]] = [[1, 0, 1, 2], [0, 1, 1, 1], [1, 1, 0, 3]]
        let target = zip(columns[0], columns[1]).map { 2 * $0 + 0.5 * $1 }
        let exact = try XCTUnwrap(NNLS.solve(columns: columns, target: target))
        XCTAssertEqual(exact.amounts[0], 2, accuracy: 1e-9)
        XCTAssertEqual(exact.amounts[1], 0.5, accuracy: 1e-9)
        XCTAssertEqual(exact.amounts[2], 0, accuracy: 1e-9)
        // The unconstrained answer would need a negative amount of the second column.
        let pulled = try XCTUnwrap(NNLS.solve(columns: columns, target: zip(columns[0], columns[1]).map { $0 - $1 }))
        XCTAssertTrue(pulled.amounts.allSatisfy { $0 >= 0 })
        XCTAssertEqual(pulled.amounts[1], 0)
    }

    func testAMixtureIsSplitIntoItsReferences() throws {
        var generator = SeededGenerator(seed: 21)
        func shape(_ lines: [(Double, Double)]) -> [Double] {
            SyntheticDetector.expected(lines: lines.map { (energy: $0.0, rate: $0.1) }, duration: 1)
        }
        let caesium = shape([(661.66, 20)]), cobalt = shape([(1173.2, 10), (1332.5, 10)]), potassium = shape([(1460.8, 15)])
        let background = SyntheticDetector.background(duration: 1)
        let duration = 900.0
        let expected = (0..<SyntheticDetector.channels).map { duration * (background[$0] + 0.5 * caesium[$0] + 2 * potassium[$0]) }
        let spectrum = SyntheticDetector.spectrum(expected, duration: duration, generator: &generator)
        let references = [("Cs", caesium), ("Co", cobalt), ("K", potassium), ("fond", background)].map { ReferenceShape(id: $0.0, rates: $0.1) }

        let result = try XCTUnwrap(SpectrumDecomposition.fit(spectrum, references: references))
        func part(_ id: String) -> Decomposition.Part { result.parts.first { $0.id == id }! }
        XCTAssertEqual(part("Cs").amount, 0.5, accuracy: 4 * part("Cs").sigma + 0.01)
        XCTAssertEqual(part("K").amount, 2, accuracy: 4 * part("K").sigma + 0.02)
        XCTAssertEqual(part("fond").amount, 1, accuracy: 4 * part("fond").sigma + 0.02)
        XCTAssertLessThan(part("Co").amount, 0.02)
        XCTAssertLessThan(result.chiSquarePerDegree, 1.6)
        XCTAssertEqual(result.unexplained, 0, accuracy: 0.02)
        XCTAssertEqual(result.parts.reduce(0) { $0 + $1.share }, 1, accuracy: 0.02)
    }
}
