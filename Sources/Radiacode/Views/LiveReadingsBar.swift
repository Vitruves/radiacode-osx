import Charts
import RadiacodeKit
import SwiftUI

/// The row of live measurements at the top of the window: three readings side by side, set apart by rules
/// like the windows of an instrument's display.
struct LiveReadingsBar: View {
    let model: AppModel

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            DoseRateCard(reading: model.reading, history: model.history, summary: model.doseRateSummary)
                .frame(minWidth: 320)
            Divider()
            CountRateCard(reading: model.reading)
            Divider()
            SessionDoseCard(model: model)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Card<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

private struct BigValue: View {
    let value: String
    let unit: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value)
                .font(.system(size: 30, weight: .medium))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(unit)
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }
}

private struct DoseRateCard: View {
    let reading: RealTimeReading?
    let history: [AppModel.RateSample]
    var summary: (mean: Double, maximum: Double, duration: TimeInterval)?

    var body: some View {
        Card(title: String(localized: "Débit de dose")) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    BigValue(value: reading.map { Format.significant($0.doseRate) } ?? "—", unit: "µSv/h")
                    if let reading {
                        let level = DoseLevel(doseRate: reading.doseRate)
                        HStack(spacing: 6) {
                            Circle().fill(level.color).frame(width: 7, height: 7)
                            Text(level.title)
                                .font(.callout.weight(.medium))
                            Text("\(Format.significant(reading.doseRate * 100)) µR/h · ± \(Format.number(reading.doseRateError, digits: 0)) %")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    } else {
                        Text("En attente de mesure").font(.callout).foregroundStyle(.secondary)
                    }
                    if let summary {
                        Text("moyenne \(Format.significant(summary.mean)) · maximum \(Format.significant(summary.maximum)) µSv/h sur \(Format.duration(summary.duration))")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 12)
                InfoButton(title: String(localized: "Le débit de dose"), text: Explain.doseRate)
                Sparkline(values: history.suffix(120).map(\.doseRate))
                    .frame(width: 120, height: 44)
                    .help("Débit de dose des deux dernières minutes")
            }
        }
    }
}

private struct Sparkline: View {
    let values: [Double]

    var body: some View {
        if values.count > 1 {
            Chart(Array(values.enumerated()), id: \.offset) { item in
                LineMark(x: .value("Mesure", item.offset), y: .value("µSv/h", item.element))
                    .foregroundStyle(Color.primary.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: .automatic(includesZero: false))
            .accessibilityHidden(true)
        }
    }
}

private struct CountRateCard: View {
    let reading: RealTimeReading?

    var body: some View {
        Card(title: String(localized: "Taux de comptage")) {
            BigValue(value: reading.map { Format.number($0.countRate, digits: 1) } ?? "—", unit: "cps")
            if let reading {
                Text("\(Format.number(reading.countRate * 60, digits: 0)) cpm · ± \(Format.number(reading.countRateError, digits: 0)) %")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Text("En attente de mesure").font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

private struct SessionDoseCard: View {
    let model: AppModel

    var body: some View {
        Card(title: String(localized: "Dose de la session au détecteur")) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                BigValue(value: Format.significant(model.sessionDose), unit: "µSv")
                InfoButton(title: String(localized: "Dose, distance et durée"), text: Explain.sessionDose)
            }
            Text("\(Format.significant(model.sessionDose / 10)) mR · en \(Format.duration(model.sessionDoseDuration))")
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}
