import AppKit
import RadiacodeKit
import UniformTypeIdentifiers

/// The measurement in a few lines of plain text, to keep with a sample: what was measured, for how long,
/// against which background, and what was recognised.
enum MeasurementReport {
    @MainActor
    static func text(_ model: AppModel, date: Date = .now) -> String {
        let date = model.openedSample?.savedAt ?? date
        var lines = [String(localized: "Mesure Radiacode du \(date.formatted(date: .long, time: .shortened))")]
        if let serialNumber = model.sampleSerialNumber {
            lines.append(String(localized: "Appareil : \(serialNumber)"))
        }
        if let spectrum = model.displayedSpectrum {
            lines.append(String(localized: "Spectre : \(Format.duration(spectrum.duration)), \(spectrum.total.formatted()) coups, \(Format.number(spectrum.countRate, digits: 1)) cps"))
        }
        if model.openedSample == nil, let rates = model.doseRateSummary {
            lines.append(String(localized: "Débit de dose : moyenne \(Format.significant(rates.mean)) µSv/h, maximum \(Format.significant(rates.maximum)) µSv/h sur \(Format.duration(rates.duration))"))
        }
        if let excess = model.rateExcess {
            lines.append(String(localized: "Bruit de fond : \(excess.verdict)"))
            lines.append("  " + excess.rates)
        } else {
            lines.append(String(localized: "Bruit de fond : aucun enregistré"))
        }

        lines += ["", String(localized: "Sources reconnues")]
        let matches = model.analysis.isotopes.filter { $0.confidence > .improbable }
        if matches.isEmpty { lines.append("  " + String(localized: "aucune")) }
        for match in matches {
            lines.append("  \(match.id) · \(match.confidence.title.lowercased()) · " + String(localized: "\(match.matchedLines.count) raies sur \(match.expectedLines.count)") + " · \(match.source.name)")
        }

        lines += ["", String(localized: "Pics détectés")]
        if model.analysis.peaks.isEmpty { lines.append("  " + String(localized: "aucun")) }
        for peak in model.analysis.peaks {
            let source = peak.isConfirmed ? peak.assignment?.sourceID : nil
            lines.append("  \(Format.number(peak.energy, digits: 1)) keV · \(Format.number(peak.significance, digits: 1)) σ · \(source ?? "—")")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Asks where to save, then writes the report. Returns without writing if the user cancels.
    @MainActor
    static func save(_ model: AppModel) throws {
        let date = model.openedSample?.savedAt ?? .now
        let report = text(model, date: date)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "mesure-\(formatter.string(from: date)).txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try report.write(to: url, atomically: true, encoding: .utf8)
    }
}

extension AppModel {
    /// The total count rate against the recorded background, whether or not it is subtracted.
    var rateExcess: RateExcess? {
        guard let spectrum = displayedSpectrum, let background = compatibleBackground else { return nil }
        return SourceScreener.rateExcess(of: spectrum, over: background)
    }

    /// Mean and highest dose rate over the readings kept (two hours at most), µSv/h.
    var doseRateSummary: (mean: Double, maximum: Double, duration: TimeInterval)? {
        guard let first = history.first, let last = history.last, history.count > 1 else { return nil }
        let rates = history.map(\.doseRate)
        return (rates.reduce(0, +) / Double(rates.count), rates.max() ?? 0, last.date.timeIntervalSince(first.date))
    }

    func saveReport() {
        do {
            try MeasurementReport.save(self)
        } catch {
            errorMessage = String(localized: "Impossible d'enregistrer le rapport : \(error.localizedDescription)")
        }
    }
}

extension RateExcess {
    var verdict: String {
        let sigma = Format.number(abs(significance), digits: 1)
        if significance < 3 {
            return significance > -3
                ? String(localized: "Au niveau du bruit de fond (écart de \(sigma) σ)")
                : String(localized: "Sous le bruit de fond (\(sigma) σ) : l'échantillon fait écran, ou le fond a changé")
        }
        return ratio >= 1.5
            ? String(localized: "\(Format.significant(ratio)) fois le bruit de fond")
            : String(localized: "\(Format.number((ratio - 1) * 100, digits: 0)) % au-dessus du bruit de fond (\(sigma) σ)")
    }

    var rates: String {
        String(localized: "\(Format.number(sampleRate, digits: 1)) cps mesurés · \(Format.number(backgroundRate, digits: 1)) cps dans le fond enregistré")
    }
}
