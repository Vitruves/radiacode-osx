import AppKit

/// The app's one sound: a chime when a source is identified. Off until switched on in Settings.
@MainActor
enum Sounds {
    static let chimeKey = "identificationSound"

    /// Signals that a source has just been identified.
    static func chime() {
        guard UserDefaults.standard.bool(forKey: chimeKey) else { return }
        NSSound(named: "Glass")?.play()
    }
}
