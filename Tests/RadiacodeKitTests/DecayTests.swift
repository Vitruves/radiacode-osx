import XCTest
@testable import RadiacodeKit

final class DecayTests: XCTestCase {
    private let year = 365.25 * 86400.0

    func testEveryDaughterExistsAndBranchingsSumToOne() {
        for nuclide in DecayLibrary.nuclides where !nuclide.decays.isEmpty {
            XCTAssertEqual(nuclide.decays.reduce(0) { $0 + $1.branching }, 1, accuracy: 1e-3, nuclide.id)
            for decay in nuclide.decays {
                let daughter = DecayLibrary.nuclide(decay.daughter)
                XCTAssertNotNil(daughter, "\(nuclide.id) → \(decay.daughter)")
                // Mass and charge bookkeeping of each decay mode.
                let (dA, dZ): (Int, Int) = switch decay.mode {
                case .alpha: (-4, -2)
                case .betaMinus: (0, 1)
                case .betaPlus, .electronCapture: (0, -1)
                case .isomeric: (0, 0)
                }
                XCTAssertEqual(daughter?.massNumber, nuclide.massNumber + dA, "\(nuclide.id) → \(decay.daughter)")
                XCTAssertEqual(daughter?.atomicNumber, nuclide.atomicNumber + dZ, "\(nuclide.id) → \(decay.daughter)")
            }
        }
    }

    func testThoriumChainReachesSecularEquilibrium() {
        let activities = DecayLibrary.activities(from: "Th-232", after: 200 * year)
        XCTAssertEqual(activities["Th-232"]!, 1, accuracy: 1e-6)
        XCTAssertEqual(activities["Ac-228"]!, 1, accuracy: 1e-3)
        XCTAssertEqual(activities["Pb-212"]!, 1, accuracy: 1e-3)
        XCTAssertEqual(activities["Tl-208"]!, 0.3594, accuracy: 1e-3)
        XCTAssertEqual(activities["Po-212"]!, 0.6406, accuracy: 1e-3)
    }

    func testFreshParentHasNoDaughters() {
        let activities = DecayLibrary.activities(from: "Th-232", after: 0)
        XCTAssertEqual(activities["Th-232"]!, 1, accuracy: 1e-12)
        XCTAssertEqual(activities["Tl-208"]!, 0, accuracy: 1e-9)
    }

    func testParentDaughterMatchesClosedForm() throws {
        // Sr-90 → Y-90: A₂/A₁(0) = λ₂/(λ₂−λ₁)·(e^(−λ₁t) − e^(−λ₂t)).
        let l1 = try XCTUnwrap(DecayLibrary.nuclide("Sr-90")).decayConstant
        let l2 = try XCTUnwrap(DecayLibrary.nuclide("Y-90")).decayConstant
        let t = 3 * 86400.0
        let expected = l2 / (l2 - l1) * (exp(-l1 * t) - exp(-l2 * t))
        XCTAssertEqual(DecayLibrary.activities(from: "Sr-90", after: t)["Y-90"]!, expected, accuracy: 1e-9)
    }

    func testCaesiumFeedsBariumThroughItsBranch() {
        let activities = DecayLibrary.activities(from: "Cs-137", after: 3600)
        XCTAssertEqual(activities["Ba-137m"]!, 0.947, accuracy: 1e-3)
    }

    func testChainListsParentFirstAndEndsStable() {
        let chain = DecayLibrary.chain(from: "Th-232")
        XCTAssertEqual(chain.first?.id, "Th-232")
        XCTAssertEqual(chain.count, 12)
        XCTAssertTrue(chain.contains { $0.id == "Pb-208" && $0.isStable })
    }
}
