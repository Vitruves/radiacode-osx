import Charts
import RadiacodeKit
import SwiftUI

enum SpectrumStyle: String, CaseIterable, Identifiable {
    case area, line, bars, dots
    var id: Self { self }

    var title: String {
        switch self {
        case .area: String(localized: "Aire")
        case .line: String(localized: "Ligne")
        case .bars: String(localized: "Barres")
        case .dots: String(localized: "Points")
        }
    }
}

enum SpectrumScale: String, CaseIterable, Identifiable {
    case linear, squareRoot, logarithmic
    var id: Self { self }

    var title: String {
        switch self {
        case .linear: "Lin"
        case .squareRoot: "√"
        case .logarithmic: "Log"
        }
    }

    var scaleType: ScaleType {
        switch self {
        case .linear: .linear
        case .squareRoot: .squareRoot
        case .logarithmic: .symmetricLog
        }
    }
}

enum SmoothingLevel: Int, CaseIterable, Identifiable {
    case none = 0, light, medium, strong
    var id: Self { self }

    var title: String {
        switch self {
        case .none: String(localized: "Aucun")
        case .light: String(localized: "Léger")
        case .medium: String(localized: "Moyen")
        case .strong: String(localized: "Fort")
        }
    }

    /// Standard deviation of the Gaussian kernel, in channels.
    var sigma: Double {
        switch self {
        case .none: 0
        case .light: 1
        case .medium: 2
        case .strong: 4
        }
    }
}

/// What to do with the continuum estimated under the peaks (SNIP).
enum ContinuumMode: String, CaseIterable, Identifiable {
    case hidden, shown, removed
    var id: Self { self }

    var title: String {
        switch self {
        case .hidden: String(localized: "Masqué")
        case .shown: String(localized: "Tracé sous le spectre")
        case .removed: String(localized: "Retiré du spectre")
        }
    }
}

/// Peak significance thresholds offered, in σ, strictest first.
enum PeakThreshold {
    static let choices: [Double] = [5, 4, 3]

    static func title(_ sigma: Double) -> String {
        switch sigma {
        case 5: String(localized: "5 σ · strict")
        case 3: String(localized: "3 σ · sensible")
        default: String(localized: "4 σ · normal")
        }
    }
}

enum HistoryMetric: String, CaseIterable, Identifiable {
    case doseRate, countRate
    var id: Self { self }

    var title: String {
        switch self {
        case .doseRate: "µSv/h"
        case .countRate: "cps"
        }
    }

    func value(of sample: AppModel.RateSample) -> Double {
        switch self {
        case .doseRate: sample.doseRate
        case .countRate: sample.countRate
        }
    }
}

/// One colour per source, the same in the chart, the hover card and the side panel. Identified sources get
/// distinct colours by rank; others (reference lines from the library) take one from their library position.
enum SourcePalette {
    private static let colors: [Color] = [
        Color(red: 0.86, green: 0.20, blue: 0.48), // raspberry
        Color(red: 0.53, green: 0.31, blue: 0.86), // violet
        Color(red: 0.16, green: 0.58, blue: 0.32), // green
        Color(red: 0.90, green: 0.44, blue: 0.08), // orange
        Color(red: 0.07, green: 0.55, blue: 0.62), // teal
        Color(red: 0.70, green: 0.20, blue: 0.70), // magenta
        Color(red: 0.62, green: 0.40, blue: 0.22), // brown
        Color(red: 0.80, green: 0.18, blue: 0.18), // red
        Color(red: 0.36, green: 0.40, blue: 0.80), // indigo
        Color(red: 0.48, green: 0.52, blue: 0.08), // olive
    ]

    static func color(for sourceID: String, isotopes: [IsotopeMatch]) -> Color {
        if let rank = isotopes.firstIndex(where: { $0.id == sourceID }) {
            return colors[rank % colors.count]
        }
        let index = GammaLibrary.sources.firstIndex { $0.id == sourceID } ?? 0
        return colors[(index + isotopes.count) % colors.count]
    }
}

extension AppModel {
    func color(for sourceID: String) -> Color {
        SourcePalette.color(for: sourceID, isotopes: analysis.isotopes)
    }

    var probableSources: Set<String> {
        Set(analysis.isotopes.filter(\.isProbable).map(\.id))
    }
}
