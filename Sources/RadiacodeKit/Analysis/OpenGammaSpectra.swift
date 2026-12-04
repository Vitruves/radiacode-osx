import Foundation

extension SpectralFingerprint {
    struct Export: Decodable {
        let id: String
        /// Signed counts in successive 2 keV intervals starting at zero.
        let bins: [Double]
    }

    static let exports: [Export] = {
        let url = Bundle.main.url(forResource: "spectra", withExtension: "json", subdirectory: "OpenGamma")
            ?? Bundle.module.url(forResource: "spectra", withExtension: "json", subdirectory: "OpenGamma")
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Export].self, from: data)) ?? []
    }()

    /// Keep a labelled material or decay family distinct from an isotope standard. References to the
    /// same source share a display name so they do not veto each other as competing identifications.
    private static func label(_ id: String) -> (name: String, isotope: String?) {
        switch id {
        case "Ra-226", "RadiumDial": (String(localized: "Descendants du radon"), nil)
        case "ThoriumSource": (String(localized: "Série du thorium"), nil)
        case "Pitchblende": (String(localized: "Uraninite"), nil)
        case "CeramicPipe1820": (String(localized: "Tuyau en céramique"), nil)
        case "Uranium-glaze": (String(localized: "Glaçure à l’uranium"), nil)
        case "Fiestaware", "Zeunerite": (id, nil)
        case "Ge-68_Ga-68": ("Ge-68 / Ga-68", nil)
        case "Lu-177m": ("Lu-177m + Lu-177", nil)
        default: (id, id)
        }
    }

    /// Fold each input energy into the comparison bands using the nominal RC-103 peak width.
    /// This adapts the resolution; efficiency, shielding and the continuum can still differ.
    private static func add(energy: Double, weight: Double, to bands: inout [Double]) {
        guard energy > 0, weight != 0 else { return }
        let sigma = GammaLibrary.fwhm(at: energy) / 2.35482
        let denominator = sqrt(2.0) * sigma
        for i in bands.indices where edges[i + 1] > energy - 5 * sigma && edges[i] < energy + 5 * sigma {
            bands[i] += 0.5 * weight * (erf((edges[i + 1] - energy) / denominator) - erf((edges[i] - energy) / denominator))
        }
    }

    static let catalogue: [Self] = GammaLibrary.$resolutionScale.withValue(1) {
        openGamma + published + calculated
    }

    static let openGamma: [Self] = exports.compactMap { record in
        // Mn K X-rays from Fe-55 are below the RC threshold. Its raw spectrum is in the data pack.
        guard record.id != "Fe-55", Double(record.bins.count) * 2 >= edges.last! else { return nil }
        var weights = [Double](repeating: 0, count: edges.count - 1)
        for (i, weight) in record.bins.enumerated() {
            add(energy: Double(2 * i + 1), weight: weight, to: &weights)
        }
        let label = label(record.id)
        return Self(name: label.name, origin: .openGamma, isotopeID: label.isotope, weights: weights)
    }

    /// For catalogue entries without a corresponding measurement, compare the tabulated photopeaks
    /// weighted by the same approximate RC efficiency used by the line identification. These simple
    /// line profiles do not model scattered photons and cannot promote a result to “present”.
    static let calculated: [Self] = {
        let measured = Set(exports.map(\.id)).union(["Rn-222", "Th-232"])
        return GammaLibrary.sources.filter { !measured.contains($0.id) }.compactMap { source in
            var weights = [Double](repeating: 0, count: edges.count - 1)
            for line in source.lines {
                add(energy: line.energy, weight: IsotopeIdentifier.weight(line), to: &weights)
            }
            return Self(name: source.id, origin: .calculated, isotopeID: nil, weights: weights)
        }
    }()
}
