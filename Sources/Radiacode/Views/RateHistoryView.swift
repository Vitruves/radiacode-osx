import Charts
import SwiftUI

/// Dose rate or count rate over the last minutes, one reading per second.
struct RateHistoryView: View {
    let samples: [AppModel.RateSample]
    @AppStorage("historyMinutes") private var minutes = 10
    @AppStorage("historyMetric") private var metric = HistoryMetric.doseRate

    var body: some View {
        let end = samples.last?.date ?? .now
        let start = end.addingTimeInterval(-Double(minutes) * 60)
        let visible = samples.filter { $0.date >= start }
        let values = visible.map(metric.value)
        let mean = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        let color: Color = metric == .doseRate ? .green : .accentColor

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Historique").font(.headline)
                Picker("Grandeur", selection: $metric) {
                    ForEach(HistoryMetric.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                if let low = values.min(), let high = values.max() {
                    Text("moyenne \(Format.significant(mean)) · min \(Format.significant(low)) · max \(Format.significant(high)) \(metric.title)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Picker("Durée", selection: $minutes) {
                    ForEach(HistoryDuration.choices, id: \.self) { Text(HistoryDuration.title($0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            .controlSize(.small)

            if visible.count < 2 {
                Text("L'historique se remplit au rythme d'une mesure par seconde.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Chart {
                    ForEach(visible) { sample in
                        AreaMark(x: .value("Heure", sample.date), y: .value(metric.title, metric.value(of: sample)))
                            .foregroundStyle(LinearGradient(colors: [color.opacity(0.3), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("Heure", sample.date), y: .value(metric.title, metric.value(of: sample)))
                            .foregroundStyle(color)
                            .interpolationMethod(.monotone)
                    }
                    RuleMark(y: .value("Moyenne", mean))
                        .foregroundStyle(Color.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("moyenne").font(.caption2).foregroundStyle(.secondary)
                        }
                }
                .chartXScale(domain: start...end)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 6)) { value in
                        AxisGridLine()
                        AxisTick()
                        // A label centred on a mark near the right edge was cut down to "1…": the last
                        // ones hang to the left of their mark instead.
                        let nearEnd = value.as(Date.self).map { end.timeIntervalSince($0) < Double(minutes) * 60 * 0.08 } ?? false
                        AxisValueLabel(format: .dateTime.hour().minute(), anchor: nearEnd ? .topTrailing : .top)
                    }
                }
                .chartYAxisLabel(metric.title)
                .accessibilityLabel("Historique du débit sur \(minutes) min")
            }
        }
    }
}

/// Spans offered for the rate history, in minutes.
enum HistoryDuration {
    static let choices = [5, 10, 30, 60, 120]

    static func title(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h"
    }
}
