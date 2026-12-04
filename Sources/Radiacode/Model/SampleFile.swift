import AppKit
import RadiacodeKit
import UniformTypeIdentifiers

/// A measurement kept on disk to be analysed again later: the spectrum as counted, with what says where it
/// comes from. The analysis is not stored: it is redone on opening, with the app's current methods.
struct SampleFile: Codable {
    var savedAt: Date
    var serialNumber: String?
    var spectrum: Spectrum

    @MainActor
    static func save(_ file: SampleFile) throws {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "echantillon-\(formatter.string(from: file.savedAt)).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(file).write(to: url, options: .atomic)
    }

    /// The file the user picks, with its name. Nil if the user cancels.
    @MainActor
    static func open() throws -> (file: SampleFile, name: String)? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file = try decoder.decode(SampleFile.self, from: Data(contentsOf: url))
        guard file.spectrum.counts.count > 2, file.spectrum.duration > 0 else { throw CocoaError(.fileReadCorruptFile) }
        return (file, url.deletingPathExtension().lastPathComponent)
    }
}
