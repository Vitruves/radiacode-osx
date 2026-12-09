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
        try AppSupport.file(named: "background.json")
    }
}

/// Application Support folder for Radiactive, migrating once from the old Radiacode folder if present.
enum AppSupport {
    static func file(named name: String) throws -> URL {
        let base = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = base.appending(path: "Radiactive", directoryHint: .isDirectory)
        if !FileManager.default.fileExists(atPath: folder.path) {
            let legacy = base.appending(path: "Radiacode", directoryHint: .isDirectory)
            if FileManager.default.fileExists(atPath: legacy.path) {
                try? FileManager.default.copyItem(at: legacy, to: folder)
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder.appending(path: name)
    }
}
