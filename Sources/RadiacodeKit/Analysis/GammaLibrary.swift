import Foundation

/// A gamma (or X-ray) emission line of a source.
public struct GammaLine: Identifiable, Hashable, Sendable {
    public let energy: Double // keV
    public let emitter: String // nuclide that emits the photon, e.g. "Bi-214"
    public let intensity: Double // photons per decay of the source
    public let sourceID: String
    /// A K X-ray that follows the source's decays rather than a gamma line of its own (see `GammaSource.xrays`).
    public var isXRay = false
    public var id: String { "\(sourceID)/\(emitter)/\(energy)" }
}

/// Something a gamma spectrum can reveal: a nuclide, or a decay chain whose members are seen together.
public struct GammaSource: Identifiable, Sendable {
    public let id: String // short label, e.g. "Cs-137"
    public let name: String
    public let detail: String // where it is usually met
    public let lines: [GammaLine]
    /// K X-rays emitted along with the gammas, strong enough to make a peak of their own below 100 keV.
    /// They explain that peak once the source is identified by its gamma lines, and nothing more: they do
    /// not identify the source (every heavy element near the detector fluoresces there, and a thin absorber
    /// removes them), so they are kept out of `lines`, of the score and of every fit.
    public let xrays: [GammaLine]

    init(_ id: String, _ name: String, _ detail: String, _ lines: [(energy: Double, emitter: String, intensity: Double)],
         xrays: [(energy: Double, emitter: String, intensity: Double)] = []) {
        self.id = id
        // The library is written in French; the app's string table translates it.
        self.name = String(localized: String.LocalizationValue(name))
        self.detail = String(localized: String.LocalizationValue(detail))
        self.lines = lines.map { GammaLine(energy: $0.energy, emitter: $0.emitter, intensity: $0.intensity, sourceID: id) }
        self.xrays = xrays.map { GammaLine(energy: $0.energy, emitter: $0.emitter, intensity: $0.intensity, sourceID: id, isXRay: true) }
    }
}

/// Main lines of the sources a hobby gamma spectrometer usually meets.
public enum GammaLibrary {
    public static let sources: [GammaSource] = [
        // Natural decay chains
        GammaSource("Rn-222", "Série de l'uranium 238 : radium 226, radon 222 et leurs descendants", "Radon de l'air et des sols, minéraux uranifères, cadrans lumineux au radium", [
            (53.23, "Pb-214", 0.011), (186.211, "Ra-226", 0.03555), (241.99, "Pb-214", 0.073), (295.22, "Pb-214", 0.184),
            (351.93, "Pb-214", 0.356), (609.31, "Bi-214", 0.455), (665.45, "Bi-214", 0.015), (768.36, "Bi-214", 0.049),
            (806.17, "Bi-214", 0.013), (934.06, "Bi-214", 0.031), (1120.29, "Bi-214", 0.149), (1155.19, "Bi-214", 0.016),
            (1238.11, "Bi-214", 0.058), (1281.00, "Bi-214", 0.014), (1377.67, "Bi-214", 0.040), (1401.50, "Bi-214", 0.013),
            (1407.98, "Bi-214", 0.024), (1509.23, "Bi-214", 0.021), (1729.60, "Bi-214", 0.029), (1764.49, "Bi-214", 0.153),
            (1847.42, "Bi-214", 0.020), (2118.55, "Bi-214", 0.012), (2204.21, "Bi-214", 0.049), (2447.86, "Bi-214", 0.015),
        ], xrays: [
            // Bismuth Kα1 and Kα2 after the β decay of Pb-214 (77.1 and 74.8 keV, about 10 % and 6 %), as
            // the single peak the detector makes of them.
            (76.2, "Bi Kα", 0.16),
        ]),
        GammaSource("Pb-210", "Plomb 210 (radon vieilli)", "Descendant à vie longue du radon : dépôts, vieux plomb, poussières", [
            (46.54, "Pb-210", 0.043),
        ]),
        GammaSource("Th-232", "Thorium 232 / thoron (Rn-220)", "Manchons de lampe à gaz, électrodes de soudure thoriées, monazite, sable noir", [
            (129.07, "Ac-228", 0.024), (209.25, "Ac-228", 0.039), (238.63, "Pb-212", 0.436), (240.99, "Ra-224", 0.041),
            (270.25, "Ac-228", 0.035), (277.37, "Tl-208", 0.023), (300.09, "Pb-212", 0.033), (328.00, "Ac-228", 0.029),
            (338.32, "Ac-228", 0.113), (463.00, "Ac-228", 0.044), (510.77, "Tl-208", 0.081), (583.19, "Tl-208", 0.304),
            (727.33, "Bi-212", 0.066), (763.13, "Tl-208", 0.006), (785.37, "Bi-212", 0.011), (794.95, "Ac-228", 0.043),
            (860.56, "Tl-208", 0.045), (911.20, "Ac-228", 0.258), (964.77, "Ac-228", 0.050), (968.97, "Ac-228", 0.158),
            (1588.19, "Ac-228", 0.032), (1620.50, "Bi-212", 0.015), (1630.63, "Ac-228", 0.016), (2614.51, "Tl-208", 0.359),
        ], xrays: [
            // Bismuth Kα after the β decay of Pb-212 (about 17 % and 10 %).
            (76.2, "Bi Kα", 0.27),
        ]),
        GammaSource("U-238", "Uranium 238", "Uranium naturel ou appauvri : verre et céramiques à l'uranium, minerais", [
            // DDEP / LNHB, Th-234_tables.pdf and Pa-234m_tables.pdf, gamma emissions per decay.
            // The RC-103 merges the 92.38 and 92.80 keV lines (2.18% and 2.15%) into one peak.
            (63.30, "Th-234", 0.0375), (92.59, "Th-234", 0.0433), (766.361, "Pa-234m", 0.00323), (1001.026, "Pa-234m", 0.00847),
        ]),
        GammaSource("U-235", "Uranium 235", "Uranium naturel ou enrichi", [
            (143.767, "U-235", 0.1094), (163.356, "U-235", 0.0508), (185.720, "U-235", 0.570), (205.316, "U-235", 0.0502),
        ]),
        GammaSource("Rn-219", "Actinon (Rn-219, série U-235)", "Descendants de l'uranium 235 : minerais riches, sources au radium anciennes", [
            (269.46, "Ra-223", 0.139), (271.23, "Rn-219", 0.108), (351.06, "Bi-211", 0.130), (401.81, "Rn-219", 0.066),
            (404.85, "Pb-211", 0.038), (832.01, "Pb-211", 0.035),
        ]),
        GammaSource("K-40", "Potassium 40", "Naturel : sels de potassium, engrais, bananes, béton, corps humain", [
            (1460.82, "K-40", 0.107),
        ]),
        GammaSource("Be-7", "Béryllium 7", "Cosmogénique : filtres à air, eau de pluie", [
            (477.60, "Be-7", 0.104),
        ]),
        GammaSource("Lu-176", "Lutécium 176", "Cristaux de scintillation LYSO/LSO", [
            (88.34, "Lu-176", 0.145), (201.83, "Lu-176", 0.780), (306.78, "Lu-176", 0.935),
        ]),
        // Fission and activation products
        GammaSource("Cs-137", "Césium 137", "Retombées nucléaires (Tchernobyl, essais), sources scellées", [
            (661.66, "Cs-137", 0.851),
        ]),
        GammaSource("Cs-134", "Césium 134", "Retombées nucléaires récentes", [
            (569.33, "Cs-134", 0.154), (604.72, "Cs-134", 0.976), (795.86, "Cs-134", 0.855), (801.95, "Cs-134", 0.087),
        ]),
        GammaSource("I-131", "Iode 131", "Retombées récentes, traitement de la thyroïde", [
            (284.31, "I-131", 0.061), (364.49, "I-131", 0.815), (636.99, "I-131", 0.072),
        ]),
        GammaSource("Co-60", "Cobalt 60", "Sources industrielles et médicales, aciers contaminés", [
            (1173.23, "Co-60", 0.999), (1332.49, "Co-60", 1.0),
        ]),
        GammaSource("Am-241", "Américium 241", "Détecteurs de fumée ioniques", [
            (59.54, "Am-241", 0.359),
        ]),
        GammaSource("Eu-154", "Europium 154", "Produit d'activation, sources anciennes", [
            (123.07, "Eu-154", 0.404), (723.30, "Eu-154", 0.201), (873.18, "Eu-154", 0.122), (996.29, "Eu-154", 0.105),
            (1004.76, "Eu-154", 0.180), (1274.43, "Eu-154", 0.349),
        ]),
        GammaSource("Ag-110m", "Argent 110m", "Produit d'activation (réacteurs)", [
            (657.76, "Ag-110m", 0.944), (763.94, "Ag-110m", 0.224), (884.68, "Ag-110m", 0.741), (937.49, "Ag-110m", 0.345),
            (1384.29, "Ag-110m", 0.249),
        ]),
        GammaSource("Mn-54", "Manganèse 54", "Produit d'activation, source d'étalonnage", [
            (834.85, "Mn-54", 1.0),
        ]),
        // Calibration sources
        GammaSource("Na-22", "Sodium 22", "Source d'étalonnage", [
            (511.00, "Annihilation β⁺", 1.80), (1274.54, "Na-22", 0.999),
        ]),
        GammaSource("Ba-133", "Baryum 133", "Source d'étalonnage", [
            (81.00, "Ba-133", 0.33), (276.40, "Ba-133", 0.072), (302.85, "Ba-133", 0.183), (356.01, "Ba-133", 0.621),
            (383.85, "Ba-133", 0.089),
        ]),
        GammaSource("Eu-152", "Europium 152", "Source d'étalonnage", [
            (121.78, "Eu-152", 0.285), (244.70, "Eu-152", 0.076), (344.28, "Eu-152", 0.266), (778.90, "Eu-152", 0.129),
            (964.08, "Eu-152", 0.145), (1085.84, "Eu-152", 0.101), (1112.08, "Eu-152", 0.137), (1408.01, "Eu-152", 0.210),
        ]),
        GammaSource("Co-57", "Cobalt 57", "Source d'étalonnage", [
            (122.06, "Co-57", 0.856), (136.47, "Co-57", 0.107),
        ]),
        GammaSource("Cd-109", "Cadmium 109", "Source d'étalonnage", [
            (88.03, "Cd-109", 0.036),
        ]),
        GammaSource("Y-88", "Yttrium 88", "Source d'étalonnage", [
            (898.04, "Y-88", 0.937), (1836.06, "Y-88", 0.992),
        ]),
        // Medical and industrial
        GammaSource("Tc-99m", "Technétium 99m", "Médecine nucléaire (scintigraphies)", [
            (140.51, "Tc-99m", 0.89),
        ]),
        GammaSource("I-123", "Iode 123", "Médecine nucléaire (thyroïde)", [
            (158.97, "I-123", 0.833),
        ]),
        GammaSource("In-111", "Indium 111", "Médecine nucléaire", [
            (171.28, "In-111", 0.906), (245.35, "In-111", 0.941),
        ]),
        GammaSource("Ga-67", "Gallium 67", "Médecine nucléaire", [
            (93.31, "Ga-67", 0.389), (184.58, "Ga-67", 0.214), (300.22, "Ga-67", 0.168), (393.53, "Ga-67", 0.046),
        ]),
        GammaSource("Tl-201", "Thallium 201", "Médecine nucléaire (scintigraphie cardiaque)", [
            (70.80, "Hg Kα", 0.46), (167.43, "Tl-201", 0.100),
        ]),
        GammaSource("Lu-177", "Lutécium 177", "Radiothérapie interne (cancers neuroendocrines, prostate)", [
            (112.95, "Lu-177", 0.062), (208.37, "Lu-177", 0.104),
        ]),
        GammaSource("Ir-192", "Iridium 192", "Radiographie industrielle, curiethérapie", [
            (295.96, "Ir-192", 0.287), (308.46, "Ir-192", 0.300), (316.51, "Ir-192", 0.828), (468.07, "Ir-192", 0.478),
            (604.41, "Ir-192", 0.082),
        ]),
        GammaSource("Se-75", "Sélénium 75", "Radiographie industrielle", [
            (121.12, "Se-75", 0.172), (136.00, "Se-75", 0.585), (264.66, "Se-75", 0.589), (279.54, "Se-75", 0.250),
            (400.66, "Se-75", 0.114),
        ]),
        // More fission and activation products, calibration and medical sources
        GammaSource("Zr-95", "Zirconium 95 / Niobium 95", "Retombées de fission récentes (quelques mois)", [
            (724.19, "Zr-95", 0.443), (756.73, "Zr-95", 0.544), (765.80, "Nb-95", 0.998),
        ]),
        GammaSource("Ba-140", "Baryum 140 / Lanthane 140", "Retombées de fission très récentes (quelques semaines)", [
            (328.76, "La-140", 0.203), (487.02, "La-140", 0.455), (537.26, "Ba-140", 0.244), (815.77, "La-140", 0.233),
            (1596.21, "La-140", 0.954),
        ]),
        GammaSource("Ru-106", "Ruthénium 106 / Rhodium 106", "Retombées de fission, sources ophtalmiques", [
            (511.86, "Rh-106", 0.204), (621.93, "Rh-106", 0.099), (1050.41, "Rh-106", 0.016),
        ]),
        GammaSource("Sb-125", "Antimoine 125", "Produit de fission et d'activation", [
            (427.87, "Sb-125", 0.296), (463.36, "Sb-125", 0.105), (600.60, "Sb-125", 0.178), (635.95, "Sb-125", 0.113),
        ]),
        GammaSource("Co-56", "Cobalt 56", "Produit de cyclotron, étalonnage à haute énergie", [
            (846.77, "Co-56", 0.999), (1037.84, "Co-56", 0.141), (1238.29, "Co-56", 0.663), (1771.36, "Co-56", 0.154),
            (2598.50, "Co-56", 0.170),
        ]),
        GammaSource("Fe-59", "Fer 59", "Produit d'activation de l'acier", [
            (1099.25, "Fe-59", 0.565), (1291.59, "Fe-59", 0.432),
        ]),
        GammaSource("Sc-46", "Scandium 46", "Produit d'activation, traceur industriel", [
            (889.28, "Sc-46", 1.0), (1120.55, "Sc-46", 1.0),
        ]),
        GammaSource("Na-24", "Sodium 24", "Activation neutronique (15 heures de demi-vie)", [
            (1368.63, "Na-24", 1.0), (2754.01, "Na-24", 0.999),
        ]),
        GammaSource("Ag-108m", "Argent 108m", "Produit d'activation de l'argent, à vie longue", [
            (433.94, "Ag-108m", 0.905), (614.28, "Ag-108m", 0.898), (722.91, "Ag-108m", 0.908),
        ]),
        GammaSource("Bi-207", "Bismuth 207", "Source d'étalonnage", [
            (569.70, "Bi-207", 0.977), (1063.66, "Bi-207", 0.745), (1770.23, "Bi-207", 0.069),
        ]),
        GammaSource("Ho-166m", "Holmium 166m", "Source d'étalonnage à nombreuses raies", [
            (184.41, "Ho-166m", 0.725), (280.46, "Ho-166m", 0.297), (410.96, "Ho-166m", 0.113), (711.70, "Ho-166m", 0.549),
            (810.29, "Ho-166m", 0.573),
        ]),
        GammaSource("Mo-99", "Molybdène 99", "Générateurs de technétium des services de médecine nucléaire", [
            (140.51, "Tc-99m", 0.890), (181.07, "Mo-99", 0.060), (739.50, "Mo-99", 0.121), (777.92, "Mo-99", 0.043),
        ]),
        GammaSource("Ac-225", "Actinium 225", "Radiothérapie alpha ciblée", [
            (218.12, "Fr-221", 0.114), (440.45, "Bi-213", 0.259),
        ]),
        GammaSource("La-138", "Lanthane 138", "Naturel : cristaux de scintillation au lanthane, verres optiques", [
            (788.74, "La-138", 0.344), (1435.80, "La-138", 0.656),
        ]),
        // Other
        GammaSource("β⁺", "Annihilation β⁺", "Émetteurs de positons (F-18 des examens TEP, Na-22), rayons cosmiques", [
            (511.00, "Annihilation", 1.0),
        ]),
        GammaSource("Pb-X", "Fluorescence X du plomb", "Plomb proche du détecteur (blindage, briques, lests)", [
            (74.97, "Pb Kα", 1.0),
        ]),
    ]

    /// Every line a peak can be labelled with, companion X-rays included.
    public static let lines: [GammaLine] = sources.flatMap { $0.lines + $0.xrays }.sorted { $0.energy < $1.energy }

    private static let sourcesByID = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0) })

    public static func source(id: String) -> GammaSource? { sourcesByID[id] }

    /// Relative peak width (FWHM / E) at 662 keV the analysis assumes for the RC-103's CsI(Tl) crystal.
    public static let nominalRelativeWidth = 0.084
    /// Width of this detector's peaks over the assumed one, as `Resolution.measure` finds it. Set around an
    /// analysis with `$resolutionScale.withValue`: everything that uses a peak width then follows.
    @TaskLocal public static var resolutionScale = 1.0

    /// Peak width (FWHM, keV): about 8.4 % at 662 keV, scaling with √E, times `resolutionScale`.
    public static func fwhm(at energy: Double) -> Double {
        resolutionScale * nominalRelativeWidth * (661.66 * max(energy, 1)).squareRoot()
    }

    /// A peak centred at `energy` can come from any line this close (half the peak width).
    public static func searchRadius(at energy: Double) -> Double {
        max(5, fwhm(at: energy) / 2)
    }

    /// Lines within `searchRadius` of `energy`, closest first.
    public static func candidates(near energy: Double, limit: Int = 6) -> [GammaLine] {
        let radius = searchRadius(at: energy)
        return lines
            .filter { abs($0.energy - energy) <= radius }
            .sorted { abs($0.energy - energy) < abs($1.energy - energy) }
            .prefix(limit)
            .map { $0 }
    }
}
