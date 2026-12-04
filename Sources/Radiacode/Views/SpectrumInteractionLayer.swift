import Charts
import RadiacodeKit
import SwiftUI

/// Hover readout (energy, counts, candidate lines) and drag-to-zoom over the spectrum chart.
/// Its state lives here so moving the mouse does not rebuild the chart itself.
struct SpectrumInteractionLayer: View {
    let proxy: ChartProxy
    let points: [SpectrumPlot.Point]
    let model: AppModel
    let onZoom: (ClosedRange<Double>) -> Void
    let onResetZoom: () -> Void

    @State private var hover: CGPoint?
    @State private var drag: (start: CGFloat, end: CGFloat)?

    var body: some View {
        GeometryReader { geometry in
            if let anchor = proxy.plotFrame {
                let plot = geometry[anchor]
                let origin = geometry.frame(in: .named(SpectrumSection.coordinateSpace)).origin
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            if case .active(let location) = phase { hover = location } else { hover = nil }
                        }
                        .gesture(
                            DragGesture(minimumDistance: 4)
                                .onChanged { drag = ($0.startLocation.x, $0.location.x) }
                                .onEnded { _ in finishDrag(in: plot) }
                        )
                        .onTapGesture(count: 2, perform: onResetZoom)
                        .preference(key: PlotFrameKey.self, value: plot.offsetBy(dx: origin.x, dy: origin.y))

                    Group {
                        if let drag {
                            selection(from: drag.start, to: drag.end, in: plot)
                        } else if let hover, plot.contains(hover), let point = point(at: hover.x, in: plot) {
                            marker(for: point, in: plot)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
        }
    }

    private func energy(at x: CGFloat, in plot: CGRect) -> Double? {
        proxy.value(atX: x - plot.minX)
    }

    private func xPosition(of energy: Double, in plot: CGRect) -> CGFloat {
        plot.minX + (proxy.position(forX: energy) ?? 0)
    }

    private func point(at x: CGFloat, in plot: CGRect) -> SpectrumPlot.Point? {
        guard let energy = energy(at: x, in: plot) else { return nil }
        return points.min { abs($0.energy - energy) < abs($1.energy - energy) }
    }

    private func finishDrag(in plot: CGRect) {
        defer { drag = nil }
        guard let drag,
              let a = energy(at: min(max(drag.start, plot.minX), plot.maxX), in: plot),
              let b = energy(at: min(max(drag.end, plot.minX), plot.maxX), in: plot),
              abs(b - a) > 2
        else { return }
        onZoom(min(a, b)...max(a, b))
    }

    private func selection(from start: CGFloat, to end: CGFloat, in plot: CGRect) -> some View {
        let left = min(max(min(start, end), plot.minX), plot.maxX)
        let right = min(max(max(start, end), plot.minX), plot.maxX)
        return Rectangle()
            .fill(Color.accentColor.opacity(0.12))
            .overlay(Rectangle().strokeBorder(Color.accentColor.opacity(0.5)))
            .frame(width: right - left, height: plot.height)
            .offset(x: left, y: plot.minY)
    }

    @ViewBuilder
    private func marker(for point: SpectrumPlot.Point, in plot: CGRect) -> some View {
        let x = xPosition(of: point.energy, in: plot)
        let y = plot.minY + (proxy.position(forY: point.value) ?? plot.height)
        let radius = GammaLibrary.searchRadius(at: point.energy)
        let bandLeft = max(xPosition(of: point.energy - radius, in: plot), plot.minX)
        let bandRight = min(xPosition(of: point.energy + radius, in: plot), plot.maxX)
        let cardOnRight = x < plot.midX

        // The window in which a line can explain a peak at this energy.
        Rectangle()
            .fill(Color.accentColor.opacity(0.07))
            .frame(width: max(bandRight - bandLeft, 1), height: plot.height)
            .offset(x: bandLeft, y: plot.minY)

        Path { path in
            path.move(to: CGPoint(x: x, y: plot.minY))
            path.addLine(to: CGPoint(x: x, y: plot.maxY))
        }
        .stroke(Color.primary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))

        Circle()
            .fill(Color.accentColor)
            .stroke(.background, lineWidth: 2)
            .frame(width: 10, height: 10)
            .position(x: x, y: y)

        HoverCard(point: point, radius: radius, peak: nearbyPeak(to: point.energy, radius: radius), model: model)
            .alignmentGuide(.leading) { card in cardOnRight ? -(x + 14) : -(x - 14 - card.width) }
            .alignmentGuide(.top) { _ in -(plot.minY + 8) }
    }

    private func nearbyPeak(to energy: Double, radius: Double) -> Peak? {
        model.analysis.peaks
            .filter { abs($0.energy - energy) <= radius }
            .min { abs($0.energy - energy) < abs($1.energy - energy) }
    }
}

private struct HoverCard: View {
    let point: SpectrumPlot.Point
    let radius: Double
    let peak: Peak?
    let model: AppModel

    var body: some View {
        let lines = GammaLibrary.candidates(near: peak?.energy ?? point.energy)
        let isNet = model.activeBackground != nil

        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Format.number(point.energy, digits: 1)) keV")
                    .font(.title2.bold())
                    .monospacedDigit()
                Text("Canal \(point.channel) · \(Format.number(point.value, digits: 0)) \(isNet ? String(localized: "coups nets") : String(localized: "coups"))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if let peak {
                let color = peak.isConfirmed ? peak.assignment.map { model.color(for: $0.sourceID) } : nil
                HStack(spacing: 6) {
                    Image(systemName: "arrowtriangle.down.fill").foregroundStyle(color ?? .secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        if let assignment = peak.assignment, peak.isConfirmed {
                            Text("\(assignment.emitter) — \(GammaLibrary.source(id: assignment.sourceID)?.name ?? "")")
                                .fontWeight(.semibold)
                                .foregroundStyle(color ?? .primary)
                        } else {
                            Text("Pic non attribué avec certitude").fontWeight(.semibold)
                        }
                        Text("Centre \(Format.number(peak.energy, digits: 1)) keV · \(Format.number(peak.significance, digits: 1)) σ · \(Format.number(peak.netCounts, digits: 0)) coups nets")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .font(.callout)
            }

            Divider()

            if lines.isEmpty {
                Text("Aucune raie connue à ± \(Format.number(radius, digits: 0)) keV")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("Raies possibles (± \(Format.number(radius, digits: 0)) keV)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                    ForEach(lines) { line in
                        let match = model.analysis.isotopes.first { $0.id == line.sourceID }
                        let isIdentified = match?.isProbable == true
                        GridRow {
                            Circle()
                                .fill(isIdentified ? model.color(for: line.sourceID) : Color.clear)
                                .stroke(isIdentified ? Color.clear : Color.secondary, lineWidth: 1)
                                .frame(width: 8, height: 8)
                            Text(line.emitter).fontWeight(.semibold)
                            Text("\(Format.number(line.energy, digits: 1)) keV").monospacedDigit()
                            VStack(alignment: .leading) {
                                Text(GammaLibrary.source(id: line.sourceID)?.name ?? line.sourceID)
                                    .lineLimit(1)
                                if let match { Text(match.confidence.title).font(.caption) }
                            }
                            .foregroundStyle(.secondary)
                        }
                    }
                }
                .font(.callout)
                Text("● source identifiée dans ce spectre  ○ simple coïncidence d'énergie")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .frame(maxWidth: 480, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
        .fixedSize()
    }
}
