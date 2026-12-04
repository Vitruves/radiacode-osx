import AppKit
import RadiacodeKit
import UniformTypeIdentifiers

enum SpectrumExport {
    /// One row per channel; with a background, also the background scaled to the same duration and the net counts.
    static func csv(_ spectrum: Spectrum, background: Spectrum?) -> String {
        let net = spectrum.netCounts(subtracting: background).values
        let hasBackground = background.map { spectrum.backgroundMismatch(with: $0) == nil } ?? false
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

    /// File formats other gamma spectrometry software reads (InterSpec, BecqMoni, Cambio).
    enum Format {
        case n42, spe

        var fileExtension: String { self == .n42 ? "n42" : "spe" }
    }

    /// ANSI N42.42-2012: the measurement, and the background as a second one when there is one.
    static func n42(_ spectrum: Spectrum, background: Spectrum?, serialNumber: String?, endedAt: Date) -> String {
        func seconds(_ value: TimeInterval) -> String { "PT\(String(format: "%.3f", value))S" }
        func escaped(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        func measurement(_ id: String, _ kind: String, _ item: Spectrum, start: Date?) -> String {
            """
              <RadMeasurement id="\(id)">
                <MeasurementClassCode>\(kind)</MeasurementClassCode>
            \(start.map { "    <StartDateTime>\($0.ISO8601Format())</StartDateTime>\n" } ?? "")    <RealTimeDuration>\(seconds(item.duration))</RealTimeDuration>
                <Spectrum id="\(id)Spectrum" radDetectorInformationReference="Detector" energyCalibrationReference="EnergyCalibration">
                  <LiveTimeDuration>\(seconds(item.duration))</LiveTimeDuration>
                  <ChannelData compressionCode="None">\(item.counts.map(String.init).joined(separator: " "))</ChannelData>
                </Spectrum>
              </RadMeasurement>

            """
        }
        let serial = serialNumber ?? ""
        let model = serial.split(separator: "-").prefix(2).joined(separator: "-")
        var text = """
        <?xml version="1.0" encoding="UTF-8"?>
        <RadInstrumentData xmlns="http://physics.nist.gov/N42/2011/N42" n42DocUUID="\(UUID().uuidString.lowercased())">
          <RadInstrumentInformation id="Instrument">
            <RadInstrumentManufacturerName>Radiacode</RadInstrumentManufacturerName>
            <RadInstrumentIdentifier>\(escaped(serial))</RadInstrumentIdentifier>
            <RadInstrumentModelName>\(escaped(model.isEmpty ? "Radiacode" : model))</RadInstrumentModelName>
            <RadInstrumentClassCode>Spectroscopic Personal Radiation Detector</RadInstrumentClassCode>
          </RadInstrumentInformation>
          <RadDetectorInformation id="Detector">
            <RadDetectorCategoryCode>Gamma</RadDetectorCategoryCode>
            <RadDetectorKindCode>CsI</RadDetectorKindCode>
          </RadDetectorInformation>
          <EnergyCalibration id="EnergyCalibration">
            <CoefficientValues>\(spectrum.a0) \(spectrum.a1) \(spectrum.a2)</CoefficientValues>
          </EnergyCalibration>

        """
        text += measurement("Foreground", "Foreground", spectrum, start: endedAt.addingTimeInterval(-spectrum.duration))
        if let background, spectrum.backgroundMismatch(with: background) == nil {
            text += measurement("Background", "Background", background, start: nil)
        }
        return text + "</RadInstrumentData>\n"
    }

    /// IAEA SPE, the plain-text format most analysis tools read.
    static func spe(_ spectrum: Spectrum, serialNumber: String?, endedAt: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MM/dd/yyyy HH:mm:ss"
        let time = Int(spectrum.duration.rounded())
        var lines = ["$SPEC_ID:", "Radiacode \(serialNumber ?? "")", "$DATE_MEA:", formatter.string(from: endedAt.addingTimeInterval(-spectrum.duration)),
                     "$MEAS_TIM:", "\(time) \(time)", "$DATA:", "0 \(spectrum.counts.count - 1)"]
        lines += spectrum.counts.map(String.init)
        lines += ["$ENER_FIT:", "\(spectrum.a0) \(spectrum.a1)", "$MCA_CAL:", "3", "\(spectrum.a0) \(spectrum.a1) \(spectrum.a2) keV"]
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    @MainActor
    static func save(_ spectrum: Spectrum, background: Spectrum?, serialNumber: String?, endedAt: Date, format: Format) throws {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: format.fileExtension) ?? .data]
        panel.nameFieldStringValue = "spectre-\(formatter.string(from: endedAt)).\(format.fileExtension)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = format == .n42 ? n42(spectrum, background: background, serialNumber: serialNumber, endedAt: endedAt) : spe(spectrum, serialNumber: serialNumber, endedAt: endedAt)
        try text.write(to: url, atomically: true, encoding: .utf8)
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
