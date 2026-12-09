import SwiftUI

enum Format {
    static func number(_ value: Double, digits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(digits)))
    }

    /// Up to three significant digits: 0,152 · 1,52 · 15,2 · 152.
    static func significant(_ value: Double) -> String {
        value.formatted(.number.precision(.significantDigits(1...3)))
    }

    /// "2 h 05 min", "47 min 12 s", "3 j 4 h".
    static func duration(_ seconds: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = [.day, .hour, .minute, .second]
        formatter.maximumUnitCount = 2
        return formatter.string(from: seconds) ?? "—"
    }

    /// "00:47:12".
    static func clock(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond))
    }
}

/// How a dose rate compares with natural background (typically 0.05–0.3 µSv/h).
extension Format {
    private static let superscripts: [Character: Character] = ["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "-": "⁻"]

    /// A time span from microseconds to billions of years, e.g. "3,05 min" or "1,41 × 10¹⁰ ans".
    static func span(_ seconds: TimeInterval) -> String {
        let year = 365.25 * 86400.0
        let (value, unit): (Double, String) = switch seconds {
        case ..<1e-3: (seconds * 1e6, "µs")
        case ..<1: (seconds * 1e3, "ms")
        case ..<120: (seconds, "s")
        case ..<7200: (seconds / 60, "min")
        case ..<172_800: (seconds / 3600, "h")
        case ..<(2 * year): (seconds / 86400, String(localized: "jours"))
        default: (seconds / year, String(localized: "ans"))
        }
        guard value >= 1e5 else { return "\(significant(value)) \(unit)" }
        let exponent = Int(log10(value).rounded(.down))
        let mantissa = value / pow(10, Double(exponent))
        return "\(number(mantissa, digits: 2)) × 10\(String(String(exponent).map { superscripts[$0] ?? $0 })) \(unit)"
    }
}

enum DoseLevel {
    case normal, elevated, high, veryHigh

    init(doseRate: Double) {
        switch doseRate {
        case ..<0.3: self = .normal
        case ..<1: self = .elevated
        case ..<10: self = .high
        default: self = .veryHigh
        }
    }

    var title: String {
        switch self {
        case .normal: "Normal"
        case .elevated: String(localized: "Élevé")
        case .high: String(localized: "Fort")
        case .veryHigh: String(localized: "Très fort")
        }
    }

    var color: Color {
        switch self {
        case .normal: .green
        case .elevated: .yellow
        case .high: .orange
        case .veryHigh: .red
        }
    }
}

/// Lays its children out in rows, wrapping to the next row when the width runs out.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(subviews, width: proposal.width ?? .infinity)
        let width = frames.map(\.maxX).max() ?? 0
        let height = frames.map(\.maxY).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(subviews, width: bounds.width)
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return frames
    }
}
