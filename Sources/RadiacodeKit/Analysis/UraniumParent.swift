import Foundation

/// A sign that the uranium itself is there, beside the radium daughters that make the gamma lines.
///
/// Radium and its daughters (Pb-214, Bi-214) give the same gamma lines whether they sit in a uranium
/// mineral, in a radium dial or in the radon of the air: those lines cannot tell the parent. Below 100 keV
/// the daughters only give bismuth K X-rays, which this detector sees as one peak centred near 79 keV
/// (Kα at 76, Kβ at 87). Uranium adds Th-234 at 92.6 keV, the first daughter of U-238, and its own K X-rays
/// (95 and 98 keV) excited inside the mineral: none stands apart at 8 % resolution, but together they pull
/// that peak upwards. A centre well above 79 keV is therefore a hint of uranium, and only a hint: it rests
/// on the energy calibration at low energy and on one unresolved peak. Its absence says nothing: Th-234
/// alone, at its yield in a mineral in equilibrium, moves the centre by 2 to 3 keV, less than the shift
/// required here.
public struct UraniumParentHint: Sendable, Equatable {
    /// Centre of the low-energy peak, keV.
    public let centroid: Double
    /// Where bismuth X-rays alone would centre it.
    public static let daughtersOnly = 78.6
    /// The shift that counts as a hint, keV: a fifth of the peak's width, beyond what calibration and
    /// continuum usually move a centroid.
    static let minimumShift = 4.0
    static let minimumSignificance = 10.0

    static func find(isotopes: [IsotopeMatch], peaks: [Peak]) -> UraniumParentHint? {
        // The thorium series has X-rays and gammas of its own in the same peak: with it, nothing can be said.
        guard isotopes.contains(where: { $0.id == "Rn-222" && $0.isProbable }),
              !isotopes.contains(where: { $0.id == "Th-232" && $0.confidence > .improbable }) else { return nil }
        // From the bismuth Kα lines to the uranium Kα lines: wherever the blend may centre.
        guard let peak = peaks
            .filter({ (70...100).contains($0.energy) && $0.significance >= minimumSignificance })
            .max(by: { $0.significance < $1.significance }),
            peak.energy - daughtersOnly >= minimumShift else { return nil }
        return UraniumParentHint(centroid: peak.energy)
    }
}
