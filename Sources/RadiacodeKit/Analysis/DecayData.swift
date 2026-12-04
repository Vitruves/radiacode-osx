import Foundation

public enum DecayMode: String, Sendable {
    case alpha = "α", betaMinus = "β⁻", betaPlus = "β⁺", electronCapture = "CE", isomeric = "TI"

    public var name: String {
        switch self {
        case .alpha: String(localized: "alpha")
        case .betaMinus: String(localized: "bêta moins")
        case .betaPlus: String(localized: "bêta plus")
        case .electronCapture: String(localized: "capture électronique")
        case .isomeric: String(localized: "transition isomérique")
        }
    }
}

public struct Decay: Sendable, Equatable {
    public let mode: DecayMode
    public let daughter: String
    public let branching: Double // 0…1
}

public struct Nuclide: Identifiable, Sendable, Equatable {
    public let id: String // "Th-232", "Ba-137m"
    public let symbol: String
    public let atomicNumber: Int
    public let massNumber: Int
    /// Seconds; nil for a stable nuclide.
    public let halfLife: TimeInterval?
    /// Empty for a stable nuclide, and for a long-lived one where the listed chain stops.
    public let decays: [Decay]

    public var isStable: Bool { halfLife == nil }
    public var decayConstant: Double { halfLife.map { log(2) / $0 } ?? 0 }
}

/// Decay chains of the nuclides a gamma spectrometer meets: the three natural series and common
/// artificial sources. Half-lives and branching ratios from the evaluated data (ENSDF / DDEP), rounded;
/// branches below 0.1 % are left out.
public enum DecayLibrary {
    public static let nuclides: [Nuclide] = [
        // Thorium series (4n)
        n("Th-232", 90, y(1.405e10), [(.alpha, "Ra-228", 1)]),
        n("Ra-228", 88, y(5.75), [(.betaMinus, "Ac-228", 1)]),
        n("Ac-228", 89, h(6.15), [(.betaMinus, "Th-228", 1)]),
        n("Th-228", 90, y(1.9116), [(.alpha, "Ra-224", 1)]),
        n("Ra-224", 88, d(3.6319), [(.alpha, "Rn-220", 1)]),
        n("Rn-220", 86, 55.6, [(.alpha, "Po-216", 1)]),
        n("Po-216", 84, 0.145, [(.alpha, "Pb-212", 1)]),
        n("Pb-212", 82, h(10.64), [(.betaMinus, "Bi-212", 1)]),
        n("Bi-212", 83, m(60.55), [(.betaMinus, "Po-212", 0.6406), (.alpha, "Tl-208", 0.3594)]),
        n("Po-212", 84, 0.299e-6, [(.alpha, "Pb-208", 1)]),
        n("Tl-208", 81, m(3.053), [(.betaMinus, "Pb-208", 1)]),
        n("Pb-208", 82, nil, []),
        // Uranium series (4n+2)
        n("U-238", 92, y(4.468e9), [(.alpha, "Th-234", 1)]),
        n("Th-234", 90, d(24.10), [(.betaMinus, "Pa-234m", 1)]),
        n("Pa-234m", 91, m(1.159), [(.betaMinus, "U-234", 1)]),
        n("U-234", 92, y(2.455e5), [(.alpha, "Th-230", 1)]),
        n("Th-230", 90, y(7.538e4), [(.alpha, "Ra-226", 1)]),
        n("Ra-226", 88, y(1600), [(.alpha, "Rn-222", 1)]),
        n("Rn-222", 86, d(3.8235), [(.alpha, "Po-218", 1)]),
        n("Po-218", 84, m(3.098), [(.alpha, "Pb-214", 1)]),
        n("Pb-214", 82, m(27.06), [(.betaMinus, "Bi-214", 1)]),
        n("Bi-214", 83, m(19.9), [(.betaMinus, "Po-214", 1)]),
        n("Po-214", 84, 164.3e-6, [(.alpha, "Pb-210", 1)]),
        n("Pb-210", 82, y(22.20), [(.betaMinus, "Bi-210", 1)]),
        n("Bi-210", 83, d(5.012), [(.betaMinus, "Po-210", 1)]),
        n("Po-210", 84, d(138.376), [(.alpha, "Pb-206", 1)]),
        n("Pb-206", 82, nil, []),
        // Actinium series (4n+3)
        n("U-235", 92, y(7.04e8), [(.alpha, "Th-231", 1)]),
        n("Th-231", 90, h(25.52), [(.betaMinus, "Pa-231", 1)]),
        n("Pa-231", 91, y(3.276e4), [(.alpha, "Ac-227", 1)]),
        n("Ac-227", 89, y(21.772), [(.betaMinus, "Th-227", 0.9862), (.alpha, "Fr-223", 0.0138)]),
        n("Th-227", 90, d(18.68), [(.alpha, "Ra-223", 1)]),
        n("Fr-223", 87, m(22.00), [(.betaMinus, "Ra-223", 1)]),
        n("Ra-223", 88, d(11.43), [(.alpha, "Rn-219", 1)]),
        n("Rn-219", 86, 3.96, [(.alpha, "Po-215", 1)]),
        n("Po-215", 84, 1.781e-3, [(.alpha, "Pb-211", 1)]),
        n("Pb-211", 82, m(36.1), [(.betaMinus, "Bi-211", 1)]),
        n("Bi-211", 83, m(2.14), [(.alpha, "Tl-207", 0.99724), (.betaMinus, "Po-211", 0.00276)]),
        n("Tl-207", 81, m(4.77), [(.betaMinus, "Pb-207", 1)]),
        n("Po-211", 84, 0.516, [(.alpha, "Pb-207", 1)]),
        n("Pb-207", 82, nil, []),
        // Fission and activation products, calibration and medical sources
        n("Cs-137", 55, y(30.08), [(.betaMinus, "Ba-137m", 0.947), (.betaMinus, "Ba-137", 0.053)]),
        n("Ba-137m", 56, m(2.552), [(.isomeric, "Ba-137", 1)]),
        n("Ba-137", 56, nil, []),
        n("Cs-134", 55, y(2.0652), [(.betaMinus, "Ba-134", 1)]),
        n("Ba-134", 56, nil, []),
        n("Sr-90", 38, y(28.79), [(.betaMinus, "Y-90", 1)]),
        n("Y-90", 39, h(64.0), [(.betaMinus, "Zr-90", 1)]),
        n("Zr-90", 40, nil, []),
        n("I-131", 53, d(8.0252), [(.betaMinus, "Xe-131", 1)]),
        n("Xe-131", 54, nil, []),
        n("Mo-99", 42, h(65.976), [(.betaMinus, "Tc-99m", 0.876), (.betaMinus, "Tc-99", 0.124)]),
        n("Tc-99m", 43, h(6.0067), [(.isomeric, "Tc-99", 1)]),
        n("Tc-99", 43, y(2.111e5), [(.betaMinus, "Ru-99", 1)]),
        n("Ru-99", 44, nil, []),
        n("Co-60", 27, y(5.2714), [(.betaMinus, "Ni-60", 1)]),
        n("Ni-60", 28, nil, []),
        n("Co-57", 27, d(271.74), [(.electronCapture, "Fe-57", 1)]),
        n("Fe-57", 26, nil, []),
        n("K-40", 19, y(1.248e9), [(.betaMinus, "Ca-40", 0.8928), (.electronCapture, "Ar-40", 0.1072)]),
        n("Ca-40", 20, nil, []),
        n("Ar-40", 18, nil, []),
        n("Na-22", 11, y(2.6018), [(.betaPlus, "Ne-22", 1)]),
        n("Ne-22", 10, nil, []),
        n("Mn-54", 25, d(312.2), [(.electronCapture, "Cr-54", 1)]),
        n("Cr-54", 24, nil, []),
        n("Zn-65", 30, d(243.9), [(.electronCapture, "Cu-65", 1)]),
        n("Cu-65", 29, nil, []),
        n("Ba-133", 56, y(10.551), [(.electronCapture, "Cs-133", 1)]),
        n("Cs-133", 55, nil, []),
        n("Eu-152", 63, y(13.517), [(.electronCapture, "Sm-152", 0.721), (.betaMinus, "Gd-152", 0.279)]),
        n("Sm-152", 62, nil, []),
        n("Gd-152", 64, nil, []), // 1.08e14 years: stable here
        n("Lu-176", 71, y(3.76e10), [(.betaMinus, "Hf-176", 1)]),
        n("Hf-176", 72, nil, []),
        n("Am-241", 95, y(432.6), [(.alpha, "Np-237", 1)]),
        n("Np-237", 93, y(2.144e6), [(.alpha, "Pa-233", 1)]),
        n("Pa-233", 91, d(26.975), [(.betaMinus, "U-233", 1)]),
        n("U-233", 92, y(1.592e5), []), // the chain is not followed further
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: nuclides.map { ($0.id, $0) })

    public static func nuclide(_ id: String) -> Nuclide? { byID[id] }

    /// Radioactive nuclides, heaviest first: what a chain can start from.
    public static let parents: [Nuclide] = nuclides
        .filter { !$0.isStable }
        .sorted { ($0.massNumber, $0.atomicNumber, $0.id) > ($1.massNumber, $1.atomicNumber, $1.id) }

    /// `parent` and everything it decays to, in order of first appearance down the chain.
    public static func chain(from parent: String) -> [Nuclide] {
        var order: [Nuclide] = [], queue = [parent], seen = Set<String>()
        while !queue.isEmpty {
            let id = queue.removeFirst()
            guard seen.insert(id).inserted, let nuclide = byID[id] else { continue }
            order.append(nuclide)
            queue.append(contentsOf: nuclide.decays.map(\.daughter))
        }
        return order
    }

    /// Activity of every radioactive member of the chain `time` seconds after starting from the pure
    /// parent, as a fraction of the parent's initial activity. Bateman's solution, summed over every
    /// decay path from the parent to each nuclide.
    public static func activities(from parent: String, after time: TimeInterval) -> [String: Double] {
        guard let start = byID[parent], !start.isStable else { return [:] }
        var result: [String: Double] = [:]
        func walk(_ path: [Nuclide], branching: Double) {
            let last = path[path.count - 1]
            result[last.id, default: 0] += branching * bateman(path.map(\.decayConstant), time: time)
            for decay in last.decays {
                guard let daughter = byID[decay.daughter], !daughter.isStable else { continue }
                walk(path + [daughter], branching: branching * decay.branching)
            }
        }
        walk([start], branching: 1)
        return result.mapValues { max($0, 0) }
    }

    /// λₙ·Nₙ(t) / (λ₁·N₁(0)) along one linear path with decay constants `lambdas`.
    private static func bateman(_ lambdas: [Double], time: Double) -> Double {
        // Nₙ/N₁(0) = (λ₁…λₙ₋₁) · Σᵢ e^(−λᵢt) / Πⱼ≠ᵢ (λⱼ − λᵢ); the activity ratio multiplies it by λₙ/λ₁.
        var sum = 0.0
        for i in lambdas.indices {
            var term = exp(-lambdas[i] * time)
            for j in lambdas.indices where j != i {
                // The numerator λ₂…λₙ is paired factor by factor with the denominators to stay in range:
                // λⱼ with (λⱼ − λᵢ), and the leftover λᵢ with (λ₁ − λᵢ).
                term *= (j == 0 ? lambdas[i] : lambdas[j]) / (lambdas[j] - lambdas[i])
            }
            sum += term
        }
        return sum
    }

    private static func n(_ id: String, _ z: Int, _ halfLife: Double?, _ decays: [(DecayMode, String, Double)]) -> Nuclide {
        let parts = id.split(separator: "-")
        let mass = Int(parts[1].prefix { $0.isNumber })!
        return Nuclide(id: id, symbol: String(parts[0]), atomicNumber: z, massNumber: mass, halfLife: halfLife,
                       decays: decays.map { Decay(mode: $0.0, daughter: $0.1, branching: $0.2) })
    }

    private static func y(_ v: Double) -> Double { v * 365.25 * 86400 }
    private static func d(_ v: Double) -> Double { v * 86400 }
    private static func h(_ v: Double) -> Double { v * 3600 }
    private static func m(_ v: Double) -> Double { v * 60 }
}
