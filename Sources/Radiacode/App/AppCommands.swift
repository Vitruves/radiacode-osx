import RadiacodeKit
import SwiftUI

/// The menu bar: every setting and action of the app, including those the simple workspace does not show.
struct AppCommands: Commands {
    @Bindable var model: AppModel
    @AppStorage("spectrumStyle") private var style = SpectrumStyle.area
    @AppStorage("spectrumScale") private var scale = SpectrumScale.logarithmic
    @AppStorage("smoothingLevel") private var smoothing = SmoothingLevel.none
    @AppStorage("continuumMode") private var continuumMode = ContinuumMode.hidden
    @AppStorage("showPeaks") private var showPeaks = true
    @AppStorage("showSpectrogram") private var showSpectrogram = true
    @AppStorage("spectrogramContinuous") private var spectrogramContinuous = false
    @AppStorage(PlotTheme.key) private var theme = PlotTheme.instrument
    @AppStorage("showGrid") private var showGrid = true
    @AppStorage("showInspector") private var showInspector = true
    @AppStorage("showHistory") private var showHistory = true
    @AppStorage("showBackground") private var showBackground = true

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Picker("Mode", selection: $model.workspace) {
                Text("Mesure").tag(AppModel.Workspace.measure).keyboardShortcut("1")
                Text("Analyse").tag(AppModel.Workspace.analysis).keyboardShortcut("2")
                Text("Détection").tag(AppModel.Workspace.detection).keyboardShortcut("3")
                Text("Nucléides").tag(AppModel.Workspace.nuclides).keyboardShortcut("4")
            }
            .pickerStyle(.inline)
            Divider()
            Picker("Thème du spectre", selection: $theme) {
                ForEach(PlotTheme.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Grille", isOn: $showGrid).keyboardShortcut("g")
            Toggle("Marqueurs des pics", isOn: $showPeaks)
            Divider()
            Toggle("Panneau latéral", isOn: $showInspector).keyboardShortcut("i", modifiers: [.command, .option])
            Toggle("Historique du débit", isOn: $showHistory)
            Toggle("Spectrogramme", isOn: $showSpectrogram)
            Picker("Rendu du spectrogramme", selection: $spectrogramContinuous) {
                Text("Points").tag(false)
                Text("Continu").tag(true)
            }
            Divider()
        }

        CommandMenu("Spectre") {
            Picker("Spectre affiché", selection: $model.spectrumMode) {
                Text("Cumulé").tag(AppModel.SpectrumMode.accumulated)
                Text("Récent").tag(AppModel.SpectrumMode.recent)
            }
            .pickerStyle(.inline)
            Picker("Fenêtre du spectre récent", selection: $model.recentWindow) {
                ForEach(RecentWindow.choices, id: \.self) { Text(RecentWindow.title($0)).tag($0) }
            }
            Divider()
            Picker("Style", selection: $style) {
                ForEach(SpectrumStyle.allCases) { Text($0.title).tag($0) }
            }
            Picker("Échelle verticale", selection: $scale) {
                Text("Linéaire").tag(SpectrumScale.linear)
                Text("Racine carrée").tag(SpectrumScale.squareRoot)
                Text("Logarithmique").tag(SpectrumScale.logarithmic)
            }
            Picker("Lissage", selection: $smoothing) {
                ForEach(SmoothingLevel.allCases) { Text($0.title).tag($0) }
            }
            Divider()
            Button("Exporter en CSV…") { model.exportSpectrum() }
                .keyboardShortcut("e")
                .disabled(!model.hasSpectrum)
            Button("Réinitialiser le spectre…") { model.pendingAction = .resetSpectrum }
                .keyboardShortcut("r")
                .disabled(!model.isConnected)
        }

        CommandMenu("Analyse") {
            Picker("Seuil de détection des pics", selection: $model.peakThreshold) {
                ForEach(PeakThreshold.choices, id: \.self) { Text(PeakThreshold.title($0)).tag($0) }
            }
            Picker("Continuum (SNIP)", selection: $continuumMode) {
                ForEach(ContinuumMode.allCases) { Text($0.title).tag($0) }
            }
            Divider()
            Button("Corriger l'étalonnage sur les raies identifiées") { model.refineCalibration() }
                .disabled(!model.hasSpectrum)
            Button("Revenir à l'étalonnage de l'appareil") { model.clearCalibrationCorrection() }
                .disabled(!model.hasCalibrationCorrection)
            Divider()
            Picker("Nucléide cherché en détection fine", selection: $model.detectionSourceID) {
                ForEach(GammaLibrary.sources) { Text("\($0.id) · \($0.name)").tag($0.id) }
            }
            Button("Ouvrir la détection fine") { model.workspace = .detection }
            Divider()
            OpenWindowButton(title: String(localized: "Nucléides dans une fenêtre à part"), id: "nuclides")
                .keyboardShortcut("d")
            Button("Masquer toutes les raies de référence") { model.referenceSources.removeAll() }
                .disabled(model.referenceSources.isEmpty)
        }

        CommandMenu("Bruit de fond") {
            Menu("Mesurer le bruit de fond") {
                ForEach(BackgroundDuration.choices, id: \.self) { minutes in
                    Button("\(BackgroundDuration.title(minutes))…") { model.pendingAction = .acquireBackground(minutes: minutes) }
                }
            }
            .disabled(!model.isConnected)
            Button("Utiliser le spectre actuel comme fond…") { model.pendingAction = .recordBackground }
                .keyboardShortcut("b", modifiers: [.command, .option])
                .disabled(!model.hasSpectrum)
            Button("Mesurer un échantillon…") { model.pendingAction = .measureSample }
                .disabled(!model.isConnected || model.background == nil)
            Divider()
            Toggle("Soustraire le bruit de fond", isOn: $model.subtractBackground)
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .disabled(model.background == nil)
            Toggle("Superposer la courbe de fond", isOn: $showBackground)
                .disabled(model.background == nil || model.subtractBackground)
            Divider()
            Button("Supprimer le bruit de fond…") { model.pendingAction = .clearBackground }
                .disabled(model.background == nil)
        }

        CommandMenu("Appareil") {
            OpenWindowButton(title: String(localized: "Informations et réglages…"), id: "device")
                .keyboardShortcut("i", modifiers: [.command, .shift])
            Divider()
            Button("Réinitialiser le spectre…") { model.pendingAction = .resetSpectrum }
                .disabled(!model.isConnected)
            Button("Réinitialiser la dose cumulée…") { model.pendingAction = .resetDose }
                .disabled(!model.isConnected)
            Divider()
            Button("Effacer le spectrogramme") { model.clearSpectrogram() }
        }

        CommandGroup(replacing: .help) {
            OpenWindowButton(title: String(localized: "Aide de Radiacode"), id: "help")
                .keyboardShortcut("?")
        }
    }
}

private struct OpenWindowButton: View {
    let title: String
    let id: String
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(title) { openWindow(id: id) }
    }
}
