import Foundation

public enum RadiacodeError: LocalizedError, Equatable {
    case notFound
    case busy
    case disconnected
    case timeout
    case malformedResponse(String)
    case rejected(String)
    case unsupportedFirmware(String)
    case usb(UInt32)
    case invalidArgument(String)

    public var errorDescription: String? {
        switch self {
        case .notFound: String(localized: "Radiacode non détecté : branchez-le en USB avec un câble de données.")
        case .busy: String(localized: "Le Radiacode est déjà utilisé par une autre application.")
        case .disconnected: String(localized: "Le Radiacode a été déconnecté.")
        case .timeout: String(localized: "Le Radiacode ne répond pas.")
        case .malformedResponse(let detail): String(localized: "Réponse inattendue de l'appareil (\(detail)).")
        case .rejected(let command): String(localized: "L'appareil a refusé la commande : \(command).")
        case .unsupportedFirmware(let version): String(localized: "Firmware \(version) non pris en charge : mettez l'appareil à jour (4.8 minimum).")
        case .usb(let code): String(localized: "Le Radiacode n'a pas pu être ouvert (erreur USB \(String(format: "0x%08X", code))). Nouvel essai…")
        case .invalidArgument(let detail): String(localized: "Valeur refusée avant l'envoi à l'appareil : \(detail).")
        }
    }
}
