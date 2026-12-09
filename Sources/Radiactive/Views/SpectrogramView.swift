import RadiacodeKit
import SwiftUI

/// Waterfall of the detected counts: energy across (aligned with the spectrum above), time downwards,
/// newest at the top. Each dot is one energy cell of one time row, coloured by its count.
struct SpectrogramView: View {
    let slices: [AppModel.SpectrumSlice]
    let calibration: Spectrum
    let domain: ClosedRange<Double>
    /// Horizontal extent of the spectrum's plot area, in this view's coordinates.
    let plotSpan: ClosedRange<CGFloat>
    /// Colour of the empty ground, from the spectrum theme (red, green, blue); the heat map rises from it.
    var ground: (Double, Double, Double) = (0, 0, 0)
    let onClear: () -> Void

    @AppStorage("spectrogramSecondsPerRow") private var secondsPerRow = 2
    @AppStorage("spectrogramContinuous") private var continuous = false

    private static let rowHeight: CGFloat = 4
    private static let cellWidth: CGFloat = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text("Spectrogramme").font(.headline).lineLimit(1).fixedSize()
                InfoButton(title: String(localized: "Le spectrogramme"), text: Explain.spectrogram)
                Text("énergie × temps, le plus récent en haut")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(-1)
                Spacer(minLength: 0)
                Picker("Rendu", selection: $continuous) {
                    Text("Points").tag(false)
                    Text("Continu").tag(true)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .help("Points séparés, ou image continue")
                Picker("Ligne", selection: $secondsPerRow) {
                    Text("1 s").tag(1)
                    Text("2 s").tag(2)
                    Text("5 s").tag(5)
                    Text("10 s").tag(10)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .help("Durée représentée par chaque ligne")
                Button("Effacer", systemImage: "trash", action: onClear)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Effacer le spectrogramme")
                    .disabled(slices.isEmpty)
            }
            .controlSize(.small)

            Canvas { context, size in draw(in: &context, size: size) }
                .accessibilityLabel("Spectrogramme des \(slices.count) dernières secondes")
        }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let left = plotSpan.lowerBound
        let width = min(plotSpan.upperBound, size.width) - left
        guard width > 10 else { return }
        let rows = max(1, Int(size.height / Self.rowHeight))
        let columns = max(1, Int(width / Self.cellWidth))
        let plotRect = CGRect(x: left, y: 0, width: width, height: size.height)
        // The dark ground spans the whole width, beyond the energy range, so the block lines up with the spectrum above.
        context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8), with: .color(Color(red: ground.0, green: ground.1, blue: ground.2)))

        // Bin the slices into rows (time) and columns (energy).
        var grid = [Double](repeating: 0, count: rows * columns)
        let columnOfChannel: [Int?] = calibration.counts.indices.map { channel in
            let energy = calibration.energy(ofChannel: channel)
            guard domain.contains(energy) else { return nil }
            return min(columns - 1, Int((energy - domain.lowerBound) / (domain.upperBound - domain.lowerBound) * Double(columns)))
        }
        guard let newest = slices.last?.date else {
            context.draw(Text("Le spectrogramme se remplit au fil des mesures").font(.caption).foregroundStyle(Color(white: 0.6)),
                         at: CGPoint(x: plotRect.midX, y: plotRect.midY))
            return
        }
        for slice in slices.reversed() {
            let row = Int(newest.timeIntervalSince(slice.date)) / secondsPerRow
            guard row < rows else { break }
            for (channel, count) in slice.counts.enumerated() where count > 0 {
                guard channel < columnOfChannel.count, let column = columnOfChannel[channel] else { continue }
                grid[row * columns + column] += Double(count)
            }
        }

        if continuous {
            // A heat map: the counts are spread over neighbouring cells (more along energy, where the detector
            // itself blurs), then every cell is coloured, empty ones included.
            grid = Self.blurred(grid, rows: rows, columns: columns)
        }
        let peak = grid.max() ?? 0
        guard peak > 0 else { return }
        let scale = log1p(peak)
        for row in 0..<rows {
            for column in 0..<columns {
                let value = grid[row * columns + column]
                guard continuous || value > 0 else { continue }
                let cell = CGRect(
                    x: left + CGFloat(column) * Self.cellWidth,
                    y: CGFloat(row) * Self.rowHeight,
                    width: Self.cellWidth,
                    height: Self.rowHeight
                )
                if continuous {
                    // Slightly oversized cells leave no seams between neighbours.
                    context.fill(Path(cell.insetBy(dx: -0.3, dy: -0.3)), with: .color(Self.heat(at: (value / peak).squareRoot(), from: ground)))
                } else {
                    context.fill(Path(ellipseIn: cell.insetBy(dx: 0.3, dy: 0.3)), with: .color(Self.color(at: log1p(value) / scale)))
                }
            }
        }

        // Time scale in the right margin, beside the plot area.
        let span = rows * secondsPerRow
        context.draw(Text("0 s").font(.caption2).foregroundStyle(Color(white: 0.7)), at: CGPoint(x: size.width - 6, y: 9), anchor: .trailing)
        context.draw(Text("−\(Format.duration(TimeInterval(span)))").font(.caption2).foregroundStyle(Color(white: 0.6)),
                     at: CGPoint(x: size.width - 6, y: size.height - 9), anchor: .trailing)
    }

    /// Gaussian smoothing of the grid: 3 cells wide along energy, 1 along time.
    private static func blurred(_ grid: [Double], rows: Int, columns: Int) -> [Double] {
        func kernel(_ sigma: Double) -> [Double] {
            let radius = Int((3 * sigma).rounded(.up))
            let weights = (-radius...radius).map { exp(-Double($0 * $0) / (2 * sigma * sigma)) }
            let sum = weights.reduce(0, +)
            return weights.map { $0 / sum }
        }
        let across = kernel(3), down = kernel(1)
        var pass = [Double](repeating: 0, count: grid.count), result = pass
        for row in 0..<rows {
            for column in 0..<columns {
                var sum = 0.0
                for (index, weight) in across.enumerated() {
                    let c = column + index - across.count / 2
                    if c >= 0, c < columns { sum += weight * grid[row * columns + c] }
                }
                pass[row * columns + column] = sum
            }
        }
        for row in 0..<rows {
            for column in 0..<columns {
                var sum = 0.0
                for (index, weight) in down.enumerated() {
                    let r = row + index - down.count / 2
                    if r >= 0, r < rows { sum += weight * pass[r * columns + column] }
                }
                result[row * columns + column] = sum
            }
        }
        return result
    }

    /// Ground → dark blue → cyan → yellow → red: the heat map's scale, which starts from the ground.
    private static func heat(at level: Double, from ground: (Double, Double, Double)) -> Color {
        color(at: level, stops: [
            (0.0, ground),
            (0.15, (0.06, 0.12, 0.42)),
            (0.45, (0.05, 0.65, 0.85)),
            (0.75, (0.98, 0.85, 0.25)),
            (1.0, (1.0, 0.25, 0.15)),
        ])
    }

    /// Dark blue → cyan → yellow → red, by increasing count.
    private static func color(at level: Double) -> Color {
        color(at: level, stops: [
            (0.0, (0.10, 0.20, 0.55)),
            (0.35, (0.05, 0.65, 0.85)),
            (0.7, (0.98, 0.85, 0.25)),
            (1.0, (1.0, 0.25, 0.15)),
        ])
    }

    private static func color(at level: Double, stops: [(Double, (Double, Double, Double))]) -> Color {
        let t = min(max(level, 0), 1)
        let upper = stops.firstIndex { $0.0 >= t } ?? stops.count - 1
        let lower = max(upper - 1, 0)
        let (t0, c0) = stops[lower], (t1, c1) = stops[upper]
        let f = t1 > t0 ? (t - t0) / (t1 - t0) : 0
        return Color(red: c0.0 + (c1.0 - c0.0) * f, green: c0.1 + (c1.1 - c0.1) * f, blue: c0.2 + (c1.2 - c0.2) * f)
    }
}
