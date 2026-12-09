import AppKit
import RadiacodeKit
import SwiftUI

/// The language of the interface, chosen in Settings. English unless the user picks French.
enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en", french = "fr"

    static let key = "language"
    var id: Self { self }

    /// The language's own name, never translated.
    var title: String {
        switch self {
        case .english: "English"
        case .french: "Français"
        }
    }

    /// The language this launch runs in.
    static let current = AppLanguage(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .english

    /// Tells the system which translation to load. Called before anything is drawn; a later change needs a relaunch.
    static func apply() {
        UserDefaults.standard.set([current.rawValue], forKey: "AppleLanguages")
    }

    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

/// Radiactive › Settings (⌘,): the durable choices, by theme. Every control here writes the same preference as
/// its counterpart in the window or the menu bar, so the two always agree.
struct SettingsView: View {
    @Bindable var model: AppModel
    @AppStorage("settingsTab") private var tab = Tab.general

    enum Tab: String {
        case general, appearance, spectrum, measurement
    }

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings()
                .tabItem { Label("Général", systemImage: "gearshape") }
                .tag(Tab.general)
            AppearanceSettings()
                .tabItem { Label("Apparence", systemImage: "paintpalette") }
                .tag(Tab.appearance)
            SpectrumSettings(model: model)
                .tabItem { Label("Spectre", systemImage: "waveform.path.ecg") }
                .tag(Tab.spectrum)
            MeasurementSettings(model: model)
                .tabItem { Label("Mesure", systemImage: "gauge.with.dots.needle.33percent") }
                .tag(Tab.measurement)
        }
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct GeneralSettings: View {
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english
    @AppStorage("showStartupNotice") private var showStartupNotice = true
    @AppStorage(Sounds.chimeKey) private var chime = false

    var body: some View {
        Form {
            Section {
                Picker("Langue", selection: $language) {
                    ForEach(AppLanguage.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                if language != AppLanguage.current {
                    LabeledContent {
                        Button("Relancer maintenant") {
                            UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
                            AppLanguage.relaunch()
                        }
                    } label: {
                        Text("Le changement de langue prend effet au prochain lancement.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Toggle("Rappeler les conseils de branchement au démarrage", isOn: $showStartupNotice)
            }
            Section {
                Toggle("Signal quand une source devient probable", isOn: $chime)
            } header: {
                Text("Sons")
            } footer: {
                Text("Le signal retentit une fois par source, pour le spectre cumulé de la mesure en cours.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct AppearanceSettings: View {
    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system
    @AppStorage(PlotTheme.key) private var theme = PlotTheme.instrument
    @AppStorage("showGrid") private var showGrid = true
    @AppStorage("showPeaks") private var showPeaks = true

    var body: some View {
        Form {
            Section {
                Picker("Apparence", selection: $appearance) {
                    ForEach(AppAppearance.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("« Système » suit le réglage clair ou sombre de macOS.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Thème du spectre") {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(PlotTheme.allCases) { option in
                        Button { theme = option } label: {
                            VStack(spacing: 6) {
                                PlotThemeSwatch(theme: option, isSelected: option == theme)
                                Text(option.title)
                                    .font(.caption)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .foregroundStyle(option == theme ? .primary : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(option.detail)
                        .accessibilityLabel(option.title)
                        .accessibilityAddTraits(option == theme ? .isSelected : [])
                    }
                }
                Text(theme.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Grille", isOn: $showGrid)
                Toggle("Marqueurs des pics", isOn: $showPeaks)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct SpectrumSettings: View {
    @Bindable var model: AppModel
    @AppStorage("spectrumStyle") private var style = SpectrumStyle.area
    @AppStorage("spectrumScale") private var scale = SpectrumScale.logarithmic
    @AppStorage("smoothingLevel") private var smoothing = SmoothingLevel.none
    @AppStorage("continuumMode") private var continuumMode = ContinuumMode.hidden
    @AppStorage("showSpectrogram") private var showSpectrogram = true
    @AppStorage("spectrogramContinuous") private var spectrogramContinuous = false
    @AppStorage("spectrogramSecondsPerRow") private var secondsPerRow = 2

    var body: some View {
        Form {
            Section("Tracé") {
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
                Picker("Continuum (SNIP)", selection: $continuumMode) {
                    ForEach(ContinuumMode.allCases) { Text($0.title).tag($0) }
                }
            }
            Section {
                Picker("Fenêtre du spectre récent", selection: $model.recentWindow) {
                    ForEach(RecentWindow.choices, id: \.self) { Text(RecentWindow.title($0)).tag($0) }
                }
            } footer: {
                Text("Plus la fenêtre est courte, plus le spectre récent réagit vite, mais moins il contient de coups : l'identification y varie d'une seconde à l'autre.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section("Spectrogramme") {
                Toggle("Afficher en mode Analyse", isOn: $showSpectrogram)
                Picker("Rendu", selection: $spectrogramContinuous) {
                    Text("Points").tag(false)
                    Text("Continu").tag(true)
                }
                Picker("Durée d'une ligne", selection: $secondsPerRow) {
                    ForEach([1, 2, 5, 10], id: \.self) { Text("\($0) s").tag($0) }
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct MeasurementSettings: View {
    @AppStorage("stabilityLevel") private var stabilityLevel = BackgroundStability.Level.standard
    @Bindable var model: AppModel
    @AppStorage("historyMinutes") private var historyMinutes = 10
    @AppStorage("historyMetric") private var historyMetric = HistoryMetric.doseRate

    var body: some View {
        Form {
            Section {
                Picker("Seuil de détection des pics", selection: $model.peakThreshold) {
                    ForEach(PeakThreshold.choices, id: \.self) { Text(PeakThreshold.title($0)).tag($0) }
                }
            } footer: {
                Text("À 3 σ, des pics plus faibles apparaissent, mais aussi davantage de faux pics dus au hasard.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                BackgroundDurationPicker(title: String(localized: "Durée du bruit de fond")).equatable()
                Picker("Exigence de stabilité", selection: $stabilityLevel) {
                    Text("Rapide · à 10 % près, 5 min au moins").tag(BackgroundStability.Level.fast)
                    Text("Standard · à 5 % près, 10 min au moins").tag(BackgroundStability.Level.standard)
                    Text("Précise · à 2,5 % près, 30 min au moins").tag(BackgroundStability.Level.precise)
                }
            } footer: {
                Text("Durée proposée pour la mesure guidée du bruit de fond. « Jusqu'à stabilité » s'arrête quand la forme du spectre ne bouge plus : environ 6 min en rapide, 25 min en standard et 1 h 35 en précis dans un fond naturel. Rapide suffit pour un échantillon nettement actif ; préférez Précise pour chercher une trace.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section("Historique du débit") {
                Picker("Grandeur", selection: $historyMetric) {
                    ForEach(HistoryMetric.allCases) { Text($0.title).tag($0) }
                }
                Picker("Durée affichée", selection: $historyMinutes) {
                    ForEach(HistoryDuration.choices, id: \.self) { Text(HistoryDuration.title($0)).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Shown at launch: the two things that most often keep the device from working.
struct StartupNotice: View {
    @AppStorage("showStartupNotice") private var showStartupNotice = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Avant de commencer").font(.title2.bold())
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Déconnectez le Bluetooth").fontWeight(.semibold)
                    Text("Si le Radiacode est appairé à un téléphone, fermez l'app du téléphone ou coupez son Bluetooth. Sinon les deux se partagent les mesures et chacun n'en reçoit qu'une partie.")
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "antenna.radiowaves.left.and.right.slash").foregroundStyle(Color.accentColor)
            }
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Utilisez un câble de données").fontWeight(.semibold)
                    Text("Le câble USB doit transférer des données. Beaucoup de câbles USB-C ne font que recharger : l'appareil se charge mais n'est jamais détecté.")
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "cable.connector").foregroundStyle(Color.accentColor)
            }
            HStack {
                Toggle("Ne plus afficher", isOn: Binding(get: { !showStartupNotice }, set: { showStartupNotice = !$0 }))
                Spacer()
                Button("Compris") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 460)
    }
}
