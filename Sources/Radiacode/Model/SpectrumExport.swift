import AppKit
import RadiacodeKit
import UniformTypeIdentifiers

enum SpectrumExport {
    /// One row per channel; with a background, also the background scaled to the same duration and the net counts.
    static func csv(_ spectrum: Spectrum, background: Spectrum?) -> String {
        let net = spectrum.netCounts(subtracting: background).values
        let hasBackground = background.map { $0.counts.count == spectrum.counts.count && $0.duration > 0 } ?? false
        var rows = [hasBackground ? "channel,energy_keV,counts,background_scaled,net" : "channel,energy_keV,counts"]
        for (channel, count) in spectrum.counts.enumerated() {
            let energy = String(format: "%.2f", spectrum.energy(ofChannel: channel))
            if hasBackground {
                let scaled = Double(count) - net[channel]
                rows.append("\(channel),\(energy),\(count),\(String(format: "%.3f", scaled)),\(String(format: "%.3f", net[channel]))")
            } else {
                rows.append("\(channel),\(energy),\(count)")
            }
        }
        return rows.joined(separator: "\n") + "\n"
    }

    /// Asks where to save, then writes the CSV. Returns without writing if the user cancels.
    @MainActor
    static func save(_ spectrum: Spectrum, background: Spectrum?) throws {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "spectre-\(formatter.string(from: .now)).csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try csv(spectrum, background: background).write(to: url, atomically: true, encoding: .utf8)
    }
}
