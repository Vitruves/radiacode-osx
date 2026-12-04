import RadiacodeKit
import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel
    @AppStorage("showBackground") private var showBackground = true
    @AppStorage("showInspector") private var showInspector = true
    @AppStorage("showHistory") private var showHistory = true
    @State private var zoom: ClosedRange<Double>?
    @State private var selectedPeak: Peak.ID?
    @Environment(\.openWindow) private var openWindow

    /// The essentials: live readings, the spectrum, and what was recognised.
    private var measure: some View {
        VStack(spacing: 0) {
            LiveReadingsBar(model: model)
                .padding([.horizontal, .top], 16)
                .padding(.bottom, 12)
            Divider()
            SpectrumSection(model: model, mode: .simple, selectedPeak: $selectedPeak, zoom: $zoom, showBackground: showBackground)
                .padding(16)
            Divider()
            IdentifiedStrip(model: model)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
    }

    // A plain HStack rather than `.inspector`: with a toolbar, `.inspector` lays the content out
    // taller than the window (measured on macOS 26), clipping it at the top and bottom.
    private var analysis: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                SpectrumSection(model: model, mode: .advanced, selectedPeak: $selectedPeak, zoom: $zoom, showBackground: showBackground)
                    .padding(16)
                if showHistory {
                    Divider()
                    HistorySection(model: model)
                        .frame(height: 170)
                        .padding(16)
                }
            }
            if showInspector {
                Divider()
                InspectorView(model: model, selectedPeak: $selectedPeak, showBackground: $showBackground) { showInspector = false }
                    .frame(width: 360)
                    .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showInspector)
    }

    private var detection: some View {
        HStack(spacing: 0) {
            SpectrumSection(model: model, mode: .detection, selectedPeak: $selectedPeak, zoom: $zoom, showBackground: showBackground)
                .padding(16)
            if showInspector {
                Divider()
                DetectionPanel(model: model)
                    .frame(width: 420)
                    .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showInspector)
    }

    @State private var showsStartupNotice = UserDefaults.standard.object(forKey: "showStartupNotice") as? Bool ?? true

    var body: some View {
        VStack(spacing: 0) {
            StatusStrip(model: model)
            Divider()
            switch model.workspace {
            case .measure: measure
            case .analysis: analysis
            case .detection: detection
            case .nuclides: NuclideView(model: model) { openWindow(id: "nuclides") }
            }
        }
        .toolbar { toolbar }
        .modifier(AppAppearanceSync())
        .sheet(isPresented: $showsStartupNotice) { StartupNotice() }
        .confirmationDialog(
            Text(model.pendingAction.map(model.title(for:)) ?? ""),
            isPresented: Binding(get: { model.pendingAction != nil }, set: { if !$0 { model.pendingAction = nil } }),
            titleVisibility: .visible,
            presenting: model.pendingAction
        ) { action in
            switch action {
            case .resetSpectrum:
                Button("Réinitialiser", role: .destructive) { model.resetSpectrum() }
            case .resetDose:
                Button("Réinitialiser la dose", role: .destructive) { model.resetDose() }
            case .recordBackground:
                Button("Enregistrer et mesurer un échantillon") { model.recordBackground(thenMeasureSample: true) }
                Button("Enregistrer seulement") { model.recordBackground(thenMeasureSample: false) }
            case .clearBackground:
                Button("Supprimer", role: .destructive) { model.clearBackground() }
            case .acquireBackground(let minutes):
                Button("Lancer la mesure") { model.startBackgroundAcquisition(minutes: minutes) }
            case .measureSample:
                Button("Mesurer l'échantillon") { model.startSampleMeasurement() }
                Button("Plus tard", role: .cancel) {}
            }
        } message: { action in
            Text(model.message(for: action))
        }
        .alert(
            "Opération impossible",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onChange(of: selectedPeak) {
            // Bring a peak picked in the list back into view.
            guard let zoom, let peak = model.analysis.peaks.first(where: { $0.id == selectedPeak }) else { return }
            if !zoom.contains(peak.energy) { self.zoom = nil }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Mode", selection: $model.workspace) {
                ForEach(AppModel.Workspace.allCases) { Text($0.title).tag($0).help($0.help) }
            }
            .pickerStyle(.segmented)
            .help("Mesure : l'essentiel. Analyse : tous les réglages. Détection : recherche fine. Nucléides : chaînes de désintégration.")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Menu("Mesurer le bruit de fond") {
                    ForEach(BackgroundDuration.choices, id: \.self) { minutes in
                        Button("\(BackgroundDuration.title(minutes))…") { model.pendingAction = .acquireBackground(minutes: minutes) }
                    }
                }
                .disabled(!model.isConnected)
                Button("Utiliser le spectre actuel comme fond…") { model.pendingAction = .recordBackground }
                    .disabled(!model.hasSpectrum)
                Divider()
                Toggle("Soustraire le bruit de fond", isOn: $model.subtractBackground)
                    .disabled(model.background == nil)
                Toggle("Superposer la courbe de fond", isOn: $showBackground)
                    .disabled(model.background == nil || model.subtractBackground)
            } label: {
                Label("Bruit de fond", systemImage: model.subtractBackground ? "minus.forwardslash.plus" : "square.stack.3d.down.right")
            }
            .help("Bruit de fond : mesure, soustraction, superposition")

            Button { zoom = nil } label: {
                Label("Tout afficher", systemImage: "arrow.up.left.and.arrow.down.right")
            }
            .keyboardShortcut("0")
            .disabled(zoom == nil)
            .help("Annuler le zoom (⌘0, ou double-clic sur le spectre)")

            Menu {
                Button("Réinitialiser le spectre…") { model.pendingAction = .resetSpectrum }
                Button("Réinitialiser la dose cumulée…") { model.pendingAction = .resetDose }
            } label: {
                Label("Réinitialiser", systemImage: "arrow.counterclockwise")
            }
            .disabled(!model.isConnected)
            .help("Remettre à zéro le spectre ou la dose de l'appareil")

            Button { model.exportSpectrum() } label: {
                Label("Exporter", systemImage: "square.and.arrow.up")
            }
            .disabled(!model.hasSpectrum)
            .help("Exporter le spectre affiché en CSV (⌘E)")

            // Both stay in every mode, disabled where they do nothing: items that came and went with the mode
            // shifted the whole group sideways at each switch.
            Toggle(isOn: $showHistory) {
                Label("Historique", systemImage: "chart.xyaxis.line")
            }
            .disabled(model.workspace != .analysis)
            .help("Afficher l'historique du débit (mode Analyse)")

            Toggle(isOn: $showInspector) {
                Label("Panneau latéral", systemImage: "sidebar.right")
            }
            .disabled(model.workspace != .analysis && model.workspace != .detection)
            .help("Replier ou déplier le panneau de droite (⌥⌘I, modes Analyse et Détection)")
        }
    }
}

/// One thin line, always visible: the link to the device and the live readings.
private struct StatusStrip: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 14) {
            switch model.connection {
            case .connected(let info):
                Label {
                    Text(info.serialNumber)
                } icon: {
                    Circle().fill(.green).frame(width: 8, height: 8)
                }
                Text("firmware \(info.firmware)").foregroundStyle(.secondary)
            case .searching(let message):
                ProgressView().controlSize(.small)
                Text(message).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if let reading = model.reading {
                Text("\(Format.significant(reading.doseRate)) µSv/h").fontWeight(.semibold)
                Text("\(Format.number(reading.countRate, digits: 1)) cps").foregroundStyle(.secondary)
            }
            if let status = model.status {
                Text("\(Format.number(status.temperature, digits: 0)) °C").foregroundStyle(.secondary)
                Text("batterie \(Format.number(status.batteryLevel, digits: 0)) %").foregroundStyle(.secondary)
            }
            if let spectrum = model.spectrum {
                Text("spectre \(Format.clock(spectrum.duration))").foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .monospacedDigit()
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(.bar)
    }
}

/// The recognised sources in one row, for the simple workspace.
private struct IdentifiedStrip: View {
    let model: AppModel

    var body: some View {
        // The everyday view leaves out the matches graded improbable; the Analysis panel lists them.
        let shown = model.analysis.isotopes.filter { $0.confidence > .improbable }
        HStack(spacing: 10) {
            Text("Sources reconnues").font(.headline)
            if model.spectrumMode == .recent {
                RecentBadge(window: model.recentWindow)
            }
            if shown.isEmpty {
                Text(model.displayedSpectrum == nil ? "en attente du spectre" : "aucune pour l'instant : laissez la mesure s'accumuler")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            ForEach(shown.prefix(5)) { match in
                let color = model.color(for: match.id)
                Button { model.showNuclide(match.id) } label: {
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 3).fill(match.isProbable ? color : .secondary).frame(width: 10, height: 10)
                        Text(match.id).fontWeight(.semibold)
                        Text(match.confidence.title.lowercased()).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(match.source.name). \(match.source.detail). Cliquez pour voir la chaîne de désintégration.")
                .accessibilityLabel("\(match.id), \(match.confidence.title)")
            }
            Spacer(minLength: 0)
            Button("Analyse détaillée") { model.workspace = .analysis }
                .buttonStyle(.link)
        }
        // As tall as a row of chips even when there is none, so the spectrum above keeps its height
        // when sources come and go (every second or so with the recent spectrum).
        .frame(minHeight: 28)
    }
}

/// Reads the history in its own view: it changes every second, and the window's toolbar must not be rebuilt
/// at that pace, or the menu the user has open closes.
private struct HistorySection: View {
    let model: AppModel

    var body: some View {
        RateHistoryView(samples: model.history)
    }
}
