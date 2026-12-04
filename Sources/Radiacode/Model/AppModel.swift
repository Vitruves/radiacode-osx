import AppKit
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

    struct OpenedSample {
        let name: String
        let savedAt: Date
        let serialNumber: String?
        let spectrum: Spectrum
    }

    /// Counts added between two consecutive readings of the device spectrum (about one second).
    struct SpectrumSlice: Identifiable {
        let id = UUID()
        let date: Date
        let duration: TimeInterval
        let counts: [UInt32]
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
        let id = UUID()
        let serialNumber: String
        let target: TimeInterval?
        /// Set when the device acknowledges this acquisition's reset, before the next spectrum arrives.
        var hasReset = false
    }

    /// What the window shows; switched from the toolbar.
    enum Workspace: String, CaseIterable, Identifiable {
        case measure, analysis, detection, nuclides
        var id: Self { self }
    }

    /// An action that needs the user's confirmation before it runs.
    enum PendingAction: Hashable, Identifiable {
        case resetSpectrum, resetDose(serialNumber: String), recordBackground, clearBackground
        case acquireBackground(minutes: Int)
        case measureSample
        var id: Self { self }
    }

    // MARK: - Device state

    private(set) var connection = Connection.searching(String(localized: "Recherche du Radiacode…"))
    private(set) var reading: RealTimeReading?
    private(set) var status: DeviceStatus?
    /// Estimated gamma dose at the detector during live measurement in this app session (µSv).
    private(set) var sessionDose = 0.0
    private(set) var sessionDoseDuration: TimeInterval = 0
    @ObservationIgnored private var lastDoseReadingTime: TimeInterval?
    @ObservationIgnored private var readingExpiry: Task<Void, Never>?
    private static let maximumReadingGap: TimeInterval = 5
    @ObservationIgnored private var deviceSerial: String?
    private(set) var history: [RateSample] = []
    /// The current live sample, retained while an archive is open and across disconnections.
    private var liveSpectrum: Spectrum?
    var spectrum: Spectrum? { openedSample?.spectrum ?? liveSpectrum }
    var sampleSerialNumber: String? {
        if let openedSample { return openedSample.serialNumber }
        return deviceSerial
    }
    /// Whether a spectrum has been read. Menus and the toolbar depend on this rather than on the spectrum
    /// itself, which changes every second: a toolbar that is rebuilt closes the menu the user has open.
    private(set) var hasSpectrum = false
    /// The last reading of the device's own spectrum, which `spectrum` is counted from `baseline` on.
    @ObservationIgnored private var deviceSpectrum: Spectrum?
    private var baseline = SessionBaseline.load() {
        didSet { SessionBaseline.store(baseline) }
    }
    /// Whether the spectrum is a sample started in the app, counted from later than the device's own.
    var isOwnSample: Bool { baseline != nil }
    /// A saved sample shown in place of the live measurement, which goes on unseen meanwhile.
    private(set) var openedSample: OpenedSample?
    /// The measurement is held: what the device goes on counting is left out when it resumes.
    private(set) var isPaused = false
    /// Length at which the sample being measured is held on its own.
    private(set) var sampleTarget: TimeInterval?
    private(set) var slices: [SpectrumSlice] = []
    @ObservationIgnored private var lastSliceReading: Spectrum?
    /// Only this suffix of the spectrogram belongs to the current uninterrupted measurement.
    @ObservationIgnored private var recentSliceCount = 0

    // MARK: - Display and analysis

    private var liveSpectrumMode = SpectrumMode.accumulated
    var spectrumMode: SpectrumMode {
        get { openedSample == nil ? liveSpectrumMode : .accumulated }
        set {
            guard openedSample == nil, newValue != liveSpectrumMode else { return }
            liveSpectrumMode = newValue
            refreshDisplayedSpectrum()
        }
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

    private(set) var backgroundMismatch: Spectrum.BackgroundMismatch?
    var canUseBackground: Bool { hasSpectrum && background != nil && backgroundMismatch == nil }
    var compatibleBackground: Spectrum? {
        guard canUseBackground else { return nil }
        return background.map { corrected($0.spectrum) }
    }

    /// The background removed from the displayed spectrum, if any.
    var activeBackground: Spectrum? {
        subtractBackground ? compatibleBackground : nil
    }

    /// Correction of the device's energy calibration fitted on identified lines; nil when none is applied.
    private var liveCalibrationFit: CalibrationFit?
    private var archiveCalibrationFit: CalibrationFit?
    private(set) var calibrationFit: CalibrationFit? {
        get { openedSample == nil ? liveCalibrationFit : archiveCalibrationFit }
        set {
            if openedSample == nil { liveCalibrationFit = newValue } else { archiveCalibrationFit = newValue }
        }
    }
    var hasCalibrationCorrection: Bool { calibrationFit != nil }
    /// What correcting the calibration on the lines identified now would give, while none is applied: how far
    /// the device reads those lines from where they are. Nil when too few lines are sure enough to tell.
    private(set) var calibrationCheck: CalibrationFit?
    /// Duration of the spectrum the check was last made on: it is redone every 20 s of measurement, not every second.
    @ObservationIgnored private var calibrationCheckDuration: TimeInterval = -.infinity
    /// Spectra of known sources kept by the user, and the displayed spectrum explained as a sum of them.
    private(set) var references = ReferenceStore.load()
    private(set) var decomposition: Decomposition?
    private(set) var referenceCandidate: SpectralFingerprint.Match?
    var referenceInferenceEnabled = UserDefaults.standard.object(forKey: "referenceInferenceEnabled") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(referenceInferenceEnabled, forKey: "referenceInferenceEnabled")
            analyze()
        }
    }

    func setReferences(_ records: [ReferenceRecord]) {
        do {
            try ReferenceStore.save(records)
        } catch {
            errorMessage = String(localized: "Impossible d'enregistrer les références : \(error.localizedDescription)")
            return
        }
        references = records
        analyze()
    }

    /// The peak width measured on the clean lines of the accumulated spectrum, when it has some.
    private(set) var resolutionCheck: ResolutionEstimate?
    @ObservationIgnored private var resolutionCheckDuration: TimeInterval = -.infinity
    /// Peak width used by the analysis, over the 8.4 % at 662 keV it assumes by default. A property of the
    /// detector, so it is kept between launches.
    private(set) var resolutionScale = AppModel.storedResolutionScale {
        didSet {
            UserDefaults.standard.set(resolutionScale, forKey: "resolutionScale")
            analyze()
        }
    }
    private static var storedResolutionScale: Double {
        let saved = UserDefaults.standard.double(forKey: "resolutionScale")
        return (0.7...1.5).contains(saved) ? saved : 1
    }
    /// The measured width is known well enough, and far enough from the one in use, to be worth adopting.
    var canAdoptResolution: Bool {
        guard let check = resolutionCheck else { return false }
        return check.sigma <= 0.05 && (0.7...1.5).contains(check.scale) && abs(check.scale / resolutionScale - 1) >= 0.05
    }

    func adoptMeasuredResolution() {
        guard canAdoptResolution, let check = resolutionCheck else { return }
        resolutionScale = check.scale
    }

    func resetResolution() {
        resolutionScale = 1
    }

    /// For each peak, whether it comes from the sample or is in the recorded background too.
    private(set) var peakOrigins: [Peak.ID: Excess.Origin] = [:]
    /// Sources the fast screening held at the previous update of the same spectrum, with what that spectrum was.
    @ObservationIgnored private var held: (key: String, sources: Set<String>) = ("", [])

    /// How settled a background must be for "until stable" to stop. Set in Settings.
    var stabilityLevel: BackgroundStability.Level {
        BackgroundStability.Level(rawValue: UserDefaults.standard.string(forKey: "stabilityLevel") ?? "") ?? .standard
    }

    /// The background whose stability can be read band by band: the guided measurement under way, else the
    /// recorded one. Nil when there is neither, or before the measurement's first spectrum.
    var stabilitySubject: (spectrum: Spectrum, isRunning: Bool)? {
        if let acquisition {
            guard acquisition.hasReset, let liveSpectrum else { return nil }
            return (liveSpectrum, true)
        }
        return background.map { ($0.spectrum, false) }
    }

    /// Progress of the guided background measurement (0…1), or nil when none runs.
    var acquisitionProgress: Double? {
        guard let acquisition else { return nil }
        guard acquisition.hasReset, let spectrum = liveSpectrum else { return 0 }
        guard let target = acquisition.target else { return BackgroundStability.progress(of: spectrum, level: stabilityLevel) }
        return min(spectrum.duration / target, 1)
    }

    /// The same progress in words: elapsed and total time, or how settled the spectrum is.
    var acquisitionLabel: String {
        let elapsed = acquisition?.hasReset == true ? liveSpectrum?.duration ?? 0 : 0
        guard let target = acquisition?.target else {
            let progress = String(localized: "stabilité \(Format.number((acquisitionProgress ?? 0) * 100, digits: 0)) % · \(Format.clock(elapsed))")
            guard let spectrum = liveSpectrum, acquisition?.hasReset == true, let remaining = BackgroundStability.remainingTime(of: spectrum, level: stabilityLevel), remaining > 0 else { return progress }
            return progress + " · " + String(localized: "encore environ \(Format.duration(remaining))")
        }
        return "\(Format.clock(elapsed)) / \(Format.clock(target))"
    }

    @ObservationIgnored private let poller = DevicePoller()
    /// Sources already announced by the chime for the spectrum being counted.
    @ObservationIgnored private var announced: Set<String> = []
    /// Information and settings of the device, for the Device window.
    @ObservationIgnored let device = DeviceController()
    private static let historyLimit = 7200 // two hours of one reading per second
    private static let sliceLimit = 3600 // one hour of spectrogram

    init(background: BackgroundRecord? = BackgroundStore.load()) {
        self.background = background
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
        guard case .connected(let info) = connection else { return }
        cancelBackgroundAcquisition()
        poller.reset(.spectrum(acquisitionID: nil), serialNumber: info.serialNumber)
    }

    /// Starts a new sample in the app: the spectrum is counted from now on, and the device keeps its own.
    /// With a `target`, the measurement is held once it has lasted that long.
    func startNewSample(lasting target: TimeInterval? = nil) {
        guard let deviceSpectrum, let deviceSerial else { return }
        cancelBackgroundAcquisition()
        closeSample()
        clearLiveSample()
        baseline = SessionBaseline(serialNumber: deviceSerial, spectrum: deviceSpectrum)
        sampleTarget = target
    }

    func saveSample() {
        guard let spectrum else { return }
        do {
            try SampleFile.save(SampleFile(savedAt: openedSample?.savedAt ?? .now, serialNumber: sampleSerialNumber, spectrum: spectrum))
        } catch {
            errorMessage = String(localized: "Impossible d'enregistrer l'échantillon : \(error.localizedDescription)")
        }
    }

    func openSample() {
        do {
            guard let (file, name) = try SampleFile.open() else { return }
            show(file, named: name)
        } catch {
            errorMessage = String(localized: "Ce fichier n'est pas un échantillon enregistré par l'app : \(error.localizedDescription)")
        }
    }

    /// Shows a saved sample. The live measurement is set aside, and found again by `closeSample`.
    func show(_ file: SampleFile, named name: String) {
        openedSample = OpenedSample(name: name, savedAt: file.savedAt, serialNumber: file.serialNumber, spectrum: file.spectrum)
        archiveCalibrationFit = nil
        resetAnalysisHistory()
        refreshDisplayedSpectrum()
    }

    /// Returns to the current (possibly held) live measurement.
    func closeSample() {
        guard openedSample != nil else { return }
        openedSample = nil
        archiveCalibrationFit = nil
        resetAnalysisHistory()
        refreshDisplayedSpectrum()
    }

    private func resetAnalysisHistory() {
        announced = []
        held = ("", [])
        calibrationCheckDuration = -.infinity
        resolutionCheckDuration = -.infinity
        resolutionCheck = nil
    }

    /// Back to everything the device has accumulated.
    func showDeviceSpectrum() {
        closeSample()
        baseline = nil
        isPaused = false
        sampleTarget = nil
        lastSliceReading = nil
        recentSliceCount = 0
        if let deviceSpectrum { apply(.spectrum(deviceSpectrum)) }
    }

    func pauseMeasurement() {
        guard hasSpectrum, acquisition == nil, openedSample == nil else { return }
        isPaused = true
    }

    /// Resumes where the measurement was held: what the device counted meanwhile joins the baseline.
    func resumeMeasurement() {
        guard isPaused, openedSample == nil else { return }
        isPaused = false
        sampleTarget = nil
        if let deviceSpectrum, let spectrum, let deviceSerial, let before = deviceSpectrum.added(since: spectrum) {
            baseline = SessionBaseline(serialNumber: deviceSerial, spectrum: before)
        }
    }

    func requestDoseReset() {
        guard case .connected(let info) = connection, !info.serialNumber.isEmpty else { return }
        pendingAction = .resetDose(serialNumber: info.serialNumber)
    }

    func resetDose(serialNumber: String) {
        guard case .connected(let info) = connection, info.serialNumber == serialNumber else {
            errorMessage = RadiacodeError.disconnected.localizedDescription
            return
        }
        poller.reset(.dose, serialNumber: serialNumber)
    }

    /// Resets the spectrum to measure a sample against the saved background.
    func startSampleMeasurement() {
        guard isConnected, let liveSpectrum, let background, liveSpectrum.backgroundMismatch(with: background.spectrum) == nil else { return }
        closeSample()
        spectrumMode = .accumulated
        resetSpectrum()
        subtractBackground = true
    }

    func recordBackground(thenMeasureSample: Bool) {
        guard let spectrum, save(spectrum) else { return }
        if thenMeasureSample { startSampleMeasurement() }
    }

    func startBackgroundAcquisition(minutes: Int) {
        guard case .connected(let info) = connection else { return }
        closeSample()
        let request = BackgroundAcquisition(serialNumber: info.serialNumber, target: minutes > 0 ? TimeInterval(minutes * 60) : nil)
        acquisition = request
        isPaused = false
        sampleTarget = nil
        subtractBackground = false
        spectrumMode = .accumulated
        poller.reset(.spectrum(acquisitionID: request.id), serialNumber: info.serialNumber)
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
        recentSliceCount = 0
        refreshDisplayedSpectrum()
    }

    func exportSpectrum(as format: SpectrumExport.Format) {
        guard let spectrum else { return }
        do {
            try SpectrumExport.save(spectrum, background: background.flatMap { spectrum.backgroundMismatch(with: $0.spectrum) == nil ? $0.spectrum : nil },
                                    serialNumber: sampleSerialNumber, endedAt: openedSample?.savedAt ?? .now, format: format)
        } catch {
            errorMessage = String(localized: "Impossible d'exporter le spectre : \(error.localizedDescription)")
        }
    }

    func exportSpectrum() {
        guard let displayedSpectrum else { return }
        do {
            try SpectrumExport.save(displayedSpectrum, background: compatibleBackground)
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

    func apply(_ event: DevicePoller.Event) {
        switch event {
        case .connected(let info):
            connection = .connected(info)
            if let deviceSerial, deviceSerial != info.serialNumber {
                liveCalibrationFit = nil
                deviceSpectrum = nil
                history.removeAll()
                slices.removeAll()
                clearLiveSample()
            }
            deviceSerial = info.serialNumber
            reading = nil
            lastDoseReadingTime = nil
            lastSliceReading = nil
            if let acquisition, acquisition.serialNumber != info.serialNumber { cancelBackgroundAcquisition() }
        case .records(let records, let receivedAt):
            var rateSum = 0.0, rateCount = 0
            for record in records {
                switch record {
                case .realTime(let value):
                    reading = value
                    rateSum += value.doseRate
                    rateCount += 1
                    history.append(RateSample(date: .now, doseRate: value.doseRate, countRate: value.countRate))
                case .status(let value):
                    status = value
                }
            }
            if rateCount > 0 {
                accumulateDose(meanRate: rateSum / Double(rateCount), at: receivedAt)
                scheduleReadingExpiry(receivedAt: receivedAt)
            } else if let lastDoseReadingTime, receivedAt - lastDoseReadingTime > Self.maximumReadingGap {
                reading = nil
                self.lastDoseReadingTime = nil
            }
            if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        case .spectrum(var value):
            deviceSpectrum = value
            if let baseline {
                if baseline.serialNumber == deviceSerial, baseline.spectrum.energyCalibration == value.energyCalibration,
                   let added = value.added(since: baseline.spectrum) {
                    value = added
                } else if baseline.serialNumber == deviceSerial, value.isSameTick(as: baseline.spectrum) {
                    return // Keep these counts until the device clock advances.
                } else {
                    self.baseline = nil // The device was reset, or is another one: its spectrum is the measurement.
                }
            }
            if isPaused { return }
            guard lastSliceReading == nil || value != liveSpectrum else { return }
            if let previous = liveSpectrum, previous.energyCalibration != value.energyCalibration || previous.counts.count != value.counts.count {
                lastSliceReading = nil
                slices.removeAll()
                if openedSample == nil { resetAnalysisHistory() }
            }
            if let liveCalibrationFit, !liveCalibrationFit.applies(to: value) { self.liveCalibrationFit = nil }
            updateSlices(with: value)
            liveSpectrum = value
            if let sampleTarget, value.duration >= sampleTarget {
                isPaused = true
                NSSound(named: "Glass")?.play()
            }
            advanceAcquisition(with: value)
            if openedSample == nil { refreshDisplayedSpectrum() }
        case .spectrumReset(let id):
            deviceSpectrum = nil
            clearLiveSample()
            if let id, acquisition?.id == id { acquisition?.hasReset = true }
        case .resetFailed(let id, let message):
            if let id, acquisition?.id == id { cancelBackgroundAcquisition() }
            errorMessage = message
        case .failed(let message):
            lastDoseReadingTime = nil
            lastSliceReading = nil
            if connection != .searching(message) { connection = .searching(message) }
            reading = nil
            status = nil
        }
    }

    private func clearLiveSample() {
        lastSliceReading = nil
        recentSliceCount = 0
        liveSpectrum = nil
        baseline = nil
        isPaused = false
        sampleTarget = nil
        if openedSample == nil {
            resetAnalysisHistory()
            refreshDisplayedSpectrum()
        }
    }

    private func accumulateDose(meanRate: Double, at time: TimeInterval) {
        guard meanRate.isFinite, meanRate >= 0 else {
            lastDoseReadingTime = nil
            return
        }
        let previous = lastDoseReadingTime
        lastDoseReadingTime = time
        guard let previous else { return } // The initial USB buffer can predate the session.
        let seconds = time - previous
        // Polls normally arrive once a second. Avoid extrapolating across a prolonged loss of readings.
        guard seconds > 0, seconds <= Self.maximumReadingGap else { return }
        sessionDose += meanRate * seconds / 3600
        sessionDoseDuration += seconds
    }

    /// Also expire the display when USB is blocked and even empty buffers stop arriving.
    private func scheduleReadingExpiry(receivedAt: TimeInterval) {
        readingExpiry?.cancel()
        readingExpiry = Task { [weak self] in
            let remaining = receivedAt + Self.maximumReadingGap - ProcessInfo.processInfo.systemUptime
            if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
            guard !Task.isCancelled, let self, lastDoseReadingTime == receivedAt else { return }
            reading = nil
        }
    }

    private func updateSlices(with value: Spectrum) {
        if let previous = lastSliceReading, let slice = value.added(since: previous) {
            slices.append(SpectrumSlice(date: .now, duration: slice.duration, counts: slice.counts.map { UInt32(clamping: $0) }))
            if slices.count > Self.sliceLimit { slices.removeFirst(slices.count - Self.sliceLimit) }
            recentSliceCount = min(recentSliceCount + 1, slices.count)
        } else if let previous = lastSliceReading, value.isSameTick(as: previous) {
            // Device time is in whole seconds. Include these counts when the clock next advances.
            return
        } else {
            recentSliceCount = 0
            if openedSample == nil { held = ("", []) }
        }
        lastSliceReading = value
    }

    private func advanceAcquisition(with spectrum: Spectrum) {
        guard let acquisition, acquisition.hasReset else { return }
        let isDone = acquisition.target.map { spectrum.duration >= $0 }
            ?? (BackgroundStability.progress(of: spectrum, level: stabilityLevel) >= 1 || spectrum.duration >= BackgroundAcquisition.longest)
        guard isDone else { return }
        self.acquisition = nil
        if save(spectrum) { pendingAction = .measureSample }
    }

    private func refreshDisplayedSpectrum() {
        if hasSpectrum != (spectrum != nil) { hasSpectrum = spectrum != nil }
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
        let refined = GammaLibrary.$resolutionScale.withValue(resolutionScale) {
            CalibrationRefinement.refine(spectrum, analysis: SpectrumAnalyzer.analyze(spectrum, threshold: peakThreshold))
        }
        guard let fit = refined else {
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
        for slice in slices.suffix(recentSliceCount).reversed() {
            guard slice.date.addingTimeInterval(-slice.duration) >= cutoff,
                  duration + slice.duration <= recentWindow else { break }
            guard slice.counts.count == counts.count else { continue }
            duration += slice.duration
            for channel in counts.indices { counts[channel] += Int(slice.counts[channel]) }
        }
        return Spectrum(duration: duration, a0: spectrum.a0, a1: spectrum.a1, a2: spectrum.a2, counts: counts)
    }

    /// Everything that fits a peak shape uses the width chosen for this detector.
    private func analyze() {
        GammaLibrary.$resolutionScale.withValue(resolutionScale) { runAnalysis() }
    }

    private func runAnalysis() {
        let mismatch = background.flatMap { spectrum?.backgroundMismatch(with: $0.spectrum) }
        if backgroundMismatch != mismatch { backgroundMismatch = mismatch }
        // The screening keeps a source it held at the previous update unless the evidence clearly drops, which
        // stops a short spectrum from flickering. That memory only holds for the same kind of spectrum.
        let key = "\(spectrumMode)/\(recentWindow)/\(activeBackground != nil)"
        let holding = held.key == key ? held.sources : []
        referenceCandidate = referenceInferenceEnabled ? displayedSpectrum.flatMap(earlyCandidate) : nil
        var result = displayedSpectrum.map { SpectrumAnalyzer.analyze($0, background: activeBackground, threshold: peakThreshold, holding: holding) } ?? SpectrumAnalysis()
        peakOrigins = [:]
        var excessPeaks: [Peak] = []
        if let displayedSpectrum, let reference = background.map({ corrected($0.spectrum) }) {
            for item in BackgroundComparison.peaks(result.peaks, measurement: displayedSpectrum, background: reference) {
                let origin = item.excess.origin
                peakOrigins[item.id] = origin
                if origin == .sample || origin == .sampleAndBackground { excessPeaks.append(item.peak) }
            }
        }
        result.corroborate(with: referenceCandidate, excessPeaks: excessPeaks)
        analysis = result
        held = (key, Set(analysis.screening.detected.map(\.id)))
        // The live, accumulated spectrum only: the recent one names and drops sources from second to second.
        if openedSample == nil, spectrumMode == .accumulated {
            let probable = Set(analysis.isotopes.filter(\.isProbable).map(\.id))
            if !probable.isSubset(of: announced) { Sounds.chime() }
            announced.formUnion(probable)
        }
        checkCalibration()
        decomposition = displayedSpectrum.flatMap(decompose)
        sourceSearch = displayedSpectrum.flatMap { spectrum in
            GammaLibrary.source(id: detectionSourceID).map { Detection.search(spectrum, subtracting: activeBackground, source: $0, peaks: analysis.peaks) }
        }
    }

    private func earlyCandidate(_ displayed: Spectrum) -> SpectralFingerprint.Match? {
        guard let spectrum, let ambient = compatibleBackground else { return nil }
        let personal = references.compactMap { record -> SpectralFingerprint? in
            guard record.matches(spectrum, serialNumber: sampleSerialNumber), record.spectrum != spectrum,
                  let background = record.background else { return nil }
            return SpectralFingerprint(name: record.name, spectrum: corrected(record.spectrum), background: corrected(background))
        }
        let supported = ["RC-101-", "RC-102-", "RC-103-"].contains { sampleSerialNumber?.hasPrefix($0) == true }
        return SpectralFingerprint.match(for: displayed, background: ambient, personal: personal, includePublished: supported)
    }

    /// Measures where the lines of the identified sources sit in the device's own calibration.
    private func checkCalibration() {
        if spectrumMode == .accumulated, let spectrum, abs(spectrum.duration - resolutionCheckDuration) >= 20 {
            resolutionCheckDuration = spectrum.duration
            resolutionCheck = Resolution.measure(spectrum, analysis: analysis)
        }
        guard calibrationFit == nil, spectrumMode == .accumulated, let spectrum else {
            if calibrationCheck != nil { calibrationCheck = nil }
            calibrationCheckDuration = -.infinity
            return
        }
        guard abs(spectrum.duration - calibrationCheckDuration) >= 20 else { return }
        calibrationCheckDuration = spectrum.duration
        calibrationCheck = CalibrationRefinement.refine(spectrum, analysis: analysis)
    }

    /// Opens the nuclide workspace on the decay chain of `id`, when the library has it.
    func showNuclide(_ id: String) {
        guard DecayLibrary.nuclide(id) != nil else { return }
        selectedNuclide = id
        workspace = .nuclides
    }
}

private extension Spectrum {
    func isSameTick(as previous: Spectrum) -> Bool {
        duration == previous.duration && energyCalibration == previous.energyCalibration
            && counts.count == previous.counts.count && zip(counts, previous.counts).allSatisfy(>=)
    }
}

extension Spectrum.BackgroundMismatch {
    var explanation: String {
        switch self {
        case .channelCount: String(localized: "Fond inutilisable : vérifiez le nombre de canaux des deux spectres.")
        case .calibration: String(localized: "Fond inutilisable : les étalonnages en énergie diffèrent.")
        case .duration: String(localized: "Fond inutilisable : la durée de la référence doit être positive.")
        }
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
        case .resetDose: String(localized: "Réinitialiser la dose de l’appareil ?")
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
        case .resetDose(let serialNumber):
            return String(localized: "La dose cumulée enregistrée dans le Radiacode \(serialNumber) sera remise à zéro.")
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
