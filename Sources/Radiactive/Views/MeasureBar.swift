import RadiacodeKit
import SwiftUI

/// The sample being measured, in the Measure window: how long it has run, how it compares with the
/// background, and what can be done with it (hold it, start another, time it, write it down).
struct MeasureBar: View {
    let model: AppModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("Échantillon").font(.headline)
            SampleStatus(model: model)
            Spacer(minLength: 8)
            SampleControls(model: model).equatable()
        }
        .frame(minHeight: 24)
    }
}

/// Changes every second: kept apart from the controls, whose menu must not be rebuilt at that pace.
private struct SampleStatus: View {
    let model: AppModel

    var body: some View {
        if let opened = model.openedSample, let spectrum = model.spectrum {
            Text("fichier « \(opened.name) » · \(Format.clock(spectrum.duration)) · enregistré le \(opened.savedAt.formatted(date: .abbreviated, time: .shortened))")
                .foregroundStyle(.orange)
                .lineLimit(1)
        } else if let spectrum = model.spectrum {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(elapsed(spectrum.duration))
                    .monospacedDigit()
                    .help(model.isOwnSample
                        ? String(localized: "Compté dans l'app depuis « Nouvel échantillon ». Le Radiacode garde son propre spectre, plus long.")
                        : String(localized: "Tout ce que le Radiacode a accumulé depuis sa dernière remise à zéro"))
                if model.isPaused {
                    Text(model.sampleTarget.map { spectrum.duration >= $0 } == true ? String(localized: "terminé") : String(localized: "en pause"))
                        .fontWeight(.medium)
                        .foregroundStyle(.orange)
                }
                if let excess = model.rateExcess {
                    Text(excess.verdict)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(excess.rates)
                }
            }
        } else {
            Text("en attente du spectre").foregroundStyle(.secondary)
        }
    }

    private func elapsed(_ duration: TimeInterval) -> String {
        guard let target = model.sampleTarget else { return Format.clock(duration) }
        return String(localized: "\(Format.clock(duration)) sur \(Format.clock(target))")
    }
}

/// Compared by identity alone, like the controls of the spectrum: see `SpectrumControls`.
private struct SampleControls: View, Equatable {
    let model: AppModel

    static let minutes = [1, 5, 10, 30, 60]
    @State private var asksReferenceName = false
    @AppStorage(ParticleView.key) private var showParticles = false
    @State private var referenceName = ""

    static func == (a: Self, b: Self) -> Bool { a.model === b.model }

    var body: some View {
        HStack(spacing: 8) {
            Toggle("α β", isOn: $showParticles)
                .toggleStyle(.button)
                .help("Afficher, à côté du spectre, l'estimation en continu des particules alpha et bêta émises dans les sources reconnues.")
            if model.openedSample != nil {
                Button("Revenir au direct") { model.closeSample() }
                    .help("Fermer l'échantillon ouvert et retrouver la mesure en cours")
            }
            Button(model.isPaused ? String(localized: "Reprendre") : String(localized: "Pause")) {
                if model.isPaused { model.resumeMeasurement() } else { model.pauseMeasurement() }
            }
            .disabled(!model.hasSpectrum || model.acquisition != nil || model.openedSample != nil)
            .help("Pause : l'app cesse de compter, le Radiacode continue de son côté. À la reprise, ce qu'il a compté entre-temps est laissé de côté.")

            Menu("Nouvel échantillon") {
                Button("Sans limite de durée") { model.startNewSample() }
                Divider()
                ForEach(Self.minutes, id: \.self) { minutes in
                    Button("Pendant \(BackgroundDuration.title(minutes))") { model.startNewSample(lasting: TimeInterval(minutes * 60)) }
                }
                Divider()
                Button("Revenir au spectre complet de l'appareil") { model.showDeviceSpectrum() }
                    .disabled(!model.isOwnSample)
            } primaryAction: {
                model.startNewSample()
            }
            .disabled(!model.hasSpectrum && !model.isOwnSample)
            .help("Repart de zéro dans l'app, sans effacer le spectre du Radiacode. Le menu fixe une durée : la mesure s'arrête d'elle-même, avec un signal sonore.")

            Button("Ouvrir…") { model.openSample() }
                .help("Ouvrir un échantillon enregistré pour l'analyser de nouveau")
            Menu("Enregistrer") {
                Button("Échantillon, pour l'analyser plus tard…") { model.saveSample() }
                Button("Rapport en texte…") { model.saveReport() }
                Button("Spectre en CSV…") { model.exportSpectrum() }
                Button("Spectre en N42, pour InterSpec…") { model.exportSpectrum(as: .n42) }
                Button("Spectre en SPE…") { model.exportSpectrum(as: .spe) }
                Divider()
                Button("Comme spectre de référence…") {
                    referenceName = model.analysis.isotopes.first { $0.isProbable }?.id ?? ""
                    asksReferenceName = true
                }
            }
            .alert("Nom de la référence", isPresented: $asksReferenceName) {
                TextField("Thorium, minerai d'uranium, engrais…", text: $referenceName)
                Button("Enregistrer") { model.saveReference(named: referenceName) }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Le spectre cumulé, moins le bruit de fond enregistré, devient une forme que l'app cherchera dans les mesures suivantes (panneau d'Analyse, « Décomposition »). Mesurez longtemps une source que vous connaissez.")
            }
            .disabled(!model.hasSpectrum)
            .help("L'échantillon garde le spectre tel qu'il est compté : rouvert plus tard, il est analysé avec les méthodes du moment. Le rapport résume la mesure : durée, comptage, comparaison au bruit de fond, sources et pics.")
        }
        .fixedSize()
        .controlSize(.small)
    }
}
