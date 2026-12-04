import RadiacodeKit
import SwiftUI

/// What the spectrum chart draws, prepared from the model and the display options.
@MainActor
struct SpectrumPlot {
    struct Point: Identifiable {
        let channel: Int
        let energy: Double
        let value: Double
        var id: Int { channel }
    }

    struct Marker: Identifiable {
        let peak: Peak
        let value: Double // height of the plotted curve at the peak
        let color: Color? // the source's colour when the peak belongs to a probable source
        /// Whether the nuclide is written above the marker. Among peaks too close for their labels to fit side
        /// by side, only the most significant is named; the others keep their marker, and zooming names them.
        var isLabelled = true
        var id: Int { peak.id }
    }

    struct Reference: Identifiable {
        let line: GammaLine
        let color: Color
        var id: String { line.id }
    }

    var points: [Point] = []
    var background: [Point] = []
    var continuum: [Point] = []
    var markers: [Marker] = []
    var references: [Reference] = []
    var domain: ClosedRange<Double> = 0...1

    static let maximumMarkers = 16

    init(spectrum: Spectrum, model: AppModel, overlay: Spectrum?, smoothing: SmoothingLevel, scale: SpectrumScale, continuumMode: ContinuumMode = .hidden, sharpen: Bool = false, showPeaks: Bool, zoom: ClosedRange<Double>?) {
        let full = spectrum.energyRange
        domain = zoom ?? max(0, full.lowerBound)...max(full.upperBound, full.lowerBound + 1)

        var values = Self.withoutOverflow(spectrum.netCounts(subtracting: model.activeBackground).values)
        if sharpen { values = Deconvolution.sharpen(values, calibration: spectrum) }
        values = Smoothing.gaussian(values, sigma: smoothing.sigma)
        if continuumMode != .hidden {
            let estimate = Continuum.snip(values, calibration: spectrum)
            if continuumMode == .removed {
                values = zip(values, estimate).map { $0 - $1 }
            } else {
                continuum = Self.points(estimate, spectrum, in: domain)
            }
        }
        if scale == .squareRoot { values = values.map { max($0, 0) } } // no square root below zero
        points = Self.points(values, spectrum, in: domain)

        if let overlay, spectrum.backgroundMismatch(with: overlay) == nil {
            let factor = spectrum.duration / overlay.duration
            // The reference is drawn at least lightly smoothed: it is a shape to compare against, and its raw
            // channel-to-channel noise would hide the measurement drawn over it. The analysis never sees this.
            background = Self.points(Smoothing.gaussian(Self.withoutOverflow(overlay.counts.map { Double($0) * factor }), sigma: max(smoothing.sigma, 1.5)), spectrum, in: domain)
        }

        if showPeaks {
            let probable = model.probableSources
            markers = model.analysis.peaks
                .filter { domain.contains($0.energy) }
                .sorted { $0.significance > $1.significance }
                .prefix(Self.maximumMarkers)
                .map { peak in
                    let source = peak.assignment?.sourceID
                    let color = source.flatMap { probable.contains($0) ? model.color(for: $0) : nil }
                    return Marker(peak: peak, value: values[peak.channel], color: color)
                }
                .sorted { $0.peak.energy < $1.peak.energy }
            let reach = (domain.upperBound - domain.lowerBound) / 16 // about the width of a label
            for index in markers.indices {
                markers[index].isLabelled = !markers.contains {
                    $0.peak.significance > markers[index].peak.significance && abs($0.peak.energy - markers[index].peak.energy) < reach
                }
            }
        }

        references = model.referenceSources.sorted().flatMap { id in
            (GammaLibrary.source(id: id)?.lines ?? [])
                .filter { domain.contains($0.energy) }
                .map { Reference(line: $0, color: model.color(for: id)) }
        }
    }

    /// The last channel collects every count above the range. It is never drawn, but smoothing would spread it
    /// into its neighbours as a spike at the right edge: it takes its neighbour's value before smoothing.
    private static func withoutOverflow(_ values: [Double]) -> [Double] {
        guard values.count > 1 else { return values }
        var values = values
        values[values.count - 1] = values[values.count - 2]
        return values
    }

    private static func points(_ values: [Double], _ spectrum: Spectrum, in domain: ClosedRange<Double>) -> [Point] {
        // The last channel collects everything above the range: it is not part of the spectrum.
        values.indices.dropLast().compactMap { channel in
            let energy = spectrum.energy(ofChannel: channel)
            return domain.contains(energy) ? Point(channel: channel, energy: energy, value: values[channel]) : nil
        }
    }
}

/// Frame of the spectrum chart's plot area in `SpectrumSection.coordinateSpace`, so the spectrogram lines up with it.
struct PlotFrameKey: PreferenceKey {
    static let defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

struct SpectrumSection: View {
    /// How much the section shows: the essentials, everything, or what the detection workspace needs.
    enum Mode { case simple, advanced, detection }

    @Bindable var model: AppModel
    var mode = Mode.advanced
    @Binding var selectedPeak: Peak.ID?
    @Binding var zoom: ClosedRange<Double>?
    let showBackground: Bool

    @AppStorage("spectrumStyle") private var style = SpectrumStyle.area
    @AppStorage("spectrumScale") private var scale = SpectrumScale.logarithmic
    @AppStorage("smoothingLevel") private var smoothing = SmoothingLevel.none
    @AppStorage("showPeaks") private var showPeaks = true
    @AppStorage("showSpectrogram") private var showSpectrogram = true
    @AppStorage("continuumMode") private var continuumMode = ContinuumMode.hidden
    @AppStorage(PlotTheme.key) private var theme = PlotTheme.instrument
    @AppStorage("sharpenPeaks") private var sharpen = false
    @State private var plotFrame = CGRect.zero

    static let coordinateSpace = "spectrum-section"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let candidate = model.referenceCandidate {
                HStack(spacing: 6) {
                    Label("Piste par comparaison · \(candidate.name)", systemImage: "waveform")
                        .font(.callout.weight(.medium))
                    Text(candidate.origin.title).font(.caption).foregroundStyle(.secondary)
                    InfoButton(title: String(localized: "Comparaison spectrale"), text: Explain.referenceCandidate)
                }
            }
            SpectrumControls(model: model, mode: mode).equatable()
            if let progress = model.acquisitionProgress {
                AcquisitionBanner(progress: progress, label: model.acquisitionLabel, onCancel: model.cancelBackgroundAcquisition)
            }
            if let spectrum = model.displayedSpectrum {
                let overlay = showBackground && !model.subtractBackground ? model.compatibleBackground : nil
                let plot = SpectrumPlot(spectrum: spectrum, model: model, overlay: overlay, smoothing: smoothing, scale: scale, continuumMode: mode == .simple ? .hidden : continuumMode, sharpen: mode != .simple && sharpen, showPeaks: showPeaks, zoom: zoom)
                SpectrumChart(
                    plot: plot,
                    model: model,
                    selectedPeak: model.analysis.peaks.first { $0.id == selectedPeak },
                    style: style,
                    scale: scale,
                    bands: mode == .detection ? detectionBands : [],
                    onZoom: { zoom = $0 },
                    onResetZoom: { zoom = nil }
                )
                .frame(minHeight: 220, idealHeight: 360, maxHeight: .infinity)
                if showSpectrogram, mode == .advanced, model.openedSample == nil {
                    SpectrogramView(
                        slices: model.slices,
                        calibration: spectrum,
                        domain: plot.domain,
                        plotSpan: plotFrame.minX...max(plotFrame.maxX, plotFrame.minX + 1),
                        ground: theme.spectrogramGround,
                        onClear: model.clearSpectrogram
                    )
                    .frame(height: 150)
                }
            } else {
                ContentUnavailableView(
                    "Pas encore de spectre",
                    systemImage: "waveform.path.ecg",
                    description: Text("Branchez le Radiacode en USB avec un câble de données : le spectre s'affichera ici.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .coordinateSpace(.named(Self.coordinateSpace))
        .onPreferenceChange(PlotFrameKey.self) { plotFrame = $0 }
    }

    /// One band of ±1 FWHM around each line fitted for the searched source.
    private var detectionBands: [ClosedRange<Double>] {
        (model.sourceSearch?.fits ?? []).map { fit in
            let fwhm = GammaLibrary.fwhm(at: fit.line.energy)
            return (fit.line.energy - fwhm)...(fit.line.energy + fwhm)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("Spectre gamma").font(.title3.weight(.semibold)).lineLimit(1).fixedSize()
            InfoButton(title: String(localized: "Lire un spectre gamma"), text: Explain.spectrum)
            if let spectrum = model.displayedSpectrum {
                if model.spectrumMode == .recent {
                    Chip(text: String(localized: "récent · \(RecentWindow.title(model.recentWindow))"), tint: .orange)
                        .help(RecentWindow.explanation(model.recentWindow))
                } else {
                    Chip(text: Format.clock(spectrum.duration))
                        .help("Durée du spectre cumulé")
                }
                Chip(text: String(localized: "\(spectrum.total.formatted()) coups"))
                Chip(text: String(localized: "\(Format.number(spectrum.countRate, digits: 1)) cps"))
                    .help("Taux de comptage moyen du spectre affiché")
            }
            if let opened = model.openedSample {
                Chip(text: String(localized: "fichier « \(opened.name) »"), tint: .orange)
                    .help("Échantillon enregistré le \(opened.savedAt.formatted(date: .long, time: .shortened)). La mesure en direct continue sans être affichée.")
            }
            if mode != .simple, sharpen {
                Chip(text: String(localized: "pics affinés"), tint: .accentColor)
                    .help("Tracé déconvolué : une vue, pas une mesure. Les pics et les sources sont toujours cherchés dans le spectre tel qu'il est compté.")
            }
            if let fit = model.calibrationFit {
                Chip(text: String(localized: "étalonnage corrigé"), tint: .accentColor)
                    .help("Étalonnage ajusté sur \(fit.anchors.count) raies identifiées : écart moyen ramené de \(Format.number(fit.rmsBefore, digits: 1)) à \(Format.number(fit.rmsAfter, digits: 1)) keV. Rien n'est écrit dans l'appareil.")
            }
            if let background = model.activeBackground {
                Chip(text: String(localized: "Fond soustrait"), tint: .accentColor)
                    .help("Le bruit de fond enregistré (\(Format.duration(background.duration))) est retiré, ramené à la durée du spectre : le tracé montre les coups nets.")
            } else if let mismatch = model.backgroundMismatch, model.subtractBackground || showBackground {
                Text(mismatch.explanation).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if mode != .simple, continuumMode == .shown {
                Legend(color: theme.continuum, text: "Continuum", dashed: true)
            } else if mode != .simple, continuumMode == .removed {
                Chip(text: String(localized: "Continuum retiré"), tint: .secondary)
            }
            if model.canUseBackground, showBackground, !model.subtractBackground {
                Legend(color: theme.backgroundCurve, text: String(localized: "Bruit de fond"), dashed: false)
                    .help("Le bruit de fond enregistré, ramené à la durée du spectre et légèrement lissé")
            }
            if zoom != nil {
                Button("Tout afficher", systemImage: "arrow.up.left.and.arrow.down.right") { zoom = nil }
                    .buttonStyle(.link)
            } else {
                // The hint gives way, whole, when the row runs out of room, rather than ending in an ellipsis.
                ViewThatFits(in: .horizontal) {
                    Text("Survol : identification · glisser : zoom · double-clic : tout afficher")
                    Text("Glisser : zoom · double-clic : tout afficher")
                    Color.clear.frame(width: 0, height: 0)
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .layoutPriority(-1)
            }
        }
    }

}

private struct AcquisitionBanner: View {
    let progress: Double
    let label: String
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "hourglass").foregroundStyle(Color.accentColor)
            Text("Mesure du bruit de fond").fontWeight(.semibold)
            ProgressView(value: progress).frame(maxWidth: 320)
            Text(label)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Spacer()
            Button("Annuler", action: onCancel)
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct Chip: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        // Plain figures: the units say what each one is, an icon in front of every number only adds clutter.
        Text(text)
            .font(.callout)
            .lineLimit(1)
            .monospacedDigit()
            .foregroundStyle(tint)
    }
}

private struct Legend: View {
    let color: Color
    let text: String
    /// A dashed line (the continuum), or a filled shape with its edge (the background), as each is drawn.
    let dashed: Bool

    var body: some View {
        HStack(spacing: 6) {
            ZStack(alignment: .top) {
                if !dashed {
                    Rectangle().fill(color.opacity(0.3)).frame(width: 18, height: 8).offset(y: 3)
                }
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 3))
                    path.addLine(to: CGPoint(x: 18, y: 3))
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: dashed ? [3, 3] : []))
            }
            .frame(width: 18, height: 11, alignment: .top)
            Text(text).lineLimit(1).fixedSize().font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The row of settings above the spectrum. A view of its own, compared by `mode` alone, so that the spectrum
/// arriving every second does not rebuild it: a rebuilt menu closes under the pointer.
///
/// Its content never depends on a choice made in it: the window of the recent spectrum stays in place, disabled,
/// while the accumulated spectrum is shown. A control that appeared on click pushed its neighbours along and
/// could send the last of them onto a second row. The row still wraps if the window is narrower than planned.
private struct SpectrumControls: View, Equatable {
    @Bindable var model: AppModel
    let mode: SpectrumSection.Mode

    @AppStorage("spectrumStyle") private var style = SpectrumStyle.area
    @AppStorage("spectrumScale") private var scale = SpectrumScale.logarithmic
    @AppStorage("smoothingLevel") private var smoothing = SmoothingLevel.none
    @AppStorage("showPeaks") private var showPeaks = true
    @AppStorage("showSpectrogram") private var showSpectrogram = true
    @AppStorage("continuumMode") private var continuumMode = ContinuumMode.hidden
    @AppStorage(PlotTheme.key) private var theme = PlotTheme.instrument
    @AppStorage("showGrid") private var showGrid = true
    @AppStorage("sharpenPeaks") private var sharpen = false

    static func == (a: Self, b: Self) -> Bool { a.mode == b.mode && a.model === b.model }

    var body: some View {
        FlowLayout(spacing: 14) {
            Toggle("Inférence spectrale", isOn: $model.referenceInferenceEnabled)
                .toggleStyle(.switch)
                .fixedSize()
            HStack(spacing: 12) {
                Picker("Spectre", selection: $model.spectrumMode) {
                    ForEach(AppModel.SpectrumMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(model.openedSample != nil)
                .help("Cumulé : depuis la dernière réinitialisation. Récent : seulement les dernières secondes, pour chercher une source en se déplaçant.")
                Picker("Fenêtre", selection: $model.recentWindow) {
                    ForEach(RecentWindow.choices, id: \.self) { Text(RecentWindow.title($0)).tag($0) }
                }
                .disabled(model.spectrumMode != .recent)
                .help("Durée couverte par le spectre récent")
            }
            .fixedSize()

            // Every control keeps its label. The row may take two lines in a narrow window, but only the window's
            // width decides that: no control appears or disappears on a click.
            if mode == .advanced {
                Picker("Style", selection: $style) {
                    ForEach(SpectrumStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .help("Style du tracé")
            }

            Picker("Échelle", selection: $scale) {
                ForEach(SpectrumScale.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .help("Échelle verticale : linéaire, racine carrée ou logarithmique")

            if mode != .simple {
                Picker("Lissage", selection: $smoothing) {
                    ForEach(SmoothingLevel.allCases) { Text($0.title).tag($0) }
                }
                .fixedSize()
                .help("Lissage gaussien de l'affichage (la détection des pics n'en dépend pas)")
            }
            Menu("Affichage") {
                Toggle("Marqueurs des pics", isOn: $showPeaks)
                Toggle("Grille", isOn: $showGrid)
                if mode == .advanced {
                    Toggle("Spectrogramme", isOn: $showSpectrogram)
                }
                if mode != .simple {
                    Picker("Continuum (SNIP)", selection: $continuumMode) {
                        ForEach(ContinuumMode.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Affiner les pics (déconvolution)", isOn: $sharpen)
                }
                Divider()
                Picker("Thème du spectre", selection: $theme) {
                    ForEach(PlotTheme.allCases) { Text($0.title).tag($0) }
                }
            }
            .fixedSize()
            .help("Ce que le graphique affiche")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .toggleStyle(.checkbox)
        .controlSize(.small)
    }
}

/// Lengths offered for the recent spectrum.
enum RecentWindow {
    static let choices: [TimeInterval] = [10, 30, 60, 300]

    static func title(_ seconds: TimeInterval) -> String {
        seconds < 60 ? "\(Int(seconds)) s" : "\(Int(seconds / 60)) min"
    }

    /// Why a result computed on the recent spectrum moves from one second to the next.
    static func explanation(_ seconds: TimeInterval) -> String {
        String(localized: "Spectre récent : seule la dernière fenêtre de \(title(seconds)) est analysée. Elle contient peu de coups, et le résultat varie d'une seconde à l'autre. Passez en Cumulé pour une identification stable.")
    }
}
