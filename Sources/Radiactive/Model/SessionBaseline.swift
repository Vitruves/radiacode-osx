import Foundation
import RadiacodeKit

/// What the device had accumulated when the user started a new sample in the app. The device is not reset:
/// the app shows what was added since. Kept between launches, so that sample can be resumed after a restart.
struct SessionBaseline: Codable {
    var serialNumber: String
    var spectrum: Spectrum

    private static let key = "sessionBaseline"

    static func load() -> SessionBaseline? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(SessionBaseline.self, from: $0) }
    }

    static func store(_ baseline: SessionBaseline?) {
        UserDefaults.standard.set(baseline.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}
