import Foundation
import RadiacodeKit

/// A spectrum measured without sample, kept to be subtracted from later measurements.
struct BackgroundRecord: Codable, Equatable {
    var spectrum: Spectrum
    var recordedAt: Date
}

/// Persists the background in Application Support so a long measurement survives restarts.
enum BackgroundStore {
    static func load() -> BackgroundRecord? {
        guard let url = try? fileURL(), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(BackgroundRecord.self, from: data)
    }

    static func save(_ record: BackgroundRecord) throws {
        try JSONEncoder().encode(record).write(to: fileURL(), options: .atomic)
    }

    static func delete() throws {
        let url = try fileURL()
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    private static func fileURL() throws -> URL {
        let folder = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "Radiacode", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "background.json")
    }
}
