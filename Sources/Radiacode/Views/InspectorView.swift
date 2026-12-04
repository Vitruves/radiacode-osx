import RadiacodeKit
import SwiftUI

/// Side panel: analysis, targeted detection, line library, background and device details.
struct InspectorView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case analysis, library, background
        var id: Self { self }

        var title: String {
            switch self {
            case .analysis: String(localized: "Analyse")
            case .library: String(localized: "Raies")
            case .background: String(localized: "Fond")
            }
        }
    }

    @Bindable var model: AppModel
    @Binding var selectedPeak: Peak.ID?
    @Binding var showBackground: Bool
    var onCollapse: () -> Void = {}
    @AppStorage("inspectorTab") private var tab = Tab.analysis

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Picker("Panneau", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Button("Replier le panneau", systemImage: "chevron.right.2", action: onCollapse)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Replier le panneau (⌥⌘I)")
            }
            .padding(10)
            Divider()
            switch tab {
            case .analysis: AnalysisList(model: model, selectedPeak: $selectedPeak)
            case .library: LibraryList(model: model)
            case .background: BackgroundPanel(model: model, showBackground: $showBackground)
            }
        }
    }
}

// MARK: - Analysis

struct AnalysisList: View {
    let model: AppModel
    @Binding var selectedPeak: Peak.ID?

    var body: some View {
        List(selection: $selectedPeak) {
            Section {
                if model.analysis.isotopes.isEmpty {
                    Text(model.displayedSpectrum == nil
                        ? "En attente du spectre."
                        : "Aucun isotope reconnu pour l'instant. Laissez la mesure s'accumuler, ou approchez le détecteur de l'échantillon.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(model.analysis.isotopes) { match in
                    IsotopeRow(match: match, model: model)
                }
                // A row rather than a section footer: the list truncates its footers to one line.
                Text("Comparaison des pics avec une bibliothèque de raies, sans calcul d'activité. « Possible » : trop peu de raies pour conclure.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .selectionDisabled()
            } header: {
                HStack(spacing: 8) {
                    Text("Isotopes identifiés")
                    if model.spectrumMode == .recent {
                        RecentBadge(window: model.recentWindow)
                    }
                }
            }

            // Always there, so the peak list below does not jump when the first source is found or lost.
            let shares = contributions
            Section {
                if shares.isEmpty {
                    Text("Visibles dès qu'une source est identifiée.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .selectionDisabled()
                }
                ForEach(shares, id: \.emitter) { share in
                    HStack(spacing: 8) {
                        Text(share.emitter).fontWeight(.medium).frame(width: 62, alignment: .leading)
                        ProgressView(value: share.fraction).tint(share.color)
                        Text("\(Format.number(share.fraction * 100, digits: 1)) %")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 58, alignment: .trailing)
                    }
                    .help("\(Format.number(share.counts, digits: 0)) coups nets")
                    .selectionDisabled()
                }
            } header: {
                HStack {
                    Text(model.activeBackground != nil ? "Contributions · fond soustrait" : "Contributions · fond inclus")
                    InfoButton(title: String(localized: "Contributions par nucléide"), text: Explain.contributions)
                }
            }

            Section {
                if model.analysis.peaks.isEmpty {
                    Text("Aucun pic significatif.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(model.analysis.peaks) { peak in
                    PeakRow(peak: peak, color: peak.isConfirmed ? peak.assignment.map { model.color(for: $0.sourceID) } : nil, origin: model.peakOrigins[peak.id])
                        .tag(peak.id)
                }
            } header: {
                Text("Pics détectés (\(model.analysis.peaks.count))")
            }
        }
    }
}

extension AnalysisList {
    /// Net peak counts of each nuclide among the peaks attributed to an identified source, largest first.
    var contributions: [(emitter: String, counts: Double, fraction: Double, color: Color)] {
        var counts: [String: Double] = [:], sources: [String: String] = [:]
        for peak in model.analysis.peaks where peak.isConfirmed {
            guard let line = peak.assignment, peak.netCounts > 0 else { continue }
            counts[line.emitter, default: 0] += peak.netCounts
            sources[line.emitter] = line.sourceID
        }
        let total = counts.values.reduce(0, +)
        guard total > 0 else { return [] }
        return counts.sorted { $0.value > $1.value }.map { emitter, value in
            (emitter, value, value / total, model.color(for: sources[emitter] ?? ""))
        }
    }
}

extension IsotopeMatch.Confidence {
    var title: String {
        switch self {
        case .improbable: String(localized: "Improbable")
        case .possible: String(localized: "Possible")
        case .probable: String(localized: "Probable")
        case .highlyProbable: String(localized: "Très probable")
        }
    }
}

private struct IsotopeRow: View {
    let match: IsotopeMatch
    let model: AppModel

    var body: some View {
        let color = model.color(for: match.id)
        let shown = model.referenceSources.contains(match.id)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
                Text(match.source.id).font(.headline)
                Text(match.source.name)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if DecayLibrary.nuclide(match.id) != nil {
                    Button { model.showNuclide(match.id) } label: {
                        Image(systemName: "arrow.triangle.branch")
                    }
                    .buttonStyle(.borderless)
                    .help("Voir la chaîne de désintégration")
                }
                Button { model.toggleReference(match.id) } label: {
                    Image(systemName: shown ? "eye.fill" : "eye")
                }
                .buttonStyle(.borderless)
                .help(shown ? "Masquer les raies de référence" : "Afficher toutes les raies de référence sur le spectre")
            }
            HStack(spacing: 8) {
                Text(match.confidence.title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(match.isProbable ? color : .secondary)
                    .fixedSize()
                ProgressView(value: match.score)
                    .tint(match.isProbable ? color : .secondary)
                Text(verbatim: "\(match.matchedLines.count)/\(match.expectedLines.count)")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .help("Raies trouvées sur raies attendues")
                InfoButton(title: String(localized: "Raies trouvées et niveau de confiance"), text: Explain.confidence)
            }
            Text(match.source.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            // A plain two-column list: a tick for a line found in the spectrum, a dash for one expected but missing.
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], alignment: .leading, spacing: 3) {
                ForEach(shownLines) { line in
                    LineEntry(line: line, found: match.matchedLines.contains(line), color: color)
                }
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 4)
    }

    /// Found lines plus the strongest missing ones, by energy.
    private var shownLines: [GammaLine] {
        let missing = match.expectedLines
            .filter { !match.matchedLines.contains($0) }
            .sorted { $0.intensity > $1.intensity }
            .prefix(4)
        return (match.matchedLines + missing).sorted { $0.energy < $1.energy }
    }
}

private struct LineEntry: View {
    let line: GammaLine
    let found: Bool
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: found ? "checkmark" : "minus")
                .font(.caption2.weight(.bold))
                .foregroundStyle(found ? color : Color.secondary.opacity(0.5))
                .frame(width: 10)
            Text(line.emitter)
            Spacer(minLength: 4)
            Text("\(Format.number(line.energy, digits: 0)) keV").monospacedDigit()
        }
        .font(.caption)
        .foregroundStyle(found ? .primary : .tertiary)
        .lineLimit(1)
        .help(found ? "Raie trouvée dans le spectre" : "Raie attendue, non trouvée")
        .accessibilityElement(children: .combine)
    }
}

private struct PeakRow: View {
    let peak: Peak
    let color: Color?
    /// Where the peak comes from, when a background is recorded to compare with.
    let origin: Excess.Origin?

    private var originText: String? {
        switch origin {
        case .sample: String(localized: "vient de l'échantillon")
        case .sampleAndBackground: String(localized: "échantillon, et présent dans le fond")
        case .background: String(localized: "expliqué par le bruit de fond")
        case .undetermined, nil: nil
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: color == nil ? "circle" : "arrowtriangle.down.fill")
                .font(.caption)
                .foregroundStyle(color ?? .secondary)
                .frame(width: 12)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(Format.number(peak.energy, digits: 1)) keV")
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                Text(peak.assignment.map { "\($0.emitter) (\(Format.number($0.energy, digits: 1)) keV)\(peak.isConfirmed ? "" : " ?")" } ?? String(localized: "Non attribué"))
                    .font(.caption)
                    .foregroundStyle(color ?? .secondary)
                if let originText {
                    Text(originText)
                        .font(.caption2)
                        .foregroundStyle(origin == .background ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(Format.number(peak.significance, digits: 1)) σ").monospacedDigit()
                Text("\(Format.number(peak.netCounts, digits: 0)) coups")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}

// MARK: - Library

private struct LibraryList: View {
    let model: AppModel
    @State private var search = ""

    var body: some View {
        let identified = Set(model.analysis.isotopes.map(\.id))
        let sources = GammaLibrary.sources.filter { source in
            search.isEmpty
                || source.id.localizedCaseInsensitiveContains(search)
                || source.name.localizedCaseInsensitiveContains(search)
                || source.detail.localizedCaseInsensitiveContains(search)
                || source.lines.contains { $0.emitter.localizedCaseInsensitiveContains(search) || Format.number($0.energy, digits: 0).hasPrefix(search) }
        }
        VStack(spacing: 0) {
            TextField("Isotope, usage ou énergie (keV)", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding([.horizontal, .top], 10)
            Label("Indicatif : la bibliothèque de référence entière, pas le résultat de la mesure. Cochez une source pour tracer ses raies sur le spectre.", systemImage: "books.vertical")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            List {
                ForEach(sources) { source in
                    LibraryRow(source: source, model: model, identified: identified.contains(source.id))
                }
            }
        }
    }
}

private struct LibraryRow: View {
    let source: GammaSource
    let model: AppModel
    let identified: Bool

    var body: some View {
        let color = model.color(for: source.id)
        Toggle(isOn: Binding(get: { model.referenceSources.contains(source.id) }, set: { _ in model.toggleReference(source.id) })) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
                    Text(source.id).fontWeight(.semibold)
                    Text(source.name).foregroundStyle(.secondary).lineLimit(1)
                    if identified {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(color).help("Identifié dans le spectre")
                    }
                }
                Text(source.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text(source.lines.sorted { $0.intensity > $1.intensity }.prefix(6).sorted { $0.energy < $1.energy }
                    .map { "\(Format.number($0.energy, digits: 1))" }.joined(separator: " · ") + " keV")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .toggleStyle(.checkbox)
        .padding(.vertical, 2)
    }
}

// MARK: - Background

private struct BackgroundPanel: View {
    @Bindable var model: AppModel
    @Binding var showBackground: Bool
    @AppStorage("backgroundMinutes") private var minutes = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Bruit de fond").font(.headline)
                    InfoButton(title: String(localized: "Pourquoi un bruit de fond"), text: Explain.background)
                }
                Text("Le bruit de fond est le spectre mesuré sans échantillon : radon de l'air, potassium des murs, rayons cosmiques et bruit propre au détecteur. Soustrait à durée égale, il neutralise cette référence et ne laisse que ce qu'apporte l'échantillon.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                GroupBox("Mesure guidée") {
                    VStack(alignment: .leading, spacing: 10) {
                        if let progress = model.acquisitionProgress {
                            ProgressView(value: progress) {
                                Text("Mesure en cours")
                            } currentValueLabel: {
                                Text(model.acquisitionLabel).monospacedDigit()
                            }
                            Button("Annuler la mesure", role: .cancel) { model.cancelBackgroundAcquisition() }
                        } else {
                            Text("Éloignez tout échantillon, lancez la mesure : le spectre repart de zéro et le fond est enregistré automatiquement à la fin.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            BackgroundDurationPicker(title: String(localized: "Durée")).equatable()
                            Button("Mesurer le bruit de fond", systemImage: "hourglass") {
                                model.pendingAction = .acquireBackground(minutes: minutes)
                            }
                            .disabled(!model.isConnected)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                }

                GroupBox("Référence enregistrée") {
                    VStack(alignment: .leading, spacing: 8) {
                        if let record = model.background {
                            LabeledContent("Enregistrée", value: record.recordedAt.formatted(date: .abbreviated, time: .shortened))
                            LabeledContent("Durée", value: Format.duration(record.spectrum.duration))
                            LabeledContent("Coups", value: record.spectrum.total.formatted())
                            LabeledContent("Comptage moyen", value: String(localized: "\(Format.number(record.spectrum.countRate, digits: 2)) cps"))
                            Divider()
                            Toggle("Soustraire du spectre", isOn: $model.subtractBackground)
                            Toggle("Superposer la courbe", isOn: $showBackground)
                                .disabled(model.subtractBackground)
                            HStack {
                                Button("Mesurer un échantillon…") { model.pendingAction = .measureSample }
                                    .disabled(!model.isConnected)
                                Spacer()
                                Button("Supprimer…", role: .destructive) { model.pendingAction = .clearBackground }
                            }
                        } else {
                            Text("Aucune référence. Vous pouvez aussi enregistrer le spectre actuel s'il a été mesuré sans échantillon.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button("Utiliser le spectre actuel…", systemImage: "tray.and.arrow.down") {
                            model.pendingAction = .recordBackground
                        }
                        .disabled(model.spectrum == nil)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                }
            }
            .padding(14)
        }
    }
}
