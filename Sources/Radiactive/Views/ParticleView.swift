import RadiacodeKit
import SwiftUI

/// The alpha and beta particles emitted in the sources recognised in the spectrum, estimated second by
/// second: each source's activity comes from the net rate in its gamma lines, and its decay chain gives the
/// particles per decay. A side panel of the Measure window, beside the spectrum it is computed from.
struct ParticleView: View {
    let model: AppModel

    static let key = "showParticles"
    static let distanceKey = "sourceDistance"

    @AppStorage(ParticleView.distanceKey) private var distance = 5.0

    private struct Entry: Identifiable {
        let match: IsotopeMatch
        let radiation: AssociatedRadiation
        let estimate: ActivityEstimate
        var id: String { match.id }

        func rate(_ modes: [DecayMode], aged: Bool = false) -> Double {
            max(estimate.activity, 0) * modes.reduce(0) { $0 + radiation.count($1, aged: aged) }
        }
    }

    private var entries: [Entry] {
        model.analysis.isotopes.filter { $0.confidence > .improbable }.compactMap { match in
            let head = RadiationInference.head(of: match.id, withUranium: match.id == "Rn-222" && model.analysis.uraniumParent != nil)
            guard let radiation = RadiationInference.infer(head: head),
                  let estimate = model.analysis.screening.sources.first(where: { $0.id == match.id })?.activity(atDistance: distance) else { return nil }
            return Entry(match: match, radiation: radiation, estimate: estimate)
        }
    }

    static let beta: [DecayMode] = [.betaMinus, .betaPlus]

    var body: some View {
        let entries = entries
        let measured = entries.filter(\.estimate.isMeasured)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Alpha et bêta estimés").font(.headline)
                    InfoButton(title: String(localized: "Alpha et bêta estimés"), text: Explain.particles)
                    Spacer()
                    if model.spectrumMode == .recent {
                        Text("spectre récent").font(.caption).foregroundStyle(.orange)
                            .help(RecentWindow.explanation(model.recentWindow))
                    }
                }
                DistanceField()
                    .padding(.top, 8)

                HStack(alignment: .top, spacing: 16) {
                    Total(symbol: "α", value: measured.reduce(0) { $0 + $1.rate([.alpha]) }, isKnown: !measured.isEmpty)
                    Divider()
                    Total(symbol: "β", value: measured.reduce(0) { $0 + $1.rate(Self.beta) }, isKnown: !measured.isEmpty)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                Text("Particules émises chaque seconde dans la source, pour une source ponctuelle et nue à cette distance. À un facteur 2 près.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)

                if entries.isEmpty {
                    Text(model.displayedSpectrum == nil
                        ? String(localized: "en attente du spectre")
                        : String(localized: "Aucune source reconnue pour l'instant : sans émetteur gamma identifié, rien ne peut être estimé."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                }
                ForEach(entries) { entry in
                    Divider().padding(.vertical, 12)
                    SourceRow(match: entry.match, radiation: entry.radiation, estimate: entry.estimate, color: model.color(for: entry.match.id)) {
                        model.showNuclide(entry.radiation.head.id)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Reads nothing that changes with the measurement, so typing in it is not interrupted every second.
private struct DistanceField: View {
    @AppStorage(ParticleView.distanceKey) private var distance = 5.0

    var body: some View {
        HStack(spacing: 6) {
            Text("Source à")
            TextField("Distance", value: $distance, format: .number.precision(.fractionLength(0...1)))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(width: 52)
            Text("cm du détecteur")
            Stepper("Distance", value: $distance, in: 0.5...500, step: 1).labelsHidden()
        }
        .font(.callout)
        .onChange(of: distance) { distance = min(max(distance, 0.5), 500) }
        .help("Distance entre la source et le cristal, repéré par le symbole au dos du Radiacode. L'activité estimée croît comme son carré : c'est elle qui fixe l'échelle.")
    }
}

private struct Total: View {
    let symbol: String
    let value: Double
    let isKnown: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(symbol).font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(isKnown ? ParticleFormat.count(value) : "—")
                    .font(.system(size: 30, weight: .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("/s").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct SourceRow: View {
    let match: IsotopeMatch
    let radiation: AssociatedRadiation
    let estimate: ActivityEstimate
    let color: Color
    let onShowChain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Rectangle().fill(match.isProbable ? color : Color.secondary).frame(width: 9, height: 9)
                Text(match.id).font(.headline)
                Text(match.confidence.title.lowercased()).foregroundStyle(.secondary)
                Spacer()
                Button("Chaîne", action: onShowChain)
                    .buttonStyle(.link)
                    .help("Voir la chaîne de désintégration de \(radiation.head.id)")
            }
            if estimate.isMeasured {
                Line(label: String(localized: "activité de \(radiation.head.id)"), value: "\(ParticleFormat.activity(estimate.activity)) ± \(Format.number(estimate.sigma / estimate.activity * 100, digits: 0)) %")
                Line(label: "α", value: perSecond(radiation.count(.alpha, aged: false)), note: emitters([.alpha]))
                Line(label: "β", value: perSecond(count(ParticleView.beta, aged: false)), note: emitters(ParticleView.beta))
                if radiation.hasAgedPart {
                    Text("Source ancienne, toute la chaîne installée : jusqu'à \(perSecond(radiation.count(.alpha, aged: true))) en α et \(perSecond(count(ParticleView.beta, aged: true))) en β.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Line(label: String(localized: "activité de \(radiation.head.id)"), value: String(localized: "moins de \(ParticleFormat.activity(estimate.upperLimit))"))
                Text("Signal gamma encore trop faible pour chiffrer ses particules.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func count(_ modes: [DecayMode], aged: Bool) -> Double {
        modes.reduce(0) { $0 + radiation.count($1, aged: aged) }
    }

    private func perSecond(_ perDecay: Double) -> String {
        "\(ParticleFormat.count(estimate.activity * perDecay)) /s"
    }

    /// The emitters present at once, for the line's caption.
    private func emitters(_ modes: [DecayMode]) -> String {
        radiation.emissions.filter { modes.contains($0.mode) && $0.gate == nil }.map(\.emitter.id).joined(separator: ", ")
    }
}

private struct Line: View {
    let label: String
    let value: String
    var note = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).foregroundStyle(.secondary).frame(width: 118, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(value).monospacedDigit()
                if !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.callout)
    }
}

enum ParticleFormat {
    /// "840", "12,4 k", "3,1 M".
    static func count(_ value: Double) -> String {
        switch abs(value) {
        case ..<1000: Format.significant(value)
        case ..<1e6: "\(Format.significant(value / 1e3)) k"
        case ..<1e9: "\(Format.significant(value / 1e6)) M"
        default: "\(Format.significant(value / 1e9)) G"
        }
    }

    /// "840 Bq", "12,4 kBq", "3,1 MBq".
    static func activity(_ becquerels: Double) -> String {
        count(becquerels).replacingOccurrences(of: " ", with: "\u{00A0}").appending(becquerels.magnitude < 1000 ? " Bq" : "Bq")
    }
}
