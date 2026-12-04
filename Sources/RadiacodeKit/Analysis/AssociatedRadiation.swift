import Foundation

/// The alpha and beta particles that go with a source recognised by its gamma rays. The detector sees
/// neither: they are deduced from the decay chain, for a chain in equilibrium with its head, where every
/// member decays as often as the head does (times the branching that leads to it).
public struct AssociatedRadiation: Sendable {
    public struct Emission: Identifiable, Sendable {
        public let emitter: Nuclide
        public let mode: DecayMode
        /// Particles per decay of the chain's head.
        public let perDecay: Double
        /// A long-lived member above this one in the chain: the emission only reaches this level once that
        /// member has grown in, which takes a few of its half-lives. Nil for what follows the head at once.
        public let gate: Nuclide?
        public var id: String { "\(emitter.id) \(mode.rawValue)" }
    }

    /// The nuclide the counts are given per decay of.
    public let head: Nuclide
    /// In the order of the chain.
    public let emissions: [Emission]

    /// Particles of `mode` per decay of the head: those present at once, and those that come with age.
    public func count(_ mode: DecayMode, aged: Bool) -> Double {
        emissions.filter { $0.mode == mode && (aged || $0.gate == nil) }.reduce(0) { $0 + $1.perDecay }
    }

    public var hasAgedPart: Bool { emissions.contains { $0.gate != nil } }
}

public enum RadiationInference {
    /// A member with a longer half-life than this holds back what follows it for years.
    static let gateHalfLife: TimeInterval = 365.25 * 86400

    /// The head of the chain a library source stands for. The uranium series is recognised by the gammas of
    /// radium's daughters: its head is radium 226, or uranium 238 when the spectrum hints at the uranium itself.
    public static func head(of sourceID: String, withUranium: Bool = false) -> String {
        switch sourceID {
        case "Rn-222": withUranium ? "U-238" : "Ra-226"
        case "Rn-219": "U-235"
        default: sourceID
        }
    }

    /// Alpha and beta emissions of the chain under `head`. The walk stops at a daughter that outlives the
    /// head: it cannot be in equilibrium with it. Nil when the library has no chain for `head`.
    public static func infer(head headID: String) -> AssociatedRadiation? {
        guard let head = DecayLibrary.nuclide(headID), let limit = head.halfLife else { return nil }
        var totals: [String: (emitter: Nuclide, mode: DecayMode, perDecay: Double, gate: Nuclide?)] = [:]
        var order: [String] = []
        func walk(_ nuclide: Nuclide, weight: Double, gate: Nuclide?) {
            for decay in nuclide.decays {
                let share = weight * decay.branching
                if [.alpha, .betaMinus, .betaPlus].contains(decay.mode) {
                    let key = "\(nuclide.id) \(decay.mode.rawValue)"
                    if totals[key] == nil { order.append(key) }
                    totals[key] = (nuclide, decay.mode, (totals[key]?.perDecay ?? 0) + share, gate)
                }
                guard let daughter = DecayLibrary.nuclide(decay.daughter), let halfLife = daughter.halfLife, halfLife <= limit else { continue }
                walk(daughter, weight: share, gate: gate ?? (halfLife > gateHalfLife ? daughter : nil))
            }
        }
        walk(head, weight: 1, gate: nil)
        guard !order.isEmpty else { return nil }
        return AssociatedRadiation(head: head, emissions: order.compactMap { totals[$0] }.map {
            .init(emitter: $0.emitter, mode: $0.mode, perDecay: $0.perDecay, gate: $0.gate)
        })
    }
}

/// What it takes to turn a net count rate in a peak into an activity: how often the crystal keeps the whole
/// energy of a photon that reaches it, and what share of a source's photons reach it at all.
public enum DetectorResponse {
    /// Side of the RC-103's cubic CsI(Tl) crystal, cm.
    public static let crystalSide = 1.0

    /// Share of the photons entering the crystal that leave all their energy in it. A rough curve for one
    /// centimetre of CsI: about 8 % at 662 keV (a third of the photons interact, a quarter of those end in
    /// the peak), falling as E^-1.35, and 90 % at most below 110 keV, where the casing takes the rest.
    /// Good to a factor of about 1.5: the device has no published efficiency curve.
    public static func photopeakEfficiency(_ energy: Double) -> Double {
        min(0.9, 0.08 * pow(661.66 / max(energy, 1), 1.35))
    }

    /// Share of the photons of a point source that enter the crystal's face, the source being on its axis
    /// `distance` centimetres away: the solid angle of a square, over 4π.
    public static func geometricShare(distance: Double) -> Double {
        let d = max(distance, 0.1), a = crystalSide
        return atan(a * a / (2 * d * (4 * d * d + 2 * a * a).squareRoot())) / Double.pi
    }
}

/// The activity of a recognised source, from the net rate in its strongest lines.
public struct ActivityEstimate: Sendable, Equatable {
    /// Becquerels of the chain's head, and their statistical standard deviation. The efficiency curve and
    /// the geometry add a factor of about two that the deviation does not hold.
    public let activity: Double
    public let sigma: Double
    /// Whether the rate stands clear of zero (2 σ); otherwise only `upperLimit` means something.
    public var isMeasured: Bool { activity >= 2 * sigma }
    /// The activity stays under it with 95 % probability (ISO 11929).
    public var upperLimit: Double { CharacteristicLimits(value: activity, sigma: sigma)?.upperLimit ?? activity + 1.645 * sigma }
}

extension SourceEvidence {
    /// Activity of a point source `distance` centimetres from the crystal, with nothing in between: the net
    /// rate in the strongest line group, over the photons that group gives per decay, the share of them the
    /// crystal counts in the peak, and the share of the source's photons that reach it. Nil when no line
    /// group could be fitted.
    public func activity(atDistance distance: Double) -> ActivityEstimate? {
        guard rateSigma > 0, let group = groups.first else { return nil }
        let perDecay = group.lines.reduce(0) { $0 + $1.intensity * DetectorResponse.photopeakEfficiency($1.energy) }
        let yield = perDecay * DetectorResponse.geometricShare(distance: distance)
        guard yield > 0 else { return nil }
        return ActivityEstimate(activity: rate / yield, sigma: rateSigma / yield)
    }
}
