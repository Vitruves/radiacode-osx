import Charts
import RadiacodeKit
import SwiftUI

/// Decay information for one parent nuclide: activities over time, the decay chain, and a calculator.
struct NuclideView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case activity, chain, calculator
        var id: Self { self }

        var title: String {
            switch self {
            case .activity: String(localized: "Activité dans le temps")
            case .chain: String(localized: "Chaîne de désintégration")
            case .calculator: String(localized: "Calculateur")
            }
        }
    }

    @Bindable var model: AppModel
    /// Shown when the view sits in the main window: opens it in a window of its own.
    var onDetach: (() -> Void)?
    @AppStorage("nuclideTab") private var tab = Tab.chain

    var body: some View {
        let parent = DecayLibrary.nuclide(model.selectedNuclide) ?? DecayLibrary.parents[0]
        let chain = DecayLibrary.chain(from: parent.id)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                NuclidePickerButton(selection: $model.selectedNuclide)
                Text("demi-vie \(Format.span(parent.halfLife ?? 0))")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Spacer()
                Picker("Vue", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                if let onDetach {
                    Button("Ouvrir dans une fenêtre", systemImage: "macwindow.on.rectangle", action: onDetach)
                        .labelStyle(.iconOnly)
                        .help("Ouvrir les nucléides dans une fenêtre à part")
                }
            }
            .padding(12)
            Divider()
            switch tab {
            case .activity: ActivityChart(parent: parent, chain: chain)
            case .chain: ChainPanel(model: model, parent: parent, chain: chain)
            case .calculator: ActivityCalculator(parent: parent, chain: chain)
            }
        }
    }
}

// MARK: - Activity over time

private struct ActivityChart: View {
    enum Span: String, CaseIterable, Identifiable {
        case descendants, parent, hour, day, month, year, century
        var id: Self { self }

        var title: String {
            switch self {
            case .descendants: String(localized: "Croissance des descendants")
            case .parent: String(localized: "Décroissance du parent")
            case .hour: String(localized: "1 heure")
            case .day: String(localized: "1 jour")
            case .month: String(localized: "30 jours")
            case .year: "1 an"
            case .century: String(localized: "100 ans")
            }
        }
    }

    struct Series: Identifiable {
        struct Point: Identifiable {
            let id: Int
            let time: Double // in the chart's unit
            let value: Double // % of the parent's initial activity
        }

        let id: String
        var points: [Point]
    }

    let parent: Nuclide
    let chain: [Nuclide]
    @AppStorage("activitySpan") private var span = Span.descendants
    @AppStorage("activityLog") private var logScale = false
    @AppStorage("activityTotal") private var showTotal = true
    @AppStorage("showGrid") private var showGrid = true

    private static let year = 365.25 * 86400.0
    private static let samples = 240
    private static let floor = 1e-4 // %, lowest value drawn

    var body: some View {
        let seconds = duration
        let unit = Self.unit(for: seconds)
        let series = Self.series(parent: parent, duration: seconds, unit: unit.seconds)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                Picker("Durée", selection: $span) {
                    ForEach(Span.allCases) { Text($0.title).tag($0) }
                }
                .fixedSize()
                Text("sur \(Format.span(seconds))").foregroundStyle(.secondary).monospacedDigit()
                Toggle("Échelle log", isOn: $logScale)
                Toggle("Activité totale", isOn: $showTotal)
                Toggle("Grille", isOn: $showGrid)
                Spacer()
                InfoButton(title: String(localized: "Activité et équilibre"), text: Explain.activity)
            }
            .toggleStyle(.checkbox)
            .controlSize(.small)

            Chart {
                ForEach(series.filter { $0.id != "Total" }) { item in
                    ForEach(item.points) { point in
                        LineMark(x: .value("Temps", point.time), y: .value("Activité", point.value), series: .value("Nucléide", item.id))
                            .foregroundStyle(by: .value("Nucléide", item.id))
                            .lineStyle(StrokeStyle(lineWidth: item.id == parent.id ? 2.2 : 1.4))
                    }
                }
                if showTotal, let total = series.first(where: { $0.id == "Total" }) {
                    ForEach(total.points) { point in
                        LineMark(x: .value("Temps", point.time), y: .value("Activité", point.value), series: .value("Nucléide", "Total"))
                            .foregroundStyle(Color.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                    }
                }
            }
            .chartYScale(type: logScale ? .log : .linear)
            .chartXAxis {
                AxisMarks {
                    if showGrid { AxisGridLine() }
                    AxisTick()
                    AxisValueLabel()
                }
            }
            .chartYAxis {
                AxisMarks {
                    if showGrid { AxisGridLine() }
                    AxisTick()
                    AxisValueLabel()
                }
            }
            .chartXAxisLabel("Temps (\(unit.name))", alignment: .trailing)
            .chartYAxisLabel("Activité, en % de l'activité initiale de \(parent.id)")
            .chartLegend(position: .trailing, alignment: .top)
            .accessibilityLabel("Activité des membres de la chaîne de \(parent.id) dans le temps")

            if showTotal {
                Text("Tirets : somme des activités de toute la chaîne.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
    }

    /// Time span of the chart, in seconds.
    private var duration: TimeInterval {
        let half = parent.halfLife ?? 1
        switch span {
        case .descendants:
            // Long enough for the longest-lived descendant shorter than the parent to grow in.
            let shorter = chain.dropFirst().compactMap(\.halfLife).filter { $0 < half }
            return shorter.max().map { min(8 * $0, 6 * half) } ?? 5 * half
        case .parent: return 5 * half
        case .hour: return 3600
        case .day: return 86400
        case .month: return 30 * 86400
        case .year: return Self.year
        case .century: return 100 * Self.year
        }
    }

    private static func unit(for duration: TimeInterval) -> (name: String, seconds: Double) {
        switch duration {
        case ..<300: (String(localized: "secondes"), 1)
        case ..<18000: (String(localized: "minutes"), 60)
        case ..<(4 * 86400): (String(localized: "heures"), 3600)
        case ..<(3 * year): (String(localized: "jours"), 86400)
        default: (String(localized: "années"), year)
        }
    }

    private static func series(parent: Nuclide, duration: TimeInterval, unit: Double) -> [Series] {
        var byID: [String: Series] = [:]
        var total = Series(id: "Total", points: [])
        for index in 0...samples {
            let time = duration * Double(index) / Double(samples)
            let activities = DecayLibrary.activities(from: parent.id, after: time)
            for (id, value) in activities where value * 100 >= floor {
                byID[id, default: Series(id: id, points: [])].points.append(.init(id: index, time: time / unit, value: value * 100))
            }
            total.points.append(.init(id: index, time: time / unit, value: activities.values.reduce(0, +) * 100))
        }
        let order = DecayLibrary.chain(from: parent.id).map(\.id)
        return order.compactMap { byID[$0] } + [total]
    }
}

// MARK: - Decay chain

private struct ChainPanel: View {
    let model: AppModel
    let parent: Nuclide
    let chain: [Nuclide]
    @State private var selected: String?

    var body: some View {
        let current = chain.first { $0.id == selected } ?? parent
        // Nuclides whose lines are attributed to an identified source in the measured spectrum.
        let seen = Set(model.analysis.peaks.filter(\.isConfirmed).compactMap { $0.assignment?.emitter })
        // A member that feeds a seen nuclide must be there too, even if it emits nothing the detector sees.
        let inferred = Set(chain.filter { nuclide in
            !seen.contains(nuclide.id) && DecayLibrary.chain(from: nuclide.id).dropFirst().contains { seen.contains($0.id) }
        }.map(\.id))
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    LegendSwatch(color: Theme.trace, text: "α")
                    LegendSwatch(color: .blue, text: "β⁻")
                    LegendSwatch(color: .secondary, text: String(localized: "autre"))
                    if !seen.isEmpty {
                        Label("vu dans le spectre", systemImage: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                        Label("présence déduite", systemImage: "checkmark.seal")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("Ce nucléide alimente un nucléide vu dans le spectre : il est forcément présent, même s'il n'émet pas de gamma mesurable.")
                    }
                    Spacer()
                    InfoButton(title: String(localized: "Lire la chaîne"), text: Explain.decayChain)
                }
                ChainDiagram(chain: chain, selected: current.id, seen: seen, inferred: inferred) { selected = $0 }
                HStack {
                    Text("↑ numéro atomique croissant")
                    Spacer()
                    Text("masse décroissante →")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(16)
            Divider()
            NuclideDetails(nuclide: current, isSeen: seen.contains(current.id), isInferred: inferred.contains(current.id))
                .frame(width: 320)
        }
        .onChange(of: parent.id) { selected = nil }
    }
}

private struct LegendSwatch: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Rectangle().fill(color).frame(width: 16, height: 2)
            Text(text).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Nuclides laid out as in a chart of nuclides read sideways: one column per mass number (heaviest on the
/// left), one row per atomic number (highest at the top). An alpha decay steps right and down, a beta
/// decay straight up.
private struct ChainDiagram: View {
    let chain: [Nuclide]
    let selected: String
    let seen: Set<String>
    let inferred: Set<String>
    let onSelect: (String) -> Void

    private static let nodeHeight: CGFloat = 56

    /// The two strongest gamma lines of a nuclide, e.g. "γ 583 · 2615 keV"; nil when it has none.
    private static func gammaCaption(_ id: String) -> String? {
        let lines = GammaLibrary.lines.filter { $0.emitter == id }.sorted { $0.intensity > $1.intensity }.prefix(2).sorted { $0.energy < $1.energy }
        guard !lines.isEmpty else { return nil }
        return "γ " + lines.map { Format.number($0.energy, digits: 0) }.joined(separator: " · ") + " keV"
    }

    var body: some View {
        // A metastable state gets its own column, before its ground state.
        let columnKey = { (nuclide: Nuclide) in nuclide.massNumber * 2 + (nuclide.id.hasSuffix("m") ? 1 : 0) }
        let columns = Array(Set(chain.map(columnKey))).sorted(by: >)
        let rows = Array(Set(chain.map(\.atomicNumber))).sorted(by: >)
        GeometryReader { geometry in
            let cell = CGSize(width: geometry.size.width / CGFloat(columns.count), height: geometry.size.height / CGFloat(max(rows.count, 2)))
            let node = CGSize(width: min(128, cell.width - 14), height: Self.nodeHeight)
            let centre = { (nuclide: Nuclide) -> CGPoint in
                CGPoint(
                    x: (CGFloat(columns.firstIndex(of: columnKey(nuclide)) ?? 0) + 0.5) * cell.width,
                    y: (CGFloat(rows.firstIndex(of: nuclide.atomicNumber) ?? 0) + 0.5) * cell.height
                )
            }
            ZStack {
                Canvas { context, _ in
                    for nuclide in chain {
                        for decay in nuclide.decays {
                            guard let daughter = chain.first(where: { $0.id == decay.daughter }) else { continue }
                            let color: Color = switch decay.mode {
                            case .alpha: Theme.trace
                            case .betaMinus: .blue
                            default: .secondary
                            }
                            Self.arrow(from: centre(nuclide), to: centre(daughter), node: node, color: color, in: &context)
                        }
                    }
                }
                ForEach(chain) { nuclide in
                    Button { onSelect(nuclide.id) } label: {
                        VStack(spacing: 1) {
                            HStack(spacing: 4) {
                                Text(nuclide.id).fontWeight(.semibold).monospacedDigit()
                                if seen.contains(nuclide.id) {
                                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green).font(.caption2)
                                } else if inferred.contains(nuclide.id) {
                                    Image(systemName: "checkmark.seal").foregroundStyle(.secondary).font(.caption2)
                                }
                            }
                            .font(.callout)
                            Text(ElementNames.fullName(of: nuclide)).font(.caption2)
                            Text(Self.gammaCaption(nuclide.id) ?? (nuclide.isStable ? String(localized: "stable") : String(localized: "pas de γ")))
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                        .frame(width: node.width, height: node.height)
                        .background(.background, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(nuclide.id == selected ? Color.accentColor : Color.secondary.opacity(nuclide.isStable ? 0.9 : 0.45),
                                              style: StrokeStyle(lineWidth: nuclide.id == selected ? 2 : 1, dash: nuclide.isStable ? [3, 2] : []))
                        )
                    }
                    .buttonStyle(.plain)
                    .position(centre(nuclide))
                    .help(nuclide.isStable ? "\(nuclide.id), stable" : "\(nuclide.id), demi-vie \(Format.span(nuclide.halfLife ?? 0))")
                }
            }
        }
        .frame(minHeight: 320)
    }

    /// A line between the edges of two node boxes, with an arrowhead at the daughter.
    private static func arrow(from start: CGPoint, to end: CGPoint, node: CGSize, color: Color, in context: inout GraphicsContext) {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > 1 else { return }
        // Fraction of the segment hidden under a node box at each end.
        let inset = min(abs(dx) > 0.5 ? (node.width / 2 + 3) / abs(dx) : .infinity, abs(dy) > 0.5 ? (node.height / 2 + 3) / abs(dy) : .infinity)
        guard inset < 0.5 else { return }
        let tail = CGPoint(x: start.x + dx * inset, y: start.y + dy * inset)
        let tip = CGPoint(x: end.x - dx * inset, y: end.y - dy * inset)
        var path = Path()
        path.move(to: tail)
        path.addLine(to: tip)
        let ux = dx / length, uy = dy / length
        for side in [-1.0, 1.0] {
            path.move(to: tip)
            path.addLine(to: CGPoint(x: tip.x - 8 * ux + side * 4 * uy, y: tip.y - 8 * uy - side * 4 * ux))
        }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
    }
}

private struct NuclideDetails: View {
    let nuclide: Nuclide
    let isSeen: Bool
    let isInferred: Bool

    var body: some View {
        let lines = GammaLibrary.lines.filter { $0.emitter == nuclide.id }.sorted { $0.intensity > $1.intensity }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(nuclide.id).font(.title2.bold())
                    Text(ElementNames.name(of: nuclide.symbol).capitalized).foregroundStyle(.secondary)
                }
                if isSeen {
                    Label("Vu dans le spectre mesuré", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                } else if isInferred {
                    Label("Présence déduite : il alimente un nucléide vu dans le spectre", systemImage: "checkmark.seal")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                    GridRow { Text("Numéro atomique").foregroundStyle(.secondary); Text("\(nuclide.atomicNumber)") }
                    GridRow { Text("Nombre de masse").foregroundStyle(.secondary); Text("\(nuclide.massNumber)") }
                    GridRow {
                        Text("Demi-vie").foregroundStyle(.secondary)
                        Text(nuclide.halfLife.map(Format.span) ?? String(localized: "stable"))
                    }
                }
                .monospacedDigit()

                if !nuclide.decays.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Désintégrations").font(.headline)
                        ForEach(nuclide.decays, id: \.daughter) { decay in
                            HStack(spacing: 6) {
                                Text(decay.mode.rawValue).fontWeight(.semibold).frame(width: 26, alignment: .leading)
                                Text("→ \(decay.daughter)")
                                Spacer()
                                Text("\(Format.number(decay.branching * 100, digits: decay.branching > 0.995 ? 0 : 2)) %")
                                    .foregroundStyle(.secondary)
                            }
                            .monospacedDigit()
                            .help("Désintégration \(decay.mode.name)")
                        }
                    }
                } else if !nuclide.isStable {
                    Text("La suite de la chaîne n'est pas détaillée dans la bibliothèque.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Raies gamma").font(.headline)
                    if lines.isEmpty {
                        Text(nuclide.isStable ? "Noyau stable : aucun rayonnement." : "Pas de raie gamma notable dans la bibliothèque : ce nucléide ne se voit pas directement au spectromètre.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(lines.prefix(12)) { line in
                        HStack {
                            Text("\(Format.number(line.energy, digits: 1)) keV")
                            Spacer()
                            Text("\(Format.number(line.intensity * 100, digits: 1)) %").foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                    }
                    if !lines.isEmpty {
                        Text("Intensité : photons émis pour 100 désintégrations de la source de la bibliothèque.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }
}

// MARK: - Calculator

private struct ActivityCalculator: View {
    enum Unit: String, CaseIterable, Identifiable {
        case minutes, hours, days, years
        var id: Self { self }

        var title: String {
            switch self {
            case .minutes: String(localized: "minutes")
            case .hours: String(localized: "heures")
            case .days: String(localized: "jours")
            case .years: String(localized: "ans")
            }
        }

        var seconds: Double {
            switch self {
            case .minutes: 60
            case .hours: 3600
            case .days: 86400
            case .years: 365.25 * 86400
            }
        }
    }

    let parent: Nuclide
    let chain: [Nuclide]
    @AppStorage("calculatorActivity") private var initial = 1000.0
    @AppStorage("calculatorElapsed") private var elapsed = 1.0
    @AppStorage("calculatorUnit") private var unit = Unit.years

    var body: some View {
        let activities = DecayLibrary.activities(from: parent.id, after: max(elapsed, 0) * unit.seconds)
        VStack(alignment: .leading, spacing: 14) {
            Text("Partant de \(parent.id) pur, quelle est l'activité de chaque membre de la chaîne après un temps donné ?")
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                TextField("Activité initiale", value: $initial, format: .number)
                    .frame(width: 110)
                    .multilineTextAlignment(.trailing)
                Text("Bq de \(parent.id), après")
                TextField("Temps écoulé", value: $elapsed, format: .number)
                    .frame(width: 90)
                    .multilineTextAlignment(.trailing)
                Picker("Unité", selection: $unit) {
                    ForEach(Unit.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            .textFieldStyle(.roundedBorder)

            Table(chain.filter { !$0.isStable }) {
                TableColumn("Nucléide") { Text($0.id).fontWeight($0.id == parent.id ? .semibold : .regular) }
                TableColumn("Demi-vie") { Text($0.halfLife.map(Format.span) ?? "") }
                TableColumn("Activité (Bq)") { nuclide in
                    Text(Format.significant((activities[nuclide.id] ?? 0) * initial)).monospacedDigit()
                }
                TableColumn("% du parent initial") { nuclide in
                    Text(Format.significant((activities[nuclide.id] ?? 0) * 100)).monospacedDigit()
                }
            }
            Text("Activité totale : \(Format.significant(activities.values.reduce(0, +) * initial)) Bq")
                .monospacedDigit()
        }
        .padding(16)
    }
}

// MARK: - Element names

enum ElementNames {
    private static let names: [String: String] = [
        "Na": "sodium", "Ne": "néon", "Ar": "argon", "K": "potassium", "Ca": "calcium", "Cr": "chrome", "Mn": "manganèse",
        "Fe": "fer", "Co": "cobalt", "Ni": "nickel", "Cu": "cuivre", "Zn": "zinc", "Sr": "strontium", "Y": "yttrium",
        "Zr": "zirconium", "Mo": "molybdène", "Tc": "technétium", "Ru": "ruthénium", "I": "iode", "Xe": "xénon",
        "Cs": "césium", "Ba": "baryum", "Sm": "samarium", "Eu": "europium", "Gd": "gadolinium", "Lu": "lutécium",
        "Hf": "hafnium", "Tl": "thallium", "Pb": "plomb", "Bi": "bismuth", "Po": "polonium", "Rn": "radon",
        "Fr": "francium", "Ra": "radium", "Ac": "actinium", "Th": "thorium", "Pa": "protactinium", "U": "uranium",
        "Np": "neptunium", "Am": "américium",
    ]

    /// The spelled-out name of a nuclide, e.g. "Radon 222" or "Baryum 137m".
    static func fullName(of nuclide: Nuclide) -> String {
        "\(name(of: nuclide.symbol).capitalized) \(nuclide.massNumber)\(nuclide.id.hasSuffix("m") ? "m" : "")"
    }

    static func name(of symbol: String) -> String { names[symbol].map { String(localized: String.LocalizationValue($0)) } ?? symbol }
}
