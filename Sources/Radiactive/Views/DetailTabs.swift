import Charts
import RadiacodeKit
import SwiftUI

/// What the centre of the Analysis window shows: the spectrum, or a detail opened from the side panel.
enum AnalysisTab: String, CaseIterable, Identifiable {
    case spectrum, identification, stability
    var id: Self { self }

    var title: String {
        switch self {
        case .spectrum: String(localized: "Spectre")
        case .identification: String(localized: "Table des raies")
        case .stability: String(localized: "Stabilité du fond")
        }
    }
}

/// What the centre of the Detection window shows: the spectrum, or the fit opened from the side panel.
enum DetectionTab: String, CaseIterable, Identifiable {
    case spectrum, fit
    var id: Self { self }

    var title: String {
        switch self {
        case .spectrum: String(localized: "Spectre")
        case .fit: String(localized: "Ajustement")
        }
    }
}

/// Heading of a detail shown in the window's centre in place of the spectrum, with the way back.
struct DetailBar: View {
    let title: String
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Label("Spectre", systemImage: "chevron.left")
            }
            .help("Revenir au spectre")
            Text(title).font(.title3.weight(.semibold))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }
}

/// A section heading of a side panel whose full detail opens in the window's centre. It is set like the
/// plain headings around it; what tells it apart is the link at its right end, which says what the click shows.
struct SectionLink<Accessory: View>: View {
    let title: LocalizedStringKey
    /// What the click shows, in two or three words.
    let detail: LocalizedStringKey
    let isOpen: Bool
    let action: () -> Void
    @ViewBuilder var accessory: Accessory
    @State private var isHovered = false

    init(_ title: LocalizedStringKey, detail: LocalizedStringKey, isOpen: Bool, action: @escaping () -> Void, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        (self.title, self.detail, self.isOpen, self.action, self.accessory) = (title, detail, isOpen, action, accessory())
    }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: action) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
            }
            accessory
            Spacer(minLength: 6)
            Button(action: action) {
                HStack(spacing: 4) {
                    Text(isOpen ? "Fermer" : detail)
                    Image(systemName: isOpen ? "xmark" : "chevron.right").font(.caption.weight(.semibold))
                }
                .font(.callout)
                .foregroundStyle(Color.accentColor)
                .underline(isHovered)
                .contentShape(Rectangle())
            }
            .onHover { isHovered = $0 }
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .textCase(nil)
        .padding(.top, 2)
        .padding(.bottom, 3)
    }
}

/// A hairline scale from 0 to 1 with an optional tick and an optional dot: where a value stands next to a mark.
private struct ScaleTrack: View {
    var tick: Double?
    var dot: Double?
    var dotColor: Color = .primary
    /// Half-width of an error bar around the dot, on the same scale.
    var spread = 0.0

    var body: some View {
        Canvas { context, size in
            let x = { (value: Double) in min(max(value, 0), 1) * (size.width - 8) + 4 }
            let base = size.height - 0.5
            context.fill(Path(CGRect(x: 0, y: base - 0.5, width: size.width, height: 1)), with: .color(.secondary.opacity(0.45)))
            if let tick {
                context.fill(Path(CGRect(x: x(tick) - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(.secondary))
            }
            if let dot {
                let y = size.height / 2
                if spread > 0 {
                    context.fill(Path(CGRect(x: x(dot - spread), y: y - 0.5, width: x(dot + spread) - x(dot - spread), height: 1)), with: .color(dotColor))
                }
                context.fill(Path(ellipseIn: CGRect(x: x(dot) - 3.5, y: y - 3.5, width: 7, height: 7)), with: .color(dotColor))
            }
        }
        .frame(height: 13)
        .accessibilityHidden(true)
    }
}

/// A table heading cell.
private func heading(_ title: LocalizedStringKey) -> some View {
    Text(title).font(.caption).foregroundStyle(.secondary)
}

// MARK: - Line table

/// Every line of the identified sources, expected against measured: the full version of the short table
/// the side panel shows under each source.
struct IdentificationTable: View {
    let model: AppModel

    var body: some View {
        let retained = model.analysis.isotopes.filter { $0.confidence > .improbable }
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if retained.isEmpty {
                    Text(model.displayedSpectrum == nil
                        ? "En attente du spectre."
                        : "Aucun isotope reconnu pour l'instant. Laissez la mesure s'accumuler, ou approchez le détecteur de l'échantillon.")
                        .foregroundStyle(.secondary)
                }
                ForEach(retained) { SourceLines(match: $0, color: model.color(for: $0.id)) }
            }
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }
}

private struct SourceLines: View {
    let match: IsotopeMatch
    let color: Color

    private func significance(of line: GammaLine) -> Double? {
        match.matchedLines.contains(line) || match.matchedXRays.contains(line) ? match.lineSignificance[line.id] ?? 0 : nil
    }

    var body: some View {
        let lines = (match.expectedLines + match.matchedXRays).sorted { $0.energy < $1.energy }
        let strongest = max(lines.compactMap(significance).max() ?? 0, 1)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Rectangle().fill(match.isProbable ? color : Color.secondary).frame(width: 9, height: 9)
                Text(match.source.id).font(.title3.weight(.semibold))
                Text(match.confidence.title.lowercased())
                Text(match.source.name).foregroundStyle(.secondary)
            }
            Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 5) {
                GridRow {
                    heading("keV")
                    heading("raie").gridColumnAlignment(.leading)
                    heading("attendu")
                    HStack(spacing: 12) {
                        Label { heading("attendu") } icon: { Rectangle().fill(.secondary).frame(width: 1.5, height: 10) }
                        Label { heading("mesuré") } icon: { Circle().fill(color).frame(width: 7, height: 7) }
                    }
                    .labelStyle(.titleAndIcon)
                    .gridColumnAlignment(.leading)
                    heading("mesuré")
                    heading("état")
                }
                ForEach(lines) { line in
                    let measured = significance(of: line)
                    Divider()
                    GridRow {
                        Text(Format.number(line.energy, digits: 0))
                        Text(line.emitter)
                        Text(line.isXRay ? String(localized: "rayons X") : "\(Format.number(match.expectedStrength(of: line) * 100, digits: 0)) %")
                        ScaleTrack(
                            tick: line.isXRay ? nil : match.expectedStrength(of: line),
                            dot: measured.flatMap { $0 > 0 ? $0 / strongest : nil },
                            dotColor: color
                        )
                        .frame(minWidth: 160)
                        Text(measured.map { $0 > 0 ? "\(Format.number($0, digits: $0 < 10 ? 1 : 0)) σ" : "✓" } ?? "")
                        Text(measured == nil ? "sous le seuil" : "vue")
                    }
                    .foregroundStyle(measured == nil ? .secondary : .primary)
                }
            }
            .monospacedDigit()
            Text("\(match.matchedLines.count) raies sur \(match.expectedLines.count) · \(Format.number(match.score * 100, digits: 0)) % du signal attendu. Le trait donne la force attendue de la raie par rapport à la plus forte, le point sa significativité par rapport à la raie la mieux vue.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Background stability

/// The background band by band: how well each band's count rate is known, and which one sets the time left.
struct StabilityTable: View {
    let model: AppModel
    @AppStorage("backgroundMinutes") private var minutes = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let subject = model.stabilitySubject {
                    summary(subject.spectrum, isRunning: subject.isRunning)
                    if let bands = BackgroundStability.bands(of: subject.spectrum) {
                        table(bands, duration: subject.spectrum.duration, isRunning: subject.isRunning)
                    }
                } else if model.acquisition != nil {
                    Text("La mesure démarre : en attente du premier spectre.").foregroundStyle(.secondary)
                    Button("Annuler la mesure", role: .cancel) { model.cancelBackgroundAcquisition() }
                } else {
                    Text("Aucun bruit de fond n'est enregistré. Éloignez tout échantillon et lancez une mesure : ce tableau la suivra bande par bande.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    start
                }
            }
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }

    private var level: BackgroundStability.Level { model.stabilityLevel }

    private var levelTitle: String {
        switch level {
        case .fast: String(localized: "Rapide")
        case .standard: String(localized: "Standard")
        case .precise: String(localized: "Précise")
        }
    }

    private var start: some View {
        HStack {
            BackgroundDurationPicker(title: String(localized: "Durée")).equatable().fixedSize()
            Button("Mesurer le bruit de fond…") { model.pendingAction = .acquireBackground(minutes: minutes) }
                .fixedSize()
                .disabled(!model.isConnected)
        }
    }

    @ViewBuilder
    private func summary(_ spectrum: Spectrum, isRunning: Bool) -> some View {
        let remaining = BackgroundStability.remainingTime(of: spectrum, level: level) ?? 0
        let untilStable = model.acquisition?.target == nil
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(isRunning
                    ? (untilStable ? "Mesure du bruit de fond · jusqu'à stabilité" : "Mesure du bruit de fond · durée fixe")
                    : "Bruit de fond enregistré le \(model.background?.recordedAt.formatted(date: .abbreviated, time: .shortened) ?? "")")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Group {
                    if remaining > 0 {
                        let time = Text(Format.duration(max(remaining, 1))).fontWeight(.semibold)
                        Text(isRunning && untilStable ? "Encore environ \(time)" : "Il manquerait environ \(time)").fontWeight(.light)
                    } else {
                        Text("Stable").fontWeight(.semibold)
                    }
                }
                .font(.system(size: 30))
                .monospacedDigit()
                Text("\(Format.duration(spectrum.duration)) de comptage · \(spectrum.total.formatted()) coups · exigence \(levelTitle), \(Format.significant(level.relativePrecision * 100)) % par bande, \(Format.duration(level.minimumDuration)) au moins")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if isRunning {
                Button("Annuler la mesure", role: .cancel) { model.cancelBackgroundAcquisition() }
            } else {
                start
            }
        }
    }

    private func table(_ bands: [BackgroundStability.Band], duration: TimeInterval, isRunning: Bool) -> some View {
        let target = level.relativePrecision
        let limiting = bands.filter(\.isSignificant).min { $0.counts < $1.counts }
        return VStack(alignment: .leading, spacing: 8) {
            Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 7) {
                GridRow {
                    heading("bande, keV").gridColumnAlignment(.leading)
                    heading("coups")
                    heading("taux, cps")
                    heading("précision")
                    heading("vers l'objectif").gridColumnAlignment(.leading)
                    heading("état").gridColumnAlignment(.leading)
                }
                ForEach(bands, id: \.energies.lowerBound) { band in
                    let precision = band.isSignificant ? band.relativePrecision : nil
                    let reached = precision.map { $0 <= target } ?? false
                    Divider()
                    GridRow {
                        Text("\(Format.number(band.energies.lowerBound, digits: 0)) à \(Format.number(band.energies.upperBound, digits: 0))")
                        Text(Format.number(band.counts, digits: 0))
                        Text(duration > 0 ? Format.significant(band.counts / duration) : "")
                        Text(precision.map { "\(Format.significant($0 * 100)) %" } ?? "")
                        // Twice the target on the left, zero on the right: the tick in the middle is the target.
                        ScaleTrack(tick: precision == nil ? nil : 0.5, dot: precision.map { 1 - $0 / (2 * target) }, dotColor: reached ? Theme.ok : Theme.trace)
                            .frame(minWidth: 160)
                        Text(!band.isSignificant ? "ignorée, moins de 2 % des coups"
                            : reached ? "atteinte"
                            : band == limiting ? (isRunning ? "en cours, limite la durée" : "non atteinte, la plus lente")
                            : (isRunning ? "en cours" : "non atteinte"))
                            .fontWeight(band == limiting && !reached ? .semibold : .regular)
                    }
                    .foregroundStyle(band.isSignificant ? .primary : .secondary)
                }
            }
            .monospacedDigit()
            Text("Le spectre est découpé en huit bandes de même largeur logarithmique. Le fond est stable quand le taux de chaque bande qui compte est connu à la précision demandée. L'échelle va du double de l'objectif, à gauche, à zéro, à droite ; le trait marque l'objectif. L'exigence se règle dans Réglages › Mesure.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Fit

/// The search for one source, drawn: the verdict in a sentence, the signal next to Currie's limits, and
/// each fitted line with what the fit leaves over.
struct FitView: View {
    let model: AppModel
    @State private var selectedLine: GammaLine.ID?
    @AppStorage(PlotTheme.key) private var theme = PlotTheme.instrument

    var body: some View {
        if let search = model.sourceSearch, let main = search.fits.first {
            let fit = search.fits.first { $0.id == selectedLine } ?? main
            VStack(alignment: .leading, spacing: 14) {
                verdict(search, main: main)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("Ajustement").font(.title3.weight(.semibold))
                    Picker("Raie", selection: Binding(get: { fit.id }, set: { selectedLine = $0 })) {
                        ForEach(search.fits) { Text("\(Format.number($0.line.energy, digits: 0)) keV").tag($0.id) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Text("\(fit.line.emitter) · \(Format.number(fit.area, digits: 0)) ± \(Format.number(fit.sigma, digits: 0)) coups · \(Format.number(fit.significance, digits: 1)) σ")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                if fit.points.isEmpty {
                    Text("Pas de tracé pour cette raie.").foregroundStyle(.secondary)
                } else {
                    plots(fit)
                }
            }
            .padding(16)
        } else {
            Text(model.displayedSpectrum == nil ? "En attente du spectre." : "Aucune raie de cette source n'est dans la plage d'énergie du détecteur.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func verdict(_ search: SourceSearch, main: LineFit) -> some View {
        let z = search.combinedSignificance
        let title = z >= 3 ? String(localized: "détecté") : z >= 1.645 ? String(localized: "indice") : String(localized: "non détecté")
        let full = max(main.area + main.sigma, main.detectionLimit) * 1.08
        return HStack(alignment: .lastTextBaseline, spacing: 28) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Nucléide cherché : \(search.source.id) · \(Format.clock(search.duration)) de comptage\(model.activeBackground != nil ? String(localized: " · fond soustrait") : "")")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                (Text("\(search.source.id) ").fontWeight(.light) + Text(title).fontWeight(.semibold) + Text(", \(Format.number(z, digits: 1)) σ").fontWeight(.light))
                    .font(.system(size: 30))
                    .monospacedDigit()
            }
            .fixedSize()
            VStack(alignment: .leading, spacing: 5) {
                ScaleTrack(tick: main.decisionThreshold / full, dot: max(main.area, 0) / full, dotColor: Theme.trace, spread: main.sigma / full)
                    .overlay(alignment: .leading) {
                        GeometryReader { geometry in
                            Rectangle().fill(.secondary)
                                .frame(width: 1.5)
                                .offset(x: min(main.detectionLimit / full, 1) * (geometry.size.width - 8) + 4 - 0.75)
                        }
                    }
                Text("Raie de \(Format.number(main.line.energy, digits: 0)) keV : seuil de décision \(Format.number(main.decisionThreshold, digits: 0)) · limite de détection \(Format.number(main.detectionLimit, digits: 0)) · signal net \(Format.number(main.area, digits: 0)) ± \(Format.number(main.sigma, digits: 0)) coups")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .help("Les deux traits sont le seuil de décision et la limite de détection de Currie ; le point est le signal net, avec son incertitude.")
            }
        }
    }

    private func plots(_ fit: LineFit) -> some View {
        let domain = (fit.points.first?.energy ?? 0)...(fit.points.last?.energy ?? 1)
        let ink: Color = theme.colorScheme == .light ? .black : theme.colorScheme == .dark ? .white : .primary
        let stack = VStack(spacing: 6) {
            Chart {
                ForEach(fit.points, id: \.energy) { point in
                    LineMark(x: .value("Énergie", point.energy), y: .value("Coups", point.continuum), series: .value("Courbe", "continuum"))
                        .foregroundStyle(theme.backgroundCurve)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    LineMark(x: .value("Énergie", point.energy), y: .value("Coups", point.model), series: .value("Courbe", "ajustement"))
                        .foregroundStyle(theme.trace)
                        .interpolationMethod(.catmullRom)
                    PointMark(x: .value("Énergie", point.energy), y: .value("Coups", point.value))
                        .symbolSize(18)
                        .foregroundStyle(ink)
                }
                RuleMark(x: .value("Raie", fit.line.energy))
                    .foregroundStyle(theme.trace.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
            .chartXScale(domain: domain)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .trailing) { value in
                    AxisGridLine()
                    AxisValueLabel { label(value) }
                }
            }
            .chartYAxisLabel(model.activeBackground != nil ? "coups nets par canal" : "coups par canal")
            .frame(minHeight: 180, maxHeight: .infinity)

            Chart {
                RuleMark(y: .value("Zéro", 0)).foregroundStyle(Color.gray)
                ForEach(fit.points, id: \.energy) { point in
                    PointMark(x: .value("Énergie", point.energy), y: .value("Résidu", min(max(point.residual, -4), 4)))
                        .symbolSize(18)
                        .foregroundStyle(ink)
                }
            }
            .chartXScale(domain: domain)
            .chartYScale(domain: -4...4)
            .chartYAxis {
                AxisMarks(position: .trailing, values: [-3.0, 0, 3]) { value in
                    AxisGridLine()
                    AxisValueLabel { label(value) }
                }
            }
            .chartXAxisLabel("Énergie (keV)")
            .chartYAxisLabel("résidus (σ)")
            .frame(height: 140)
        }
        return Group {
            if let ground = theme.ground {
                stack
                    .padding(10)
                    .background(ground, in: RoundedRectangle(cornerRadius: 8))
                    .overlay { if theme == .paper { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) } }
                    .environment(\.colorScheme, theme.colorScheme ?? .dark)
            } else {
                stack
            }
        }
    }

    /// The same width for the labels of both charts, so that their plot areas line up.
    @ViewBuilder
    private func label(_ value: AxisValue) -> some View {
        if let number = value.as(Double.self) {
            Text(Format.number(number, digits: 0)).monospacedDigit().frame(width: 48, alignment: .leading)
        }
    }
}
