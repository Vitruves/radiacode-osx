import RadiacodeKit
import SwiftUI

/// The button that names the chosen nuclide and opens the periodic table to choose another.
struct NuclidePickerButton: View {
    @Binding var selection: String
    @State private var isShown = false

    var body: some View {
        let nuclide = DecayLibrary.nuclide(selection)
        Button { isShown = true } label: {
            Label("\(selection) · \(nuclide.map(ElementNames.fullName) ?? selection)", systemImage: "square.grid.3x3")
        }
        .help("Choisir un nucléide dans le tableau périodique")
        .popover(isPresented: $isShown, arrowEdge: .bottom) {
            PeriodicTable(selection: $selection, symbol: nuclide?.symbol) { isShown = false }
        }
    }
}

/// The periodic table, where the elements that have nuclides in the decay library can be clicked.
private struct PeriodicTable: View {
    @Binding var selection: String
    /// The element whose isotopes are listed under the table.
    @State var symbol: String?
    let onChoose: () -> Void

    private static let symbols = """
    H He Li Be B C N O F Ne Na Mg Al Si P S Cl Ar K Ca Sc Ti V Cr Mn Fe Co Ni Cu Zn Ga Ge As Se Br Kr \
    Rb Sr Y Zr Nb Mo Tc Ru Rh Pd Ag Cd In Sn Sb Te I Xe Cs Ba La Ce Pr Nd Pm Sm Eu Gd Tb Dy Ho Er Tm Yb Lu \
    Hf Ta W Re Os Ir Pt Au Hg Tl Pb Bi Po At Rn Fr Ra Ac Th Pa U Np Pu Am Cm Bk Cf Es Fm Md No Lr \
    Rf Db Sg Bh Hs Mt Ds Rg Cn Nh Fl Mc Lv Ts Og
    """.split(separator: " ").map(String.init)

    /// Unstable nuclides of the library, by element.
    private static let isotopes = Dictionary(grouping: DecayLibrary.parents, by: \.symbol)
    private static let cell: CGFloat = 32, gap: CGFloat = 3

    /// Row and column (from 0) of an element. Lanthanides and actinides sit in two rows under the table.
    private static func position(of atomicNumber: Int) -> (row: Int, column: Int) {
        switch atomicNumber {
        case 1: (0, 0)
        case 2: (0, 17)
        case 3...4: (1, atomicNumber - 3)
        case 5...10: (1, atomicNumber + 7)
        case 11...12: (2, atomicNumber - 11)
        case 13...18: (2, atomicNumber - 1)
        case 19...36: (3, atomicNumber - 19)
        case 37...54: (4, atomicNumber - 37)
        case 55...56: (5, atomicNumber - 55)
        case 57...71: (7, atomicNumber - 55)
        case 72...86: (5, atomicNumber - 69)
        case 87...88: (6, atomicNumber - 87)
        case 89...103: (8, atomicNumber - 87)
        default: (6, atomicNumber - 101)
        }
    }

    var body: some View {
        let step = Self.cell + Self.gap
        VStack(alignment: .leading, spacing: 12) {
            Text("Choisir un nucléide").font(.headline)
            ZStack(alignment: .topLeading) {
                ForEach(Array(Self.symbols.enumerated()), id: \.offset) { index, element in
                    let place = Self.position(of: index + 1)
                    // The two lower rows stand a little apart from the table.
                    let y = CGFloat(place.row) * step + (place.row >= 7 ? 8 : 0)
                    cell(element, atomicNumber: index + 1)
                        .offset(x: CGFloat(place.column) * step, y: y)
                }
            }
            .frame(width: 18 * step - Self.gap, height: 9 * step + 8 - Self.gap, alignment: .topLeading)

            Divider()
            if let symbol, let isotopes = Self.isotopes[symbol] {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Isotopes : \(ElementNames.name(of: symbol))").font(.subheadline.weight(.semibold))
                    FlowLayout(spacing: 6) {
                        ForEach(isotopes.sorted { $0.massNumber > $1.massNumber }) { nuclide in
                            Button { choose(nuclide.id) } label: {
                                VStack(spacing: 1) {
                                    Text(nuclide.id).fontWeight(.semibold)
                                    Text(Format.span(nuclide.halfLife ?? 0)).font(.caption2).foregroundStyle(.secondary)
                                }
                                .monospacedDigit()
                                .padding(.horizontal, 4)
                            }
                            .buttonStyle(.bordered)
                            .tint(nuclide.id == selection ? Color.accentColor : nil)
                        }
                    }
                }
            } else {
                Text("Les éléments en couleur ont des nucléides dans la bibliothèque : cliquez-en un.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 18 * step - Self.gap + 32, alignment: .leading)
    }

    private func cell(_ element: String, atomicNumber: Int) -> some View {
        let isAvailable = Self.isotopes[element] != nil
        let isCurrent = element == symbol
        return Button {
            guard let isotopes = Self.isotopes[element] else { return }
            symbol = element
            if isotopes.count == 1 { choose(isotopes[0].id) }
        } label: {
            VStack(spacing: 0) {
                Text(verbatim: "\(atomicNumber)").font(.system(size: 7)).opacity(0.7)
                Text(verbatim: element).font(.system(size: 12, weight: isAvailable ? .bold : .regular))
            }
            .frame(width: Self.cell, height: Self.cell)
            .foregroundStyle(isCurrent ? Color.white : isAvailable ? Color.accentColor : Color.secondary.opacity(0.6))
            .background(isCurrent ? Color.accentColor : isAvailable ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
        .help(isAvailable ? ElementNames.name(of: element).capitalized : "")
        .accessibilityLabel(ElementNames.name(of: element))
    }

    private func choose(_ id: String) {
        selection = id
        onChoose()
    }
}
