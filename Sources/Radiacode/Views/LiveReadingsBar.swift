import Charts
import RadiacodeKit
import SwiftUI

/// The row of live measurements at the top of the window.
struct LiveReadingsBar: View {
    let model: AppModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            DoseRateCard(reading: model.reading, history: model.history)
                .frame(minWidth: 300)
            CountRateCard(reading: model.reading)
            AccumulatedDoseCard(status: model.status)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Card<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
        .accessibilityElement(children: .combine)
    }
}

private struct BigValue: View {
    let value: String
    let unit: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value)
                .font(.system(size: 32, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(unit)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }
}

private struct DoseRateCard: View {
    let reading: RealTimeReading?
    let history: [AppModel.RateSample]

    var body: some View {
        Card(title: String(localized: "Débit de dose"), systemImage: "gauge.with.dots.needle.33percent") {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    BigValue(value: reading.map { Format.significant($0.doseRate) } ?? "—", unit: "µSv/h")
                    if let reading {
                        let level = DoseLevel(doseRate: reading.doseRate)
                        HStack(spacing: 8) {
                            Text(level.title)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(level.color)
                            Text("\(Format.significant(reading.doseRate * 100)) µR/h · ± \(Format.number(reading.doseRateError, digits: 0)) %")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    } else {
                        Text("En attente de mesure").font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 12)
                InfoButton(title: String(localized: "Le débit de dose"), text: Explain.doseRate)
                Sparkline(values: history.suffix(120).map(\.doseRate), color: reading.map { DoseLevel(doseRate: $0.doseRate).color } ?? .secondary)
                    .frame(width: 110, height: 54)
            }
        }
    }
}

private struct Sparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        if values.count > 1 {
            Chart(Array(values.enumerated()), id: \.offset) { item in
                AreaMark(x: .value("Mesure", item.offset), y: .value("µSv/h", item.element))
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.3), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Mesure", item.offset), y: .value("µSv/h", item.element))
                    .foregroundStyle(color)
                    .interpolationMethod(.monotone)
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
        Card(title: String(localized: "Taux de comptage"), systemImage: "waveform.badge.plus") {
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

private struct AccumulatedDoseCard: View {
    let status: DeviceStatus?

    var body: some View {
        Card(title: String(localized: "Dose cumulée"), systemImage: "sum") {
            BigValue(value: status.map { Format.significant($0.dose) } ?? "—", unit: "µSv")
            if let status {
                Text("\(Format.significant(status.dose / 10)) mR · en \(Format.duration(status.doseDuration))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Text("Mise à jour périodique par l'appareil").font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
