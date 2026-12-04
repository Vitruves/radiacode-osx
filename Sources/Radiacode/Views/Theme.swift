import AppKit
import SwiftUI

/// Colours of the black spectrum plot, in the manner of a lab instrument.
enum Theme {
    static let trace = Color(red: 1.0, green: 0.70, blue: 0.14)
    static let ok = Color(red: 0.36, green: 0.89, blue: 0.60)
    static let dim = Color.secondary
}

/// Light or dark for the whole app, chosen in Settings. Applied through `NSApp.appearance`, so menus,
/// sheets and every window follow, not only the main window.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let key = "appearance"
    var id: Self { self }

    var title: String {
        switch self {
        case .system: String(localized: "Système")
        case .light: String(localized: "Clair")
        case .dark: String(localized: "Sombre")
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// Keeps `NSApp.appearance` in step with the setting. Attached to the main window, which lives as long as the app.
struct AppAppearanceSync: ViewModifier {
    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system

    func body(content: Content) -> some View {
        content.onChange(of: appearance, initial: true) { NSApp.appearance = appearance.nsAppearance }
    }
}

/// The colours of the spectrum plot. "Instrument" (black and amber) is the default; "system" draws on the
/// window's own background and follows the app's appearance.
enum PlotTheme: String, CaseIterable, Identifiable {
    case instrument, slate, paper, system
    static let key = "plotTheme"
    var id: Self { self }

    var title: String {
        switch self {
        case .instrument: String(localized: "Noir et ambre")
        case .slate: String(localized: "Ardoise")
        case .paper: String(localized: "Papier")
        case .system: String(localized: "Suit l'apparence")
        }
    }

    var detail: String {
        switch self {
        case .instrument: String(localized: "Fond noir, tracé ambre, à la manière d'un instrument de laboratoire.")
        case .slate: String(localized: "Fond gris anthracite, tracé bleu clair : plus doux dans une pièce sombre.")
        case .paper: String(localized: "Fond blanc, tracé encre : lisible en plein jour et pour les captures.")
        case .system: String(localized: "Fond de la fenêtre et couleur d'accentuation du système, clair ou sombre selon l'app.")
        }
    }

    /// Ground of the plot; nil draws on the window's own background.
    var ground: Color? {
        switch self {
        case .instrument: .black
        case .slate: Color(red: Self.slateGround.0, green: Self.slateGround.1, blue: Self.slateGround.2)
        case .paper: .white
        case .system: nil
        }
    }

    /// Forced on the plot so its axes and labels contrast with the ground.
    var colorScheme: ColorScheme? {
        switch self {
        case .instrument, .slate: .dark
        case .paper: .light
        case .system: nil
        }
    }

    var trace: Color {
        switch self {
        case .instrument: Theme.trace
        case .slate: Color(red: 0.47, green: 0.76, blue: 1.0)
        case .paper: Color(red: 0.10, green: 0.26, blue: 0.58)
        case .system: .accentColor
        }
    }

    /// The saved background drawn under the measurement: a neutral tone, distinct from every trace.
    var backgroundCurve: Color {
        switch self {
        case .instrument: Color(red: 0.62, green: 0.68, blue: 0.80)
        case .slate: Color(red: 0.70, green: 0.72, blue: 0.76)
        case .paper: Color(red: 0.45, green: 0.47, blue: 0.52)
        case .system: Color.secondary
        }
    }

    /// The continuum estimate and the detection bands.
    var continuum: Color {
        self == .paper ? Color(red: 0.05, green: 0.52, blue: 0.30) : Theme.ok
    }

    /// Ground of the spectrogram (red, green, blue): always dark, since its colour scale rises from it.
    var spectrogramGround: (Double, Double, Double) {
        self == .slate ? Self.slateGround : (0, 0, 0)
    }

    private static let slateGround = (0.115, 0.13, 0.155)

    /// Reads the theme, falling back on the old black-plot switch for settings saved before themes existed.
    static func migrate(_ defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: key) == nil, let dark = defaults.object(forKey: "plotDark") as? Bool, !dark else { return }
        defaults.set(PlotTheme.system.rawValue, forKey: key)
    }
}

/// A small picture of a plot theme, for Settings.
struct PlotThemeSwatch: View {
    let theme: PlotTheme
    let isSelected: Bool

    var body: some View {
        let ground = theme.ground ?? Color(nsColor: .textBackgroundColor)
        Canvas { context, size in
            var curve = Path()
            for step in 0...60 {
                let x = Double(step) / 60
                // A falling continuum with two peaks, enough to recognise a spectrum.
                let y = 0.75 * exp(-3 * x) + 0.45 * exp(-pow((x - 0.32) / 0.035, 2)) + 0.25 * exp(-pow((x - 0.7) / 0.04, 2))
                let point = CGPoint(x: x * size.width, y: size.height * (0.92 - 0.8 * y))
                if step == 0 { curve.move(to: point) } else { curve.addLine(to: point) }
            }
            context.stroke(curve, with: .color(theme.trace), lineWidth: 1.4)
        }
        .padding(6)
        .frame(width: 92, height: 54)
        .background(ground, in: RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.35), lineWidth: isSelected ? 2.5 : 1)
        )
        .accessibilityHidden(true)
    }
}

/// Small capital heading of a module.
struct ModuleLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .textCase(.uppercase)
            .tracking(0.8)
            .foregroundStyle(Theme.dim)
    }
}

/// An optional explanation, for those who want it: a small ⓘ that opens a popover.
struct InfoButton: View {
    let title: String
    let text: String
    @State private var isShown = false

    var body: some View {
        Button { isShown = true } label: {
            Image(systemName: "info.circle")
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Theme.dim)
        .help("Explication : \(title)")
        .accessibilityLabel("Explication : \(title)")
        .popover(isPresented: $isShown, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                Text(text)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(width: 380, alignment: .leading)
        }
    }
}

enum Explain {
    static let doseRate = String(localized: "Le débit de dose estime l'énergie déposée par le rayonnement gamma dans les tissus, par heure. Le bruit de fond naturel se situe en général entre 0,05 et 0,3 µSv/h. 1 µSv/h vaut environ 100 µR/h. La valeur fluctue : le pourcentage indique l'incertitude statistique de la mesure en cours.")
    static let spectrum = String(localized: "Chaque photon gamma détecté est classé selon son énergie, en keV. Un nucléide émet des photons d'énergies précises : ils forment des pics, sa signature. Le fond continu sous les pics vient des photons qui n'ont déposé qu'une partie de leur énergie dans le cristal (effet Compton). L'échelle logarithmique rend visibles à la fois les grands et les petits pics.")
    static let spectrogram = String(localized: "Le spectrogramme montre l'évolution du spectre dans le temps : l'énergie en abscisse, le temps vers le bas, la couleur selon le nombre de coups. Une source qui s'approche ou s'éloigne apparaît comme une bande qui s'allume ou s'éteint. « Points » dessine chaque cellule séparément ; « Continu » forme une image pleine, plus lisible quand le comptage est élevé.")
    static let background = String(localized: "Sans échantillon, le détecteur compte déjà : radon de l'air, potassium des murs, rayons cosmiques, et un peu de radioactivité propre à l'appareil. Ce spectre de référence, mesuré puis soustrait à durée égale, retire tout cela et ne laisse que ce qu'apporte l'échantillon. Plus le fond est mesuré longtemps, moins sa soustraction ajoute de bruit : pour chercher une trace faible, visez un fond au moins aussi long que la mesure de l'échantillon.")
    static let detection = String(localized: "Pour chaque raie du nucléide cherché, l'app ajuste la forme de pic du détecteur (une gaussienne de position et de largeur connues) sur un fond linéaire, par moindres carrés pondérés. Connaître la forme permet d'utiliser chaque canal avec son juste poids : c'est plus sensible que de compter les coups dans une fenêtre. Les raies sont ensuite combinées en une seule significativité, chacune pesant selon le signal attendu.\n\nLes limites de Currie (1968) restent la référence des laboratoires : au-dessus du seuil de décision L_C, on déclare une détection avec 5 % de fausses alarmes ; la limite de détection L_D est le signal qui serait détecté 95 fois sur 100.\n\nL'app ne calcule pas d'activité en becquerels : il faudrait connaître l'efficacité du détecteur et la géométrie de l'échantillon.")
    static let contributions = String(localized: "Part des coups nets de chaque nucléide parmi les pics attribués à une source identifiée. Ce n'est pas une activité : le détecteur voit mieux les basses énergies que les hautes, et cette efficacité n'est pas corrigée. Soustrayez le bruit de fond pour ne garder que la part de l'échantillon.")
    static let decayChain = String(localized: "Un noyau instable se transforme en un autre en émettant un rayonnement : alpha (il perd 2 protons et 2 neutrons, la masse baisse de 4), bêta moins (un neutron devient proton, le numéro atomique monte de 1), capture électronique ou bêta plus (il baisse de 1). Le produit est souvent instable à son tour : la chaîne se poursuit jusqu'à un noyau stable. Le diagramme place la masse en abscisse et le numéro atomique en ordonnée.")
    static let confidence = String(localized: "« 12/17 » : 12 des 17 raies attendues de cette source tombent sur un pic détecté. La barre pèse ces raies selon leur intensité et l'efficacité du détecteur : c'est la part du signal attendu qui est retrouvée, pas une probabilité. Elle monte avec la durée de mesure, sans atteindre le maximum : des raies voisines fusionnent en un seul pic et les plus faibles restent sous le seuil.\n\nTrès probable : au moins 3 raies et 60 % du signal. Probable : la raie principale et la moitié du signal. Possible : compatible, mais trop peu pour conclure. Improbable : presque rien du signal attendu, ou une raie isolée sous 150 keV à côté d'une source bien identifiée, dont elle est sans doute un rayon X ou une rétrodiffusion.")
    static let activity = String(localized: "En partant du nucléide parent pur, les descendants apparaissent peu à peu. Quand le parent vit beaucoup plus longtemps qu'eux, chaque descendant finit par se désintégrer aussi vite qu'il se forme : son activité rejoint celle du parent, c'est l'équilibre séculaire. Les courbes sont la solution exacte des équations de Bateman, en pourcentage de l'activité initiale du parent.")
}

/// Says that a result covers only the recent spectrum, which is why it moves from one second to the next.
struct RecentBadge: View {
    let window: TimeInterval

    var body: some View {
        Label(String(localized: "récent · \(RecentWindow.title(window))"), systemImage: "clock.arrow.circlepath")
            .font(.caption.weight(.medium))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(.orange)
            .help(RecentWindow.explanation(window))
            .accessibilityLabel(RecentWindow.explanation(window))
    }
}
