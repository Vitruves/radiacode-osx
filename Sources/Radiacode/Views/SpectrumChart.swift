import Charts
import RadiacodeKit
import SwiftUI

/// The spectrum curve with its identified peaks, reference lines, an optional background curve,
/// hover identification and drag-to-zoom.
struct SpectrumChart: View {
    let plot: SpectrumPlot
    let model: AppModel
    let selectedPeak: Peak?
    let style: SpectrumStyle
    let scale: SpectrumScale
    /// Energy bands to highlight (regions searched in the detection workspace).
    var bands: [ClosedRange<Double>] = []
    let onZoom: (ClosedRange<Double>) -> Void
    let onResetZoom: () -> Void

    @AppStorage(PlotTheme.key) private var theme = PlotTheme.instrument
    @AppStorage("showGrid") private var showGrid = true

    private var trace: Color { theme.trace }
    private var isNet: Bool { model.activeBackground != nil }

    var body: some View {
        if let ground = theme.ground {
            chart
                .padding(10)
                .background(ground, in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    // A light ground in a light window needs an edge to read as a panel.
                    if theme == .paper { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
                }
                .environment(\.colorScheme, theme.colorScheme ?? .dark)
        } else {
            chart
        }
    }

    private var chart: some View {
        Chart {
            ForEach(Array(bands.enumerated()), id: \.offset) { _, band in
                RectangleMark(xStart: .value("Début", band.lowerBound), xEnd: .value("Fin", band.upperBound))
                    .foregroundStyle(theme.continuum.opacity(0.14))
            }

            ForEach(plot.references) { reference in
                RuleMark(x: .value("Énergie", reference.line.energy))
                    .foregroundStyle(reference.color.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 3]))
                    .annotation(position: .top, alignment: .center, spacing: 2) {
                        Text(reference.line.emitter)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(reference.color)
                    }
            }

            // The saved background, as a soft filled shape under the measurement: a dashed line broke up into
            // hatching wherever the counts drop to zero, and read like noise rather than a reference.
            ForEach(plot.background) { point in
                AreaMark(x: .value("Énergie", point.energy), yStart: .value("Base", 0), yEnd: .value("Coups", point.value), series: .value("Courbe", "Fond"))
                    .foregroundStyle(theme.backgroundCurve.opacity(0.16))
                LineMark(x: .value("Énergie", point.energy), y: .value("Coups", point.value), series: .value("Courbe", "Fond"))
                    .foregroundStyle(theme.backgroundCurve.opacity(0.85))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }

            // Once the background is subtracted, zero is the line that matters: what lies above it is the sample.
            if isNet {
                RuleMark(y: .value("Zéro", 0))
                    .foregroundStyle(Color.primary.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }

            ForEach(plot.continuum) { point in
                LineMark(x: .value("Énergie", point.energy), y: .value("Coups", point.value), series: .value("Courbe", "Continuum"))
                    .foregroundStyle(theme.continuum)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [6, 3]))
            }

            ForEach(plot.points) { point in
                switch style {
                case .area:
                    AreaMark(x: .value("Énergie", point.energy), yStart: .value("Base", 0), yEnd: .value("Coups", point.value))
                        .foregroundStyle(LinearGradient(colors: [trace.opacity(0.35), trace.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Énergie", point.energy), y: .value("Coups", point.value), series: .value("Courbe", "Mesure"))
                        .foregroundStyle(trace)
                        .lineStyle(StrokeStyle(lineWidth: 1.3))
                case .line:
                    LineMark(x: .value("Énergie", point.energy), y: .value("Coups", point.value), series: .value("Courbe", "Mesure"))
                        .foregroundStyle(trace)
                        .lineStyle(StrokeStyle(lineWidth: 1.3))
                case .bars:
                    AreaMark(x: .value("Énergie", point.energy), yStart: .value("Base", 0), yEnd: .value("Coups", point.value))
                        .foregroundStyle(trace.opacity(0.35))
                        .interpolationMethod(.stepCenter)
                    LineMark(x: .value("Énergie", point.energy), y: .value("Coups", point.value), series: .value("Courbe", "Mesure"))
                        .foregroundStyle(trace)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .interpolationMethod(.stepCenter)
                case .dots:
                    PointMark(x: .value("Énergie", point.energy), y: .value("Coups", point.value))
                        .foregroundStyle(trace)
                        .symbolSize(7)
                }
            }

            if let selectedPeak, plot.domain.contains(selectedPeak.energy) {
                RuleMark(x: .value("Énergie", selectedPeak.energy))
                    .foregroundStyle(Color.primary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 6))
            }

            ForEach(plot.markers) { marker in
                if let color = marker.color {
                    PointMark(x: .value("Énergie", marker.peak.energy), y: .value("Coups", marker.value))
                        .symbol {
                            Image(systemName: "arrowtriangle.down.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(color)
                                .offset(y: -7)
                        }
                        .annotation(position: .top, spacing: 10) {
                            IdentifiedPeakLabel(peak: marker.peak, color: color)
                        }
                } else {
                    PointMark(x: .value("Énergie", marker.peak.energy), y: .value("Coups", marker.value))
                        .symbol(Circle().strokeBorder(lineWidth: 1.5))
                        .symbolSize(40)
                        .foregroundStyle(Color.secondary)
                        .annotation(position: .top, spacing: 3) {
                            Text("\(Format.number(marker.peak.energy, digits: 0))")
                                .font(.system(size: 9).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                }
            }
        }
        .chartXScale(domain: plot.domain)
        .chartYScale(type: scale.scaleType)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 14)) {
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
        .chartXAxisLabel("Énergie (keV)", alignment: .trailing)
        .chartYAxisLabel(isNet ? "Coups nets par canal (fond soustrait)" : "Coups par canal")
        .accessibilityLabel(isNet ? "Spectre gamma, fond soustrait" : "Spectre gamma")
        .chartOverlay { proxy in
            SpectrumInteractionLayer(proxy: proxy, points: plot.points, model: model, onZoom: onZoom, onResetZoom: onResetZoom)
        }
    }
}

/// Label above a peak attributed to a probable source: nuclide and energy in the source's colour.
private struct IdentifiedPeakLabel: View {
    let peak: Peak
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Text(peak.assignment?.emitter ?? "")
                .fontWeight(.bold)
            Text(Format.number(peak.energy, digits: 0))
                .monospacedDigit()
                .opacity(0.85)
        }
        .font(.system(size: 10))
        .foregroundStyle(color)
    }
}
