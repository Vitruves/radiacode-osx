import SwiftUI

/// Asked once per launch, when the first spectrum arrives: the device accumulates on its own, so the
/// measurement was started before the app opened, perhaps on another sample. Either it goes on, or the app
/// counts a new sample from now on, leaving the device's spectrum alone. Nothing is asked under a minute.
struct SessionPrompt: ViewModifier {
    let model: AppModel
    /// Another sheet is still up (the startup notice): the question waits for it to close.
    let isWaiting: Bool

    @State private var hasAsked = false
    @State private var isShown = false
    @State private var summary = ""

    func body(content: Content) -> some View {
        content
            // `hasSpectrum` flips once; the spectrum itself changes every second and is only read when it does.
            .onChange(of: model.hasSpectrum, initial: true) { ask() }
            .onChange(of: model.openedSample == nil) { ask() }
            .onChange(of: isWaiting) { ask() }
            .alert("Reprendre la mesure en cours ?", isPresented: $isShown) {
                Button("Reprendre") {}
                    .keyboardShortcut(.defaultAction)
                Button("Repartir de zéro") { model.startNewSample() }
            } message: {
                Text(summary)
            }
    }

    private func ask() {
        guard !hasAsked, !isWaiting, model.openedSample == nil, let spectrum = model.spectrum else { return }
        hasAsked = true
        guard spectrum.duration >= 60 else { return }
        summary = String(localized: "Une mesure de \(Format.duration(spectrum.duration)) (\(spectrum.total.formatted()) coups) est déjà en cours. Reprenez-la pour continuer, ou repartez de zéro pour mesurer un nouvel échantillon : l'app ne compte alors que ce qui arrive ensuite. Le spectre gardé dans le Radiacode et le bruit de fond enregistré ne sont pas touchés.")
        isShown = true
    }
}
