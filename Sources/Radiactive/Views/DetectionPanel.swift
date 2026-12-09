import RadiacodeKit
import SwiftUI

/// Targeted search for one source that may be barely present: every line fitted, then combined.
struct DetectionPanel: View {
    @Bindable var model: AppModel
    /// Whether the window's centre shows the fit, and how to open or close it.
    var showsFit = false
    var onShowFit: () -> Void = {}
    @AppStorage("backgroundMinutes") private var backgroundMinutes = 0

    /// Significance (σ) above which the source is declared detected, and above which it is worth a longer look.
    private static let detected = 3.0, hint = 1.645

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Détection fine").font(.title2.bold())
                    InfoButton(title: String(localized: "Comment la détection est calculée"), text: Explain.detection)
                    Spacer()
                }
                DetectionSourcePicker(model: model).equatable()

                if let search = model.sourceSearch, let spectrum = model.displayedSpectrum, !search.fits.isEmpty {
                    verdict(search)
                    SectionLink("Raies ajustées", detail: "Tracé et résidus", isOpen: showsFit, action: onShowFit)
                        .help("Chaque raie avec sa courbe ajustée, le continuum et ce que l'ajustement laisse de côté")
                    lines(search)
                    if let main = search.fits.first { currie(main, search: search) }
                    advice(search, spectrum: spectrum)
                } else {
                    Text(model.displayedSpectrum == nil
                        ? "En attente du spectre."
                        : "Aucune raie de cette source n'est dans la plage d'énergie du détecteur.")
                        .foregroundStyle(.secondary)
                }

                GroupBox("Sensibilité de la recherche de pics") {
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("Seuil", selection: $model.peakThreshold) {
                            ForEach(PeakThreshold.choices, id: \.self) { Text(PeakThreshold.title($0)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        Text("À 3 σ, des pics plus faibles apparaissent, mais aussi davantage de faux pics dus au hasard : une source n'est annoncée que si plusieurs de ses raies sont trouvées.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                }

                DisclosureGroup("Conseils pour une mesure sensible") {
                    Text("""
                    1. Mesurez d'abord le bruit de fond, sans échantillon, au même endroit et au moins aussi longtemps que durera la mesure.
                    2. Placez l'échantillon contre le détecteur (le repère au dos de l'appareil), le plus près et le plus massif possible : terre séchée, champignons séchés ou cendres concentrent l'activité.
                    3. Laissez compter longtemps : la sensibilité progresse comme la racine carrée du temps, quatre fois plus long pour deux fois mieux.
                    4. Ne déplacez rien entre le fond et la mesure, et éloignez les autres sources (manchons, minéraux, montres anciennes).
                    """)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                }
            }
            .padding(16)
        }
    }

    private func verdict(_ search: SourceSearch) -> some View {
        let z = search.combinedSignificance
        let (title, color, detail): (String, Color, String) = switch z {
        case Self.detected...: (String(localized: "Détecté"), .green, String(localized: "Le signal dépasse 3 σ : moins d'une chance sur 700 que ce soit le hasard."))
        case Self.hint...: (String(localized: "Indice"), .orange, String(localized: "Signal entre 1,6 et 3 σ : compatible avec une trace, mais pas concluant. Prolongez la mesure."))
        default: (String(localized: "Non détecté"), .secondary, String(localized: "Aucun signal au-dessus des fluctuations du fond."))
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title)
                    .font(.title.bold())
                    .foregroundStyle(color)
                Text("\(Format.number(z, digits: 1)) σ")
                    .font(.title2)
                    .monospacedDigit()
                Spacer()
                if model.spectrumMode == .recent {
                    RecentBadge(window: model.recentWindow)
                }
                if model.activeBackground != nil {
                    Text("fond soustrait").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private func lines(_ search: SourceSearch) -> some View {
        GroupBox {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
                GridRow {
                    Text("Énergie")
                    Text("Émetteur")
                    Text("Coups nets").gridColumnAlignment(.trailing)
                    Text("σ").gridColumnAlignment(.trailing)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ForEach(search.fits) { fit in
                    GridRow {
                        Text("\(Format.number(fit.line.energy, digits: 1)) keV")
                        Text(fit.line.emitter)
                        Text("\(Format.number(fit.area, digits: 0)) ± \(Format.number(fit.sigma, digits: 0))")
                        Text(Format.number(fit.significance, digits: 1))
                            .fontWeight(fit.significance >= Self.detected ? .bold : .regular)
                    }
                    .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private func currie(_ main: LineFit, search: SourceSearch) -> some View {
        GroupBox("Raie principale · limites de Currie") {
            VStack(alignment: .leading, spacing: 5) {
                LabeledContent("Raie", value: String(localized: "\(main.line.emitter) · \(Format.number(main.line.energy, digits: 1)) keV"))
                LabeledContent("Aire nette", value: String(localized: "\(Format.number(main.area, digits: 0)) ± \(Format.number(main.sigma, digits: 0)) coups"))
                LabeledContent("Seuil de décision L_C", value: String(localized: "\(Format.number(main.decisionThreshold, digits: 0)) coups"))
                LabeledContent("Limite de détection L_D", value: String(localized: "\(Format.number(main.detectionLimit, digits: 0)) coups"))
                if let limits = main.limits {
                    // ISO 11929: what can be said of the true net count, which cannot be negative.
                    LabeledContent("Valeur vraie (95 %)", value: main.area > main.decisionThreshold
                        ? String(localized: "\(Format.number(limits.lower, digits: 0)) à \(Format.number(limits.upper, digits: 0)) coups")
                        : String(localized: "moins de \(Format.number(limits.upperLimit, digits: 0)) coups"))
                        .help("Selon ISO 11929 : intervalle qui contient la valeur vraie avec 95 % de probabilité si la raie est détectée, sinon limite sous laquelle elle se trouve avec 95 % de probabilité. Jamais négatif, contrairement à « aire ± incertitude ».")
                    if search.duration > 0 {
                        LabeledContent("Taux vrai (95 %)", value: main.area > main.decisionThreshold
                            ? String(localized: "\(Format.significant(limits.lower / search.duration * 60)) à \(Format.significant(limits.upper / search.duration * 60)) coups/min")
                            : String(localized: "moins de \(Format.significant(limits.upperLimit / search.duration * 60)) coups/min"))
                    }
                }
                if search.duration > 0 {
                    LabeledContent("Taux net", value: String(localized: "\(Format.significant(main.area / search.duration * 60)) coups/min"))
                }
                // Always shown, so the panel does not jump by a row each time the noise carries the area across L_C.
                LabeledContent("Durée pour franchir L_C", value: main.area > main.decisionThreshold
                    ? String(localized: "franchi")
                    : search.timeToDetection.map(Format.span) ?? String(localized: "hors de portée"))
            }
            .monospacedDigit()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    @ViewBuilder
    private func advice(_ search: SourceSearch, spectrum: Spectrum) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                if let record = model.background {
                    if let mismatch = model.backgroundMismatch {
                        Text(mismatch.explanation)
                    } else if model.activeBackground == nil {
                        Text("Un fond de \(Format.duration(record.spectrum.duration)) est enregistré mais n'est pas soustrait.")
                        Toggle("Soustraire le bruit de fond", isOn: $model.subtractBackground)
                    } else {
                        let share = search.backgroundNoiseShare
                        Text("Le fond soustrait (\(Format.duration(record.spectrum.duration))) apporte \(Format.number(share * 100, digits: 0)) % du bruit sous la raie principale.")
                        if share > 0.5 {
                            Text("Il limite la sensibilité : un fond plus long (au moins \(Format.duration(spectrum.duration)), la durée de cette mesure) aiderait davantage que de prolonger la mesure.")
                                .foregroundStyle(.orange)
                        }
                    }
                } else {
                    Text("Sans bruit de fond soustrait, une raie présente dans l'environnement (ou dans le détecteur) compte comme un signal de l'échantillon.")
                }
                HStack {
                    BackgroundDurationPicker(title: String(localized: "Durée du fond")).equatable()
                        .fixedSize()
                    Button("Mesurer…") { model.pendingAction = .acquireBackground(minutes: backgroundMinutes) }
                        .disabled(!model.isConnected)
                }
            }
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        } label: {
            HStack {
                Text("Bruit de fond")
                InfoButton(title: String(localized: "Pourquoi un bruit de fond"), text: Explain.background)
            }
        }
    }
}

/// Durations offered for a guided background measurement, in minutes.
enum BackgroundDuration {
    /// 0 stands for "until the spectrum has settled".
    static let choices = [0, 10, 30, 60, 120, 240, 480, 720]

    static func title(_ minutes: Int) -> String {
        if minutes == 0 { return String(localized: "Jusqu'à stabilité") }
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h"
    }
}

// The two pickers below are views of their own, compared by identity alone: the panels around them are
// redrawn with every measurement, and a redrawn pop-up menu closes under the pointer.

struct DetectionSourcePicker: View, Equatable {
    @Bindable var model: AppModel

    static func == (a: Self, b: Self) -> Bool { a.model === b.model }

    var body: some View {
        Picker("Nucléide cherché", selection: $model.detectionSourceID) {
            ForEach(GammaLibrary.sources) { Text("\($0.id) · \($0.name)").tag($0.id) }
        }
    }
}

struct BackgroundDurationPicker: View, Equatable {
    let title: String
    @AppStorage("backgroundMinutes") private var minutes = 0

    static func == (a: Self, b: Self) -> Bool { a.title == b.title }

    var body: some View {
        Picker(title, selection: $minutes) {
            ForEach(BackgroundDuration.choices, id: \.self) { Text(BackgroundDuration.title($0)).tag($0) }
        }
    }
}
