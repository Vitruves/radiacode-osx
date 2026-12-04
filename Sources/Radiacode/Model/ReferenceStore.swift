import Foundation
import RadiacodeKit

/// A spectrum measured on a source the user knows, kept as a shape to look for in later measurements.
struct ReferenceRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var savedAt: Date
    var serialNumber: String?
    var spectrum: Spectrum
    /// The background recorded in the app when the reference was saved, removed from its shape.
    var background: Spectrum?

    var shape: ReferenceShape? { ReferenceShape(id: id.uuidString, spectrum: spectrum, subtracting: background) }

    func matches(_ measurement: Spectrum, serialNumber measuringDevice: String?) -> Bool {
        // Older references have no recorded serial number. Their native grid is still checked.
        (serialNumber == nil || serialNumber == measuringDevice) && measurement.backgroundMismatch(with: spectrum) == nil
    }
}

enum ReferenceStore {
    static func load() -> [ReferenceRecord] {
        guard let url = try? fileURL(), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([ReferenceRecord].self, from: data)) ?? []
    }

    static func save(_ records: [ReferenceRecord]) throws {
        try JSONEncoder().encode(records).write(to: fileURL(), options: .atomic)
    }

    private static func fileURL() throws -> URL {
        let folder = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "Radiacode", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "references.json")
    }
}

extension AppModel {
    static let backgroundPartID = "background"

    /// Keeps the accumulated spectrum as a reference shape named `name`.
    func saveReference(named name: String) {
        guard let spectrum else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let record = ReferenceRecord(name: trimmed.isEmpty ? String(localized: "Référence") : trimmed, savedAt: .now, serialNumber: sampleSerialNumber, spectrum: spectrum,
                                     background: background.flatMap { spectrum.backgroundMismatch(with: $0.spectrum) == nil ? $0.spectrum : nil })
        setReferences(references + [record])
    }

    func deleteReference(_ id: ReferenceRecord.ID) {
        setReferences(references.filter { $0.id != id })
    }

    /// The name shown for a part of the decomposition.
    func referenceName(_ partID: String) -> String {
        partID == Self.backgroundPartID ? String(localized: "Bruit de fond") : references.first { $0.id.uuidString == partID }?.name ?? partID
    }

    /// The displayed spectrum as a sum of the references on its energy grid, and of the recorded background.
    func decompose(_ displayed: Spectrum) -> Decomposition? {
        guard let spectrum, !references.isEmpty else { return nil }
        var shapes = references.filter { $0.matches(spectrum, serialNumber: sampleSerialNumber) }.compactMap(\.shape)
        guard !shapes.isEmpty else { return nil }
        if let background, spectrum.backgroundMismatch(with: background.spectrum) == nil,
           let shape = ReferenceShape(id: Self.backgroundPartID, spectrum: background.spectrum) {
            shapes.append(shape)
        }
        return SpectrumDecomposition.fit(displayed, references: shapes)
    }
}
