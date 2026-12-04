import Foundation
import Observation
import RadiacodeKit

/// Everything the window shows, fed by `DevicePoller`.
@Observable @MainActor
final class AppModel {
    enum Connection: Equatable {
        case searching(String)
        case connected(RadiacodeDevice.Info)
    }

    struct RateSample: Identifiable {
        let id = UUID()
        let date: Date
        let doseRate: Double // µSv/h
        let countRate: Double // cps
    }

    /// Counts added between two consecutive readings of the device spectrum (about one second).
    struct SpectrumSlice: Identifiable {
        let id = UUID()
        let date: Date
        let duration: TimeInterval
        let counts: [UInt16]
    }

    enum SpectrumMode: String, CaseIterable, Identifiable {
        case accumulated, recent
        var id: Self { self }
    }

    /// A guided background measurement: the spectrum is reset, then saved once it covers `target` seconds,
    /// or, without a target, once its shape has settled.
    struct BackgroundAcquisition: Equatable {
        /// Longest a measurement without a target may last.
        static let longest: TimeInterval = 12 * 3600
        let target: TimeInterval?
        /// Set once a freshly reset spectrum is seen, so a reading taken before the reset is never saved.
        var hasReset = false
    }

    /// What the window shows; switched from the toolbar.
    enum Workspace: String, CaseIterable, Identifiable {
        case measure, analysis, detection, nuclides
        var id: Self { self }
    }

    /// An action that needs the user's confirmation before it runs.
    enum PendingAction: Hashable, Identifiable {
        case resetSpectrum, resetDose, recordBackground, clearBackground
        case acquireBackground(minutes: Int)
        case measureSample
        var id: Self { self }
    }

    // MARK: - Device state

    private(set) var connection = Connection.searching(String(localized: "Recherche du Radiacode…"))
    private(set) var reading: RealTimeReading?
    private(set) var status: DeviceStatus?
    private(set) var history: [RateSample] = []
    /// The device's accumulated spectrum. Kept after a disconnection so it stays readable.
    private(set) var spectrum: Spectrum? {
        didSet { if hasSpectrum != (spectrum != nil) { hasSpectrum = spectrum != nil } }
    }
    /// Whether a spectrum has been read. Menus and the toolbar depend on this rather than on the spectrum
    /// itself, which changes every second: a toolbar that is rebuilt closes the menu the user has open.
    private(set) var hasSpectrum = false
    private(set) var slices: [SpectrumSlice] = []

    // MARK: - Display and analysis

    var spectrumMode = SpectrumMode.accumulated {
        didSet { refreshDisplayedSpectrum() }
    }
    /// Length of the "recent" spectrum, in seconds. Kept between launches, and set in Settings too.
    var recentWindow = AppModel.stored("recentWindow", among: [10, 30, 60, 300], default: 60) {
        didSet {
            UserDefaults.standard.set(recentWindow, forKey: "recentWindow")
            refreshDisplayedSpectrum()
        }
    }
    /// The spectrum shown and analysed: accumulated, or only the last `recentWindow` seconds.
    private(set) var displayedSpectrum: Spectrum?
    private(set) var analysis = SpectrumAnalysis()
    var referenceSources: Set<String> = []
    var workspace = Workspace(rawValue: UserDefaults.standard.string(forKey: "workspace") ?? "") ?? .measure {
        didSet { UserDefaults.standard.set(workspace.rawValue, forKey: "workspace") }
    }
    /// Peak significance required, in σ. Kept between launches, and set in Settings too.
    var peakThreshold = AppModel.stored("peakThreshold", among: [3, 4, 5], default: PeakFinder.defaultThreshold) {
        didSet {
            UserDefaults.standard.set(peakThreshold, forKey: "peakThreshold")
            analyze()
        }
    }
    /// The source looked for in the detection workspace.
    var detectionSourceID = "Cs-137" {
        didSet { analyze() }
    }
    private(set) var sourceSearch: SourceSearch?
    /// The parent shown in the nuclide workspace.
    var selectedNuclide = "Th-232"

    // MARK: - Background

    private(set) var background: BackgroundRecord?
    private(set) var acquisition: BackgroundAcquisition?
    var subtractBackground = false {
        didSet { analyze() }
    }

    var pendingAction: PendingAction?
    var errorMessage: String?

    var isConnected: Bool {
        if case .connected = connection { true } else { false }
    }

    /// The background removed from the displayed spectrum, if any.
    var activeBackground: Spectrum? {
        subtractBackground ? background.map { corrected($0.spectrum) } : nil
    }

    /// Correction of the device's energy calibration fitted on identified lines; nil when none is applied.
    private(set) var calibrationFit: CalibrationFit? {
        didSet { hasCalibrationCorrection = calibrationFit != nil }
    }
    /// Stable flag for the menus, which must not follow per-second state.
    private(set) var hasCalibrationCorrection = false
    /// For each peak, whether it comes from the sample or is in the recorded background too.
    private(set) var peakOrigins: [Peak.ID: Excess.Origin] = [:]
    /// Sources the fast screening held at the previous update of the same spectrum, with what that spectrum was.
    @ObservationIgnored private var held: (key: String, sources: Set<String>) = ("", [])

    /// How settled a background must be for "until stable" to stop. Set in Settings.
    var stabilityLevel: BackgroundStability.Level {
        BackgroundStability.Level(rawValue: UserDefaults.standard.string(forKey: "stabilityLevel") ?? "") ?? .standard
    }

    /// Progress of the guided background measurement (0…1), or nil when none runs.
    var acquisitionProgress: Double? {
        guard let acquisition else { return nil }
        guard acquisition.hasReset, let spectrum else { return 0 }
        guard let target = acquisition.target else { return BackgroundStability.progress(of: spectrum, level: stabilityLevel) }
        return min(spectrum.duration / target, 1)
    }

    /// The same progress in words: elapsed and total time, or how settled the spectrum is.
    var acquisitionLabel: String {
        let elapsed = acquisition?.hasReset == true ? spectrum?.duration ?? 0 : 0
        guard let target = acquisition?.target else {
            let progress = String(localized: "stabilité \(Format.number((acquisitionProgress ?? 0) * 100, digits: 0)) % · \(Format.clock(elapsed))")
            guard let spectrum, acquisition?.hasReset == true, let remaining = BackgroundStability.remainingTime(of: spectrum, level: stabilityLevel), remaining > 0 else { return progress }
            return progress + " · " + String(localized: "encore environ \(Format.duration(remaining))")
        }
        return "\(Format.clock(elapsed)) / \(Format.clock(target))"
    }

    @ObservationIgnored private let poller = DevicePoller()
    /// Information and settings of the device, for the Device window.
    @ObservationIgnored let device = DeviceController()
    private static let historyLimit = 7200 // two hours of one reading per second
    private static let sliceLimit = 3600 // one hour of spectrogram

    init() {
        background = BackgroundStore.load()
    }

    /// A saved choice, if it is still one of those offered.
    private static func stored(_ key: String, among choices: [Double], default value: Double) -> Double {
        let saved = UserDefaults.standard.double(forKey: key)
        return choices.contains(saved) ? saved : value
    }

    func start() {
        device.attach(to: poller)
        poller.start { [weak self] event in self?.apply(event) }
    }

    // MARK: - Actions

    func resetSpectrum() {
        poller.resetSpectrum()
    }

    func resetDose() {
        poller.resetDose()
    }

    /// Resets the spectrum to measure a sample against the saved background.
    func startSampleMeasurement() {
        spectrumMode = .accumulated
        resetSpectrum()
        subtractBackground = background != nil
    }

    func recordBackground(thenMeasureSample: Bool) {
        guard let spectrum, save(spectrum) else { return }
        if thenMeasureSample { startSampleMeasurement() }
    }

    func startBackgroundAcquisition(minutes: Int) {
        acquisition = BackgroundAcquisition(target: minutes > 0 ? TimeInterval(minutes * 60) : nil)
        subtractBackground = false
        spectrumMode = .accumulated
        resetSpectrum()
    }

    func cancelBackgroundAcquisition() {
        acquisition = nil
    }

    func clearBackground() {
        do {
            try BackgroundStore.delete()
        } catch {
            errorMessage = String(localized: "Impossible de supprimer le bruit de fond : \(error.localizedDescription)")
            return
        }
        background = nil
        subtractBackground = false
    }

    func toggleReference(_ sourceID: String) {
        if referenceSources.contains(sourceID) { referenceSources.remove(sourceID) } else { referenceSources.insert(sourceID) }
    }

    func clearSpectrogram() {
        slices.removeAll()
        refreshDisplayedSpectrum()
    }

    func exportSpectrum() {
        guard let displayedSpectrum else { return }
        do {
            try SpectrumExport.save(displayedSpectrum, background: background?.spectrum)
        } catch {
            errorMessage = String(localized: "Impossible d'exporter le spectre : \(error.localizedDescription)")
        }
    }

    @discardableResult
    private func save(_ spectrum: Spectrum) -> Bool {
        let record = BackgroundRecord(spectrum: spectrum, recordedAt: .now)
        do {
            try BackgroundStore.save(record)
        } catch {
            errorMessage = String(localized: "Impossible d'enregistrer le bruit de fond : \(error.localizedDescription)")
            return false
        }
        background = record
        analyze()
        return true
    }

    // MARK: - Device events

    private func apply(_ event: DevicePoller.Event) {
        switch event {
        case .connected(let info):
            connection = .connected(info)
        case .records(let records):
            for record in records {
                switch record {
                case .realTime(let value):
                    reading = value
                    history.append(RateSample(date: .now, doseRate: value.doseRate, countRate: value.countRate))
                case .status(let value):
                    status = value
                }
            }
            if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        case .spectrum(let value):
            guard value != spectrum else { return }
            if let previous = spectrum, let slice = value.added(since: previous) {
                slices.append(SpectrumSlice(date: .now, duration: slice.duration, counts: slice.counts.map { UInt16(clamping: $0) }))
                if slices.count > Self.sliceLimit { slices.removeFirst(slices.count - Self.sliceLimit) }
            }
            spectrum = value
            advanceAcquisition(with: value)
            refreshDisplayedSpectrum()
        case .failed(let message):
            if connection != .searching(message) { connection = .searching(message) }
            reading = nil
            status = nil
        }
    }

    private func advanceAcquisition(with spectrum: Spectrum) {
        guard var acquisition else { return }
        if !acquisition.hasReset, spectrum.duration <= 5 { acquisition.hasReset = true }
        self.acquisition = acquisition
        guard acquisition.hasReset else { return }
        let isDone = acquisition.target.map { spectrum.duration >= $0 }
            ?? (BackgroundStability.progress(of: spectrum, level: stabilityLevel) >= 1 || spectrum.duration >= BackgroundAcquisition.longest)
        guard isDone else { return }
        self.acquisition = nil
        if save(spectrum) { pendingAction = .measureSample }
    }

    private func refreshDisplayedSpectrum() {
        let shown: Spectrum? = switch spectrumMode {
        case .accumulated: spectrum
        case .recent: spectrum.map(recentSpectrum)
        }
        displayedSpectrum = shown.map(corrected)
        analyze()
    }

    /// The spectrum with the corrected energy calibration, when the user asked for one.
    private func corrected(_ spectrum: Spectrum) -> Spectrum {
        calibrationFit?.applied(to: spectrum) ?? spectrum
    }

    /// Fits a corrected energy calibration on the lines identified in the accumulated spectrum. It only changes
    /// what the app displays and analyses: nothing is written to the device.
    func refineCalibration() {
        guard let spectrum else { return }
        let analysis = SpectrumAnalyzer.analyze(spectrum, threshold: peakThreshold)
        guard let fit = CalibrationRefinement.refine(spectrum, analysis: analysis) else {
            errorMessage = String(localized: "Pas assez de raies sûres pour corriger l'étalonnage : il faut au moins trois raies identifiées, bien réparties en énergie. Laissez la mesure s'accumuler sur une source à plusieurs raies (thorium, radium).")
            return
        }
        calibrationFit = fit
        refreshDisplayedSpectrum()
    }

    func clearCalibrationCorrection() {
        calibrationFit = nil
        refreshDisplayedSpectrum()
    }

    /// Sum of the slices of the last `recentWindow` seconds, with the device's calibration.
    private func recentSpectrum(calibratedLike spectrum: Spectrum) -> Spectrum {
        let cutoff = (slices.last?.date ?? .now).addingTimeInterval(-recentWindow)
        var counts = [Int](repeating: 0, count: spectrum.counts.count)
        var duration: TimeInterval = 0
        for slice in slices.reversed() {
            guard slice.date > cutoff else { break }
            guard slice.counts.count == counts.count else { continue }
            duration += slice.duration
            for channel in counts.indices { counts[channel] += Int(slice.counts[channel]) }
        }
        return Spectrum(duration: duration, a0: spectrum.a0, a1: spectrum.a1, a2: spectrum.a2, counts: counts)
    }

    private func analyze() {
        // The screening keeps a source it held at the previous update unless the evidence clearly drops, which
        // stops a short spectrum from flickering. That memory only holds for the same kind of spectrum.
        let key = "\(spectrumMode)/\(recentWindow)/\(activeBackground != nil)"
        let holding = held.key == key ? held.sources : []
        analysis = displayedSpectrum.map { SpectrumAnalyzer.analyze($0, background: activeBackground, threshold: peakThreshold, holding: holding) } ?? SpectrumAnalysis()
        held = (key, Set(analysis.screening.detected.map(\.id)))
        peakOrigins = [:]
        if let displayedSpectrum, let reference = background.map({ corrected($0.spectrum) }) {
            for item in BackgroundComparison.peaks(analysis.peaks, measurement: displayedSpectrum, background: reference) {
                peakOrigins[item.id] = item.excess.origin
            }
        }
        sourceSearch = displayedSpectrum.flatMap { spectrum in
            GammaLibrary.source(id: detectionSourceID).map { Detection.search(spectrum, subtracting: activeBackground, source: $0, peaks: analysis.peaks) }
        }
    }

    /// Opens the nuclide workspace on the decay chain of `id`, when the library has it.
    func showNuclide(_ id: String) {
        guard DecayLibrary.nuclide(id) != nil else { return }
        selectedNuclide = id
        workspace = .nuclides
    }
}

extension AppModel.Workspace {
    var title: String {
        switch self {
        case .measure: String(localized: "Mesure")
        case .analysis: String(localized: "Analyse")
        case .detection: String(localized: "Détection")
        case .nuclides: String(localized: "Nucléides")
        }
    }

    var help: String {
        switch self {
        case .measure: String(localized: "L'essentiel : débit de dose, spectre et sources reconnues")
        case .analysis: String(localized: "Tous les réglages du spectre, spectrogramme, historique et panneau d'analyse")
        case .detection: String(localized: "Recherche fine d'un nucléide peu présent")
        case .nuclides: String(localized: "Chaînes de désintégration, activités dans le temps et calculateur")
        }
    }
}

extension AppModel.SpectrumMode {
    var title: String {
        switch self {
        case .accumulated: String(localized: "Cumulé")
        case .recent: String(localized: "Récent")
        }
    }
}

extension AppModel {
    func title(for action: PendingAction) -> String {
        switch action {
        case .resetSpectrum: String(localized: "Réinitialiser le spectre ?")
        case .resetDose: String(localized: "Réinitialiser la dose cumulée ?")
        case .recordBackground: String(localized: "Enregistrer le spectre comme bruit de fond ?")
        case .clearBackground: String(localized: "Supprimer le bruit de fond ?")
        case .acquireBackground(let minutes):
            minutes > 0 ? String(localized: "Mesurer le bruit de fond pendant \(minutes) min ?") : String(localized: "Mesurer le bruit de fond jusqu'à stabilité ?")
        case .measureSample: String(localized: "Bruit de fond enregistré")
        }
    }

    func message(for action: PendingAction) -> String {
        switch action {
        case .resetSpectrum:
            return String(localized: "Le spectre accumulé dans le Radiacode sera effacé et la mesure repartira de zéro.")
        case .resetDose:
            return String(localized: "La dose cumulée enregistrée dans le Radiacode sera remise à zéro.")
        case .recordBackground:
            guard let spectrum else { return "" }
            var text = String(localized: "Le spectre actuel (\(Format.duration(spectrum.duration)), \(spectrum.total.formatted()) coups) servira de référence. ")
                + String(localized: "« Enregistrer et mesurer un échantillon » réinitialise ensuite le spectre, fond soustrait.")
            if spectrum.duration < 600 {
                text += String(localized: "\n\nMoins de 10 minutes de mesure : le fond sera bruité. Mesurez plutôt 30 minutes ou plus, sans échantillon.")
            }
            return text
        case .clearBackground:
            return String(localized: "Le spectre de référence enregistré sera supprimé.")
        case .acquireBackground(let minutes):
            let text = String(localized: "Éloignez tout échantillon du détecteur. Le spectre de l'appareil est remis à zéro, puis enregistré automatiquement comme référence à la fin de la mesure.")
            guard minutes == 0 else { return text }
            return text + "\n\n" + String(localized: "La mesure s'arrête d'elle-même quand la forme du spectre ne bouge plus : au moins 10 minutes, en général une demi-heure dans un fond naturel.")
        case .measureSample:
            return String(localized: "Placez l'échantillon contre le détecteur puis lancez la mesure : le spectre repart de zéro et le bruit de fond est soustrait.")
        }
    }
}
