import RadiacodeKit
import SwiftUI

/// Side panel: what the measurement shows, and the background it is compared with. The line library is
/// reference material, not a result: it has its own window (Analyse menu), away from the findings.
struct InspectorView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case analysis, background
        var id: Self { self }

        var title: String {
            switch self {
            case .analysis: String(localized: "Analyse")
            case .background: String(localized: "Fond")
            }
        }
    }

    @Bindable var model: AppModel
    @Binding var selectedPeak: Peak.ID?
    @Binding var showBackground: Bool
    /// The detail the window's centre shows, and how a section of this panel opens or closes its own.
    var shown = AnalysisTab.spectrum
    var onShow: (AnalysisTab) -> Void = { _ in }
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
            case .analysis: AnalysisList(model: model, selectedPeak: $selectedPeak, showsLines: shown == .identification) { onShow(.identification) }
            case .background: BackgroundPanel(model: model, showBackground: $showBackground, showsStability: shown == .stability) { onShow(.stability) }
            }
        }
    }
}

// MARK: - Analysis

struct AnalysisList: View {
    let model: AppModel
    @Binding var selectedPeak: Peak.ID?
    var showsLines = false
    var onShowLines: () -> Void = {}
    @AppStorage("showDismissedSources") private var showDismissed = false
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let retained = model.analysis.isotopes.filter { $0.confidence > .improbable }
        let dismissed = model.analysis.isotopes.filter { $0.confidence == .improbable }
        List(selection: $selectedPeak) {
            Section {
                if retained.isEmpty {
                    Text(model.displayedSpectrum == nil
                        ? "En attente du spectre."
                        : "Aucun isotope reconnu pour l'instant. Laissez la mesure s'accumuler, ou approchez le détecteur de l'échantillon.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .selectionDisabled()
                }
                ForEach(retained) { match in
                    IsotopeRow(match: match, model: model, uraniumHint: match.id == "Rn-222" ? model.analysis.uraniumParent : nil)
                        .selectionDisabled()
                }
                if !dismissed.isEmpty {
                    // Candidates the peaks alone would name, but that an identified source already explains:
                    // one folded line, so they neither pass for results nor disappear without a trace.
                    DisclosureGroup(isExpanded: $showDismissed) {
                        ForEach(dismissed) { DismissedRow(match: $0) }
                    } label: {
                        Text("\(dismissed.count) candidats écartés : \(dismissed.map(\.id).joined(separator: ", "))")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .selectionDisabled()
                }
            } header: {
                SectionLink("Isotopes identifiés", detail: "Table des raies", isOpen: showsLines, action: onShowLines) {
                    InfoButton(title: String(localized: "Raies trouvées et niveau de confiance"), text: Explain.confidence)
                    if model.spectrumMode == .recent {
                        RecentBadge(window: model.recentWindow)
                    }
                }
            }

            if model.referenceInferenceEnabled {
                Section {
                    if let candidate = model.referenceCandidate {
                        Text("Piste par comparaison · \(candidate.name)")
                        Text(candidate.origin.title).font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(model.canUseBackground
                            ? "Aucune référence ne se distingue pour le moment."
                            : "Enregistrez un fond compatible pour comparer les spectres.")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    SectionTitle("Comparaison spectrale") {
                        InfoButton(title: String(localized: "Comparaison spectrale"), text: Explain.referenceCandidate)
                    }
                }
            }

            if let excess = model.rateExcess {
                Section {
                    RateExcessRow(excess: excess).selectionDisabled()
                } header: {
                    SectionTitle("Comptage")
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
                    HStack(spacing: 10) {
                        Text(share.emitter).frame(width: 62, alignment: .leading)
                        LevelBar(value: share.fraction, color: share.color)
                        Text("\(Format.number(share.fraction * 100, digits: 0)) %")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 42, alignment: .trailing)
                    }
                    .help("\(Format.number(share.counts, digits: 0)) coups nets")
                    .selectionDisabled()
                }
            } header: {
                SectionTitle(model.activeBackground != nil ? "Contributions · fond soustrait" : "Contributions · fond inclus") {
                    InfoButton(title: String(localized: "Contributions par nucléide"), text: Explain.contributions)
                }
            }

            if let decomposition = model.decomposition {
                Section {
                    ForEach(decomposition.parts) { part in
                        HStack(spacing: 10) {
                            Text(model.referenceName(part.id)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            Text(part.amount > 0 ? "× \(Format.significant(part.amount)) ± \(Format.significant(part.sigma))" : "non retenue")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Text("\(Format.number(part.share * 100, digits: 0)) %")
                                .monospacedDigit()
                                .frame(width: 42, alignment: .trailing)
                        }
                        .foregroundStyle(part.amount > 0 ? .primary : .secondary)
                        .help("\(Format.number(part.rate, digits: 1)) cps. Le facteur compare à la référence : 1 pour la même source au même endroit.")
                        .contextMenu {
                            if part.id != AppModel.backgroundPartID, let id = UUID(uuidString: part.id) {
                                Button("Supprimer cette référence", role: .destructive) { model.deleteReference(id) }
                            }
                        }
                        .selectionDisabled()
                    }
                    if decomposition.chiSquarePerDegree > 3 || abs(decomposition.unexplained) > 0.05 {
                        Text("Les références n'expliquent pas tout le spectre (χ² par degré : \(Format.number(decomposition.chiSquarePerDegree, digits: 1))) : il contient autre chose, ou la géométrie a changé.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                            .selectionDisabled()
                    }
                } header: {
                    SectionTitle("Décomposition sur vos références") {
                        InfoButton(title: String(localized: "Décomposition du spectre entier"), text: Explain.decomposition)
                    }
                }
            }

            Section {
                if model.analysis.peaks.isEmpty {
                    Text("Aucun pic significatif.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .selectionDisabled()
                } else {
                    PeakColumns(energy: Text("keV"), line: Text("raie"), significance: Text("σ"), counts: Text("coups"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .selectionDisabled()
                }
                ForEach(model.analysis.peaks) { peak in
                    PeakRow(peak: peak, color: peak.isConfirmed ? peak.assignment.map { model.color(for: $0.sourceID) } : nil, origin: model.peakOrigins[peak.id])
                        .tag(peak.id)
                }
            } header: {
                SectionTitle("Pics détectés (\(model.analysis.peaks.count))")
            }

            Section {
                CalibrationNotice(model: model).selectionDisabled()
                ResolutionNotice(model: model).selectionDisabled()
            } header: {
                SectionTitle("Étalonnage en énergie") {
                    InfoButton(title: String(localized: "Étalonnage en énergie"), text: Explain.calibration)
                }
            }

            Section {
                Button("Bibliothèque de raies…") { openWindow(id: "library") }
                    .buttonStyle(.link)
                    .help("Toutes les sources que l'app sait reconnaître, dans une fenêtre à part (⌘L)")
                    .selectionDisabled()
            }
        }
    }
}

extension AnalysisList {
    /// Net peak counts of each nuclide among the peaks attributed to an identified source, largest first.
    /// X-ray peaks are left out: they belong to the chain as a whole, not to one nuclide's gamma emission.
    var contributions: [(emitter: String, counts: Double, fraction: Double, color: Color)] {
        var counts: [String: Double] = [:], sources: [String: String] = [:]
        for peak in model.analysis.peaks where peak.isConfirmed {
            guard let line = peak.assignment, !line.isXRay, peak.netCounts > 0 else { continue }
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

/// Heading of a section of the panel: set in the text colour and well clear of the section above, so that
/// the panel reads as distinct blocks rather than one long list.
private struct SectionTitle<Accessory: View>: View {
    let title: LocalizedStringKey
    var isFirst = false
    @ViewBuilder var accessory: Accessory

    init(_ title: LocalizedStringKey, isFirst: Bool = false, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        (self.title, self.isFirst, self.accessory) = (title, isFirst, accessory())
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            accessory
            Spacer(minLength: 0)
        }
        .textCase(nil)
        .padding(.top, isFirst ? 2 : 18)
        .padding(.bottom, 3)
    }
}

extension IsotopeMatch.Confidence {
    var title: String {
        switch self {
        case .improbable: String(localized: "Improbable")
        case .possible: String(localized: "Possible")
        case .probable: String(localized: "Probable")
        case .highlyProbable: String(localized: "Très probable")
        case .present: String(localized: "Présent")
        }
    }
}

/// How the total count rate compares with the recorded background: the first thing a measurement says,
/// before any line is told apart.
private struct RateExcessRow: View {
    let excess: RateExcess

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(excess.verdict)
            Text(excess.rates)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .help("Taux de comptage total au-dessus de 25 keV, comparé au bruit de fond enregistré, qu'il soit soustrait ou non")
    }
}

/// Whether the device reads the identified lines where they are, in one line, with the correction of the
/// display it allows. The offsets themselves show in the peak table above, peak by peak.
private struct CalibrationNotice: View {
    let model: AppModel

    var body: some View {
        if let fit = model.calibrationFit {
            HStack(alignment: .firstTextBaseline) {
                Text("Énergies corrigées sur \(fit.anchors.count) raies")
                    .help("Écart moyen ramené de \(Format.number(fit.rmsBefore, digits: 1)) à \(Format.number(fit.rmsAfter, digits: 1)) keV. Rien n'est écrit dans l'appareil.")
                Spacer(minLength: 4)
                Button("Annuler") { model.clearCalibrationCorrection() }
                    .buttonStyle(.link)
                    .help("Revenir à l'étalonnage de l'appareil")
            }
        } else if let check = model.calibrationCheck {
            if check.rmsBefore >= 3, let worst = check.anchors.max(by: { abs($0.residualBefore) < abs($1.residualBefore) }) {
                HStack(alignment: .firstTextBaseline) {
                    Text("L'appareil lit \(Format.number(worst.line.energy, digits: 0)) keV à \(Format.number(worst.measuredEnergy, digits: 0))")
                        .help("Les \(check.anchors.count) raies sûres sont lues à \(Format.number(check.rmsBefore, digits: 0)) keV près en moyenne : les énergies affichées et l'attribution des pics en souffrent.")
                    Spacer(minLength: 4)
                    Button("Corriger") { model.refineCalibration() }
                        .buttonStyle(.link)
                        .help("Ajuste l'échelle d'énergie sur ces raies. Rien n'est écrit dans l'appareil.")
                }
            } else {
                Text("Conforme : les \(check.anchors.count) raies identifiées sont lues à \(Format.number(check.rmsBefore, digits: 1)) keV près en moyenne.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(model.spectrumMode == .recent
                ? "Vérifié sur le spectre cumulé seulement."
                : "Trop peu de raies sûres pour le vérifier : il en faut trois, bien réparties en énergie.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The width of this detector's peaks, measured on the lines that stand alone, and whether the analysis uses it.
private struct ResolutionNotice: View {
    let model: AppModel

    private func percent(_ scale: Double) -> String {
        Format.number(GammaLibrary.nominalRelativeWidth * scale * 100, digits: 1)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let check = model.resolutionCheck {
                Text("Largeur des pics : \(percent(check.scale)) % à 662 keV")
                    .help("Mesurée sur \(check.lineCount) raies isolées, à ± \(Format.number(GammaLibrary.nominalRelativeWidth * check.sigma * 100, digits: 1)) point près. L'analyse en suppose \(percent(model.resolutionScale)) %.")
            } else {
                Text("Largeur des pics : \(percent(model.resolutionScale)) % à 662 keV, non mesurée ici")
                    .foregroundStyle(.secondary)
                    .help("Il faut une raie nette et isolée (662 keV du césium, 609 ou 1764 keV du radium, 1461 keV du potassium) dans le spectre cumulé.")
            }
            Spacer(minLength: 4)
            if model.canAdoptResolution {
                Button("Utiliser") { model.adoptMeasuredResolution() }
                    .buttonStyle(.link)
                    .help("L'analyse suppose \(percent(model.resolutionScale)) %. Avec la largeur mesurée, les ajustements de raies et le regroupement des raies voisines suivent ce détecteur. Le réglage est gardé d'un lancement à l'autre.")
            } else if model.resolutionScale != 1 {
                Button("Revenir à 8,4 %") { model.resetResolution() }
                    .buttonStyle(.link)
                    .help("Retrouver la largeur supposée par défaut")
            }
        }
        .font(.callout)
    }
}

extension PeakArtefact {
    /// "rétrodiffusion de Cs-137 662".
    var title: String {
        let parent = "\(line.emitter) \(Format.number(line.energy, digits: 0))"
        return switch kind {
        case .backscatter: String(localized: "rétrodiffusion de \(parent)")
        case .comptonEdge: String(localized: "front Compton de \(parent)")
        case .singleEscape: String(localized: "échappement simple de \(parent)")
        case .doubleEscape: String(localized: "échappement double de \(parent)")
        }
    }

    var explanation: String {
        switch kind {
        case .backscatter: String(localized: "Photons de cette raie renvoyés vers le cristal par ce qui l'entoure : ce n'est pas la raie d'une autre source.")
        case .comptonEdge: String(localized: "Le plus d'énergie qu'un photon de cette raie peut laisser en une seule diffusion : une marche dans le spectre, pas la raie d'une autre source.")
        case .singleEscape, .doubleEscape: String(localized: "Création de paire par cette raie, avec un ou deux photons de 511 keV qui s'échappent du cristal : ce n'est pas la raie d'une autre source.")
        }
    }
}

/// A thin level on a faint track, for a share or a relative strength.
struct LevelBar: View {
    let value: Double
    var color: Color = .primary

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Rectangle().fill(.quaternary)
                Rectangle().fill(color).frame(width: geometry.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

private struct IsotopeRow: View {
    let match: IsotopeMatch
    let model: AppModel
    /// For the uranium series: the low-energy peak sits too high for radium daughters alone.
    var uraniumHint: UraniumParentHint?

    var body: some View {
        let color = model.color(for: match.id)
        let shown = model.referenceSources.contains(match.id)
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Rectangle().fill(match.isProbable ? color : Color.secondary).frame(width: 9, height: 9)
                Text(match.source.id).font(.headline)
                Text(match.confidence.title)
                    .foregroundStyle(match.isProbable ? .primary : .secondary)
                Spacer(minLength: 4)
                if DecayLibrary.nuclide(match.id) != nil {
                    Button { model.showNuclide(match.id) } label: {
                        Image(systemName: "arrow.triangle.branch")
                    }
                    .help("Voir la chaîne de désintégration")
                }
                Button { model.toggleReference(match.id) } label: {
                    Image(systemName: shown ? "eye.fill" : "eye")
                }
                .help(shown ? "Masquer les raies de référence" : "Afficher toutes les raies de référence sur le spectre")
            }
            .buttonStyle(.borderless)
            // The name in full, on as many lines as it needs: for a decay series it says what the source is.
            Text(match.source.name)
                .fixedSize(horizontal: false, vertical: true)
            Text(match.source.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 2) {
                LineColumns(energy: Text("keV"), emitter: Text("raie"), expected: Text("attendu"), measured: Text("mesuré"))
                    .foregroundStyle(.secondary)
                ForEach(shownLines) { line in
                    LineEntry(line: line, merged: merged(with: line), strength: match.expectedStrength(of: line), significance: significance(of: line), color: color)
                }
            }
            .font(.caption)
            .padding(.top, 4)
            Text("\(match.matchedLines.count) raies sur \(match.expectedLines.count) · \(Format.number(match.score * 100, digits: 0)) % du signal attendu")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .help("Raies trouvées sur raies attendues")
            if model.spectrumMode == .accumulated, let spectrum = model.displayedSpectrum,
               let remaining = model.analysis.screening.remainingTime(for: match.id, measured: spectrum.duration), remaining < 86400 {
                Text("Encore trop faible pour conclure. Si le signal se maintient, il faudra environ \(Format.duration(max(remaining, 60))) de mesure de plus.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .help("Un signal constant gagne en netteté comme la racine carrée de la durée : estimation du temps restant avant le seuil de détection.")
            }
            if let uraniumHint {
                Text("Indice d'uranium : le pic des rayons X est centré à \(Format.number(uraniumHint.centroid, digits: 0)) keV, plus haut que pour les seuls descendants du radium (\(Format.number(UraniumParentHint.daughtersOnly, digits: 0)) keV). Le thorium 234 (93 keV) et les rayons X de l'uranium le tirent vers le haut : la source contient sans doute son uranium (minerai, verre), pas seulement du radium. Ce n'est qu'un indice à cette résolution.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
            }
        }
        .padding(.vertical, 6)
    }

    private func significance(of line: GammaLine) -> Double? {
        match.matchedLines.contains(line) || match.matchedXRays.contains(line) ? match.lineSignificance[line.id] ?? 0 : nil
    }

    /// Found lines that the detector cannot tell from `line`, a stronger one less than a peak width away:
    /// they are found as one peak and share its significance, so they are shown on its row.
    private func merged(with line: GammaLine) -> [GammaLine] {
        match.matchedLines.filter { isMerged($0, into: line) }
    }

    private func isMerged(_ line: GammaLine, into main: GammaLine) -> Bool {
        line != main && match.matchedLines.contains(main)
            && abs(line.energy - main.energy) < GammaLibrary.fwhm(at: main.energy)
            && match.expectedStrength(of: line) < match.expectedStrength(of: main)
            && match.lineSignificance[line.id] == match.lineSignificance[main.id]
    }

    /// Found lines (one row for those the detector merges), the companion X-rays seen and the strongest
    /// missing lines, by energy.
    private var shownLines: [GammaLine] {
        let found = match.matchedLines.filter { line in !match.matchedLines.contains { isMerged(line, into: $0) } }
        let missing = match.expectedLines
            .filter { !match.matchedLines.contains($0) }
            .sorted { match.expectedStrength(of: $0) > match.expectedStrength(of: $1) }
            .prefix(3)
        return (found + match.matchedXRays + missing).sorted { $0.energy < $1.energy }
    }
}

/// The four columns of a source's line table, shared by its heading and its rows.
private struct LineColumns<Expected: View>: View {
    let energy: Text
    let emitter: Text
    let expected: Expected
    let measured: Text

    var body: some View {
        HStack(spacing: 10) {
            energy.monospacedDigit().frame(width: 38, alignment: .trailing)
            emitter.frame(width: 58, alignment: .leading)
            expected.frame(maxWidth: .infinity, alignment: .leading)
            measured.monospacedDigit().frame(width: 52, alignment: .trailing)
        }
        .lineLimit(1)
    }
}

/// One line of a source: where it is, how strong it should be next to the others, and how far it stands
/// out of the continuum when it is found.
private struct LineEntry: View {
    let line: GammaLine
    /// Weaker lines found in the same peak.
    var merged: [GammaLine] = []
    let strength: Double
    /// Nil for a line expected but not found.
    let significance: Double?
    let color: Color

    var body: some View {
        let found = significance != nil
        LineColumns(
            energy: Text(Format.number(line.energy, digits: 0)),
            emitter: merged.isEmpty ? Text(line.emitter) : Text(line.emitter) + Text(" +\(merged.count)").foregroundStyle(.secondary),
            expected: Group {
                if line.isXRay {
                    Text("rayons X").foregroundStyle(.tertiary)
                } else {
                    LevelBar(value: strength, color: found ? color : Color.secondary.opacity(0.45))
                }
            },
            measured: significance.map { Text($0 > 0 ? "\(Format.number($0, digits: $0 < 10 ? 1 : 0)) σ" : "✓") } ?? Text("—")
        )
        .foregroundStyle(found ? .primary : .tertiary)
        .help(line.isXRay
            ? "Rayons X qui accompagnent les désintégrations de la source : ils expliquent ce pic, sans compter dans l'identification"
            : !merged.isEmpty ? String(localized: "Trouvée avec \(merged.map { Format.number($0.energy, digits: 0) }.joined(separator: ", ")) keV, que le détecteur ne sépare pas d'elle")
            : found ? String(localized: "Raie trouvée dans le spectre") : String(localized: "Raie attendue, non trouvée"))
        .accessibilityElement(children: .combine)
    }
}

/// A candidate set aside: its lines fit, but an identified source accounts for them, or they are too few.
private struct DismissedRow: View {
    let match: IsotopeMatch

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(match.source.id).fontWeight(.medium)
            Text(match.source.name).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            Text(match.matchedLines.map { Format.number($0.energy, digits: 0) }.joined(separator: " · ") + " keV")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .font(.callout)
        .help("Ces raies tombent sur des pics du spectre, mais une source identifiée les explique déjà, ou elles sont trop peu nombreuses pour compter.")
    }
}

/// The columns of the peak table, shared by its heading and its rows.
private struct PeakColumns<Line: View>: View {
    let energy: Text
    let line: Line
    let significance: Text
    let counts: Text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            energy.monospacedDigit().frame(width: 50, alignment: .trailing)
            line.frame(maxWidth: .infinity, alignment: .leading)
            significance.monospacedDigit().frame(width: 40, alignment: .trailing)
            counts.monospacedDigit().frame(width: 52, alignment: .trailing)
        }
    }
}

private struct PeakRow: View {
    let peak: Peak
    let color: Color?
    /// Where the peak comes from, when a background is recorded to compare with.
    let origin: Excess.Origin?

    /// Only what is worth a line: a peak that simply comes from the sample needs no remark.
    private var originText: String? {
        switch origin {
        case .sampleAndBackground: String(localized: "aussi dans le fond")
        case .background: String(localized: "expliqué par le bruit de fond")
        case .sample, .undetermined, nil: nil
        }
    }

    var body: some View {
        PeakColumns(
            energy: Text(Format.number(peak.energy, digits: 1)).fontWeight(.medium),
            line: VStack(alignment: .leading, spacing: 1) {
                if let artefact = peak.artefact {
                    Text(artefact.title).foregroundStyle(.secondary).lineLimit(1)
                } else if let line = peak.assignment {
                    HStack(spacing: 5) {
                        if let color { Rectangle().fill(color).frame(width: 7, height: 7) }
                        Text("\(line.emitter) \(Format.number(line.energy, digits: 0))\(peak.isConfirmed ? "" : " ?")")
                            .foregroundStyle(color == nil ? .secondary : .primary)
                            .lineLimit(1)
                    }
                } else {
                    Text("Non attribué").foregroundStyle(.secondary)
                }
                if let originText {
                    Text(originText)
                        .font(.caption)
                        .lineLimit(1)
                        .foregroundStyle(origin == .background ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                }
            },
            significance: Text(Format.number(peak.significance, digits: 1)),
            counts: Text(Format.number(peak.netCounts, digits: 0)).foregroundStyle(.secondary)
        )
        .help(peak.artefact?.explanation ?? peak.assignment.map { "\($0.emitter), \(Format.number($0.energy, digits: 1)) keV\(peak.isConfirmed ? "" : String(localized: " : raie la plus proche, source non identifiée"))" } ?? "")
    }
}

// MARK: - Library

/// The reference library, not a result: what the app knows, whatever the spectrum shows. Nothing here
/// looks like a finding: no colour and no tick unless the user asks for a source's lines on the plot.
struct LibraryList: View {
    let model: AppModel
    @State private var search = ""

    var body: some View {
        let identified = Set(model.analysis.isotopes.filter(\.isProbable).map(\.id))
        let sources = GammaLibrary.sources.filter { source in
            search.isEmpty
                || source.id.localizedCaseInsensitiveContains(search)
                || source.name.localizedCaseInsensitiveContains(search)
                || source.detail.localizedCaseInsensitiveContains(search)
                || source.lines.contains { $0.emitter.localizedCaseInsensitiveContains(search) || Format.number($0.energy, digits: 0).hasPrefix(search) }
        }
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Les \(GammaLibrary.sources.count) sources que l'app sait reconnaître, qu'elles soient dans le spectre ou non. Le résultat de la mesure est dans l'onglet Analyse.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            TextField("Isotope, usage ou énergie (keV)", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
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
        let shown = model.referenceSources.contains(source.id)
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(source.id).fontWeight(.semibold)
                    if identified {
                        Text("dans le spectre")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("Source identifiée dans le spectre : voir l'onglet Analyse")
                    }
                }
                Text(source.name).fixedSize(horizontal: false, vertical: true)
                Text(source.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text(source.lines.sorted { $0.intensity > $1.intensity }.prefix(6).sorted { $0.energy < $1.energy }
                    .map { "\(Format.number($0.energy, digits: 1))" }.joined(separator: " · ") + " keV")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 4)
            Button { model.toggleReference(source.id) } label: {
                Image(systemName: shown ? "eye.fill" : "eye")
                    .foregroundStyle(shown ? model.color(for: source.id) : Color.secondary)
            }
            .buttonStyle(.borderless)
            .help(shown ? "Masquer les raies de référence" : "Afficher toutes les raies de référence sur le spectre")
        }
        .padding(.vertical, 3)
    }
}

// MARK: - Background

private struct BackgroundPanel: View {
    @Bindable var model: AppModel
    @Binding var showBackground: Bool
    var showsStability = false
    var onShowStability: () -> Void = {}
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

                SectionLink("Stabilité du fond", detail: "Détail par bande", isOpen: showsStability, action: onShowStability)
                    .help("Le fond bande par bande : la précision atteinte par chacune, et celle qui fixe la durée")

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
                                .disabled(!model.canUseBackground)
                            Toggle("Superposer la courbe", isOn: $showBackground)
                                .disabled(!model.canUseBackground || model.subtractBackground)
                            if let mismatch = model.backgroundMismatch {
                                Text(mismatch.explanation).font(.callout)
                            }
                            HStack {
                                Button("Mesurer un échantillon…") { model.pendingAction = .measureSample }
                                    .disabled(!model.isConnected || !model.canUseBackground)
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
