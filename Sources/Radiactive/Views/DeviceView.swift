import RadiacodeKit
import SwiftUI

/// Identity, state, settings and event log of the connected Radiacode. Shown in a tab or a window; it only
/// depends on a `DeviceController`. Setting changes are written to the device at once and read back.
struct DeviceView: View {
    let controller: DeviceController

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if controller.isConnected {
                Form {
                    if let error = controller.lastError {
                        Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                    }
                    IdentitySection(controller: controller)
                    StateSection(controller: controller)
                    SettingsSection(controller: controller)
                    AlarmSection(controller: controller)
                    EventSection(controller: controller)
                    CalibrationSection(controller: controller)
                }
                .id(controller.sessionID)
                .formStyle(.grouped)
            } else {
                ContentUnavailableView(
                    "Radiacode non connecté",
                    systemImage: "cable.connector",
                    description: Text("Branchez l'appareil en USB avec un câble de données.")
                )
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Appareil").font(.headline)
            if controller.isBusy { ProgressView().controlSize(.small) }
            Spacer()
            Button("Faire sonner", systemImage: "bell") { controller.playSignal() }
                .help("Fait vibrer l'appareil et joue son signal de localisation.")
            Button("Actualiser", systemImage: "arrow.clockwise") { controller.refresh() }
                .help("Relit les informations et les réglages de l'appareil.")
        }
        .disabled(!controller.isConnected)
        .padding(10)
    }
}

// MARK: - Identity and state

private struct IdentitySection: View {
    let controller: DeviceController

    var body: some View {
        Section("Identité") {
            LabeledContent("Numéro de série", value: controller.info?.serialNumber ?? "—")
            LabeledContent("Firmware", value: version(controller.versions?.firmware) ?? controller.info?.firmware ?? "—")
            LabeledContent("Chargeur d'amorçage", value: version(controller.versions?.bootLoader) ?? "—")
            LabeledContent("Identifiant matériel") {
                Text(controller.hardwareSerial ?? "—").textSelection(.enabled).monospaced()
            }
        }
    }

    private func version(_ version: DeviceVersions.Version?) -> String? {
        version.map { $0.date.isEmpty ? $0.number : "\($0.number) (\($0.date))" }
    }
}

private struct StateSection: View {
    let controller: DeviceController

    var body: some View {
        Section("État") {
            LabeledContent("Batterie", value: controller.status.map { "\(number($0.batteryLevel, 0)) %" } ?? "—")
            LabeledContent("Température", value: (controller.status?.temperature ?? controller.diagnostics?.temperature)
                .map { "\(number($0, 1)) °C" } ?? "—")
            LabeledContent("Tension du détecteur", value: controller.diagnostics?.biasVoltage.map { "\(number($0, 2)) V" } ?? "—")
            LabeledContent("Dose cumulée", value: controller.status.map { "\(number($0.dose, 3)) µSv" } ?? "—")
            if let entry = controller.lastDoseRateEntry {
                LabeledContent("Dernier débit archivé", value: "\(number(entry.doseRate, 3)) µSv/h · \(number(entry.countRate, 1)) cps")
            }
            if let spectrum = controller.accumulatedSpectrum {
                LabeledContent("Spectre depuis la mise sous tension") {
                    Text("\(spectrum.total.formatted()) coups en \(duration(spectrum.duration)) · \(number(spectrum.countRate, 1)) cps")
                }
            }
        }
    }
}

// MARK: - Settings

private struct SettingsSection: View {
    let controller: DeviceController

    private var settings: DeviceSettings { controller.settings ?? DeviceSettings() }

    var body: some View {
        Section {
            Toggle("Son", isOn: binding(settings.soundEnabled) { controller.setSoundEnabled($0) })
                .disabled(settings.soundEnabled == nil)
            Toggle("Vibreur", isOn: binding(settings.vibrationEnabled) { controller.setVibrationEnabled($0) })
                .disabled(settings.vibrationEnabled == nil)
            if let level = settings.displayBrightness {
                Stepper(value: Binding(get: { level }, set: { controller.setDisplayBrightness($0) }), in: 0...9) {
                    LabeledContent("Luminosité de l'écran", value: "\(level) / 9")
                }
            }
            if let current = settings.displayOffTime {
                Picker("Extinction de l'écran", selection: Binding(get: { current }, set: { index in
                    if let time = DisplayOffTime(rawValue: UInt32(index)) { controller.setDisplayOffTime(time) }
                })) {
                    ForEach(DisplayOffTime.allCases, id: \.self) { Text(offTimeLabel(Int($0.rawValue))).tag(Int($0.rawValue)) }
                    if DisplayOffTime(rawValue: UInt32(current)) == nil {
                        Text(offTimeLabel(current)).tag(current)
                    }
                }
            }
            if let direction = settings.displayDirection {
                Picker("Orientation de l'écran", selection: Binding(get: { direction }, set: { controller.setDisplayDirection($0) })) {
                    Text("Automatique").tag(DisplayDirection.automatic)
                    Text("Droite").tag(DisplayDirection.right)
                    Text("Gauche").tag(DisplayDirection.left)
                }
            }
            if let units = settings.units {
                Picker("Unité de dose", selection: Binding(get: { units.doseInSieverts }, set: {
                    controller.setDisplayUnits(DisplayUnits(doseInSieverts: $0, countsPerMinute: units.countsPerMinute))
                })) {
                    Text("Sievert (Sv)").tag(true)
                    Text("Röntgen (R)").tag(false)
                }
                Picker("Unité de comptage", selection: Binding(get: { units.countsPerMinute }, set: {
                    controller.setDisplayUnits(DisplayUnits(doseInSieverts: units.doseInSieverts, countsPerMinute: $0))
                })) {
                    Text("Coups par seconde (cps)").tag(false)
                    Text("Coups par minute (cpm)").tag(true)
                }
            }
            if let triggers = settings.soundTriggers {
                DisclosureGroup("Ce que signale le son") {
                    TriggerToggles(triggers: triggers, includesClicks: true) { controller.setSoundTriggers($0) }
                }
            }
            if let triggers = settings.vibrationTriggers {
                DisclosureGroup("Ce que signale le vibreur") {
                    TriggerToggles(triggers: triggers, includesClicks: false) { controller.setVibrationTriggers($0) }
                }
            }
        } header: {
            Text("Réglages de l'appareil")
        } footer: {
            Text("Chaque changement est écrit aussitôt dans l'appareil. Il ne touche ni aux mesures, ni au spectre, ni à l'étalonnage.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func binding(_ value: Bool?, set: @escaping (Bool) -> Void) -> Binding<Bool> {
        Binding(get: { value ?? false }, set: set)
    }

    private func offTimeLabel(_ index: Int) -> String {
        let labels = controller.displayOffTimeLabels
        if labels.indices.contains(index) { return labels[index] }
        if let time = DisplayOffTime(rawValue: UInt32(index)) { return "\(time.seconds) s" }
        return String(localized: "Réglage \(index)")
    }
}

/// One toggle per alert the reference library names; other bits of `triggers` are written back unchanged.
private struct TriggerToggles: View {
    let triggers: AlertTriggers
    let includesClicks: Bool
    let onChange: (AlertTriggers) -> Void

    var body: some View {
        toggle("Boutons", .buttons)
        if includesClicks { toggle("Chaque particule détectée", .clicks) }
        toggle("Débit de dose, alarme 1", .doseRateAlarm1)
        toggle("Débit de dose, alarme 2", .doseRateAlarm2)
        toggle("Débit de dose hors échelle", .doseRateOutOfScale)
        toggle("Dose cumulée, alarme 1", .doseAlarm1)
        toggle("Dose cumulée, alarme 2", .doseAlarm2)
        toggle("Dose cumulée hors échelle", .doseOutOfScale)
    }

    private func toggle(_ title: LocalizedStringKey, _ flag: AlertTriggers) -> some View {
        Toggle(title, isOn: Binding(get: { triggers.contains(flag) }, set: { isOn in
            var updated = triggers
            if isOn { updated.insert(flag) } else { updated.remove(flag) }
            onChange(updated)
        }))
    }
}

// MARK: - Alarms

private struct AlarmSection: View {
    let controller: DeviceController
    @State private var draft: AlarmLimits?

    var body: some View {
        if let limits = controller.alarmLimits {
            let edited = draft ?? limits
            let ranges = controller.alarmRanges
            let isValid = ranges?.contains(edited) ?? true
            Section {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                    GridRow {
                        Text("")
                        Text("Niveau 1").foregroundStyle(.secondary)
                        Text("Niveau 2").foregroundStyle(.secondary)
                        Text("Plage acceptée").foregroundStyle(.secondary)
                    }
                    row("Comptage (cps)", \.countRate1, \.countRate2, scale: 1, range: ranges?.countRate, edited)
                    row("Débit de dose (µSv/h)", \.doseRate1, \.doseRate2, scale: 1, range: ranges?.doseRate, edited)
                    row("Dose cumulée (mSv)", \.dose1, \.dose2, scale: 1000, range: ranges?.dose, edited)
                }
                HStack {
                    if !isValid {
                        Label("Valeur hors de la plage acceptée par l'appareil", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                    Spacer()
                    Button("Annuler") { draft = nil }
                    Button("Appliquer les seuils") {
                        controller.setAlarmLimits(edited)
                        draft = nil
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isValid)
                }
                .disabled(draft == nil || draft == limits)
            } header: {
                Text("Seuils d'alarme")
            } footer: {
                Text("L'appareil convertit avec 1 µSv = 100 µR, quelle que soit l'unité affichée. Les alarmes déclenchent le son et le vibreur selon les choix « Ce que signale le son » et « Ce que signale le vibreur » ci-dessus.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// `scale` divides the stored µSv for display (mSv for doses, which reach several sieverts).
    private func row(_ title: LocalizedStringKey, _ level1: WritableKeyPath<AlarmLimits, Double>,
                     _ level2: WritableKeyPath<AlarmLimits, Double>, scale: Double, range: ClosedRange<Double>?,
                     _ edited: AlarmLimits) -> some View {
        GridRow {
            Text(title)
            field(level1, scale: scale, edited)
            field(level2, scale: scale, edited)
            Text(range.map { "\(limit($0.lowerBound / scale)) – \(limit($0.upperBound / scale))" } ?? "—")
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    private func limit(_ value: Double) -> String {
        value.formatted(.number.precision(.significantDigits(1...6)))
    }

    private func field(_ path: WritableKeyPath<AlarmLimits, Double>, scale: Double, _ edited: AlarmLimits) -> some View {
        TextField("", value: Binding(get: { edited[keyPath: path] / scale }, set: { value in
            var updated = edited
            updated[keyPath: path] = max(0, value) * scale
            draft = updated
        }), format: .number.precision(.fractionLength(0...3)))
        .labelsHidden()
        .textFieldStyle(.roundedBorder)
        .multilineTextAlignment(.trailing)
        .frame(width: 110)
    }
}

// MARK: - Events

private struct EventSection: View {
    let controller: DeviceController

    var body: some View {
        Section {
            if controller.events.isEmpty {
                Text("Aucun événement reçu depuis l'ouverture de l'app.").foregroundStyle(.secondary)
            } else {
                ForEach(controller.events.prefix(200)) { logged in
                    HStack(alignment: .firstTextBaseline) {
                        Text(logged.received, format: .dateTime.hour().minute().second())
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text(eventTitle(logged.event))
                        Spacer()
                        if let rate = logged.event.doseRate {
                            Text("\(number(rate, 3)) µSv/h").monospacedDigit().foregroundStyle(.secondary)
                        } else if let rate = logged.event.countRate {
                            Text("\(number(rate, 1)) cps").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } header: {
            HStack {
                Text("Journal des événements")
                Spacer()
                Button("Effacer") { controller.clearEvents() }
                    .buttonStyle(.borderless)
                    .disabled(controller.events.isEmpty)
            }
        } footer: {
            Text("Heure de réception par l'app : l'horodatage interne de l'appareil n'est pas fiable.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func eventTitle(_ event: DeviceEvent) -> String {
        switch event.kind {
        case .powerOff: String(localized: "Extinction")
        case .powerOn: String(localized: "Mise sous tension")
        case .lowBatteryShutdown: String(localized: "Extinction : batterie faible")
        case .deviceParametersChanged: String(localized: "Réglages modifiés")
        case .doseReset: String(localized: "Dose remise à zéro")
        case .userEvent: String(localized: "Événement utilisateur")
        case .batteryEmptyAlarm: String(localized: "Alarme : batterie vide")
        case .chargeStart: String(localized: "Début de charge")
        case .chargeStop: String(localized: "Fin de charge")
        case .doseRateAlarm1: String(localized: "Alarme de débit de dose, niveau 1")
        case .doseRateAlarm2: String(localized: "Alarme de débit de dose, niveau 2")
        case .doseRateOffScale: String(localized: "Débit de dose hors échelle")
        case .doseAlarm1: String(localized: "Alarme de dose cumulée, niveau 1")
        case .doseAlarm2: String(localized: "Alarme de dose cumulée, niveau 2")
        case .doseOffScale: String(localized: "Dose cumulée hors échelle")
        case .temperatureTooLow: String(localized: "Température trop basse")
        case .temperatureTooHigh: String(localized: "Température trop élevée")
        case .textMessage: String(localized: "Message texte")
        case .memorySnapshot: String(localized: "Instantané mémoire")
        case .spectrumReset: String(localized: "Spectre remis à zéro")
        case .countRateAlarm1: String(localized: "Alarme de comptage, niveau 1")
        case .countRateAlarm2: String(localized: "Alarme de comptage, niveau 2")
        case .countRateOffScale: String(localized: "Comptage hors échelle")
        case nil: String(localized: "Événement \(Int(event.code))")
        }
    }
}

// MARK: - Calibration and configuration

private struct CalibrationSection: View {
    let controller: DeviceController

    var body: some View {
        Section("Étalonnage en énergie") {
            if let calibration = controller.calibration {
                LabeledContent("E (keV)", value: "a0 + a1·c + a2·c²")
                LabeledContent("a0", value: number(calibration.a0, 4))
                LabeledContent("a1", value: number(calibration.a1, 5))
                LabeledContent("a2", value: calibration.a2.formatted(.number.notation(.scientific).precision(.significantDigits(4))))
                let last = (controller.accumulatedSpectrum?.counts.count ?? 1024) - 1
                LabeledContent("Canaux 0 à \(last)",
                               value: "\(number(calibration.energy(ofChannel: 0), 0)) – \(number(calibration.energy(ofChannel: last), 0)) keV")
            }
            if let configuration = controller.configuration {
                DisclosureGroup("Fichier de configuration de l'appareil") {
                    ScrollView {
                        Text(configuration)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 280)
                }
            }
        }
    }
}

// MARK: - Formatting

private func number(_ value: Double, _ digits: Int) -> String {
    value.formatted(.number.precision(.fractionLength(digits)))
}

private func duration(_ seconds: TimeInterval) -> String {
    Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
}
