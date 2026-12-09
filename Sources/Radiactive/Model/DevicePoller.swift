import Foundation
import Observation
import RadiacodeKit

/// Runs every USB call on one serial queue: connects, polls once a second, and reconnects after any error.
final class DevicePoller {
    enum Event {
        case connected(RadiacodeDevice.Info)
        case records([DeviceRecord], receivedAtUptime: TimeInterval)
        case spectrum(Spectrum)
        case spectrumReset(acquisitionID: UUID?)
        case resetFailed(acquisitionID: UUID?, message: String)
        case failed(String)
    }

    /// What `DeviceController` needs beyond `Event`, kept apart so that `Event` keeps its cases.
    enum Detail {
        case connected(RadiacodeDevice.Info, sessionID: UUID)
        case buffer(DataBuffer)
        case disconnected
    }

    private let queue = DispatchQueue(label: "Radiactive.usb")
    private var timer: DispatchSourceTimer?
    private var onEvent: (@MainActor (Event) -> Void)?
    private var onDetail: (@MainActor (Detail) -> Void)? // only touched on `queue`
    private var device: RadiacodeDevice? // only touched on `queue`

    private var sessionID: UUID? // only touched on `queue`

    /// Call from the main thread.
    func start(onEvent: @escaping @MainActor (Event) -> Void) {
        guard timer == nil else { return }
        self.onEvent = onEvent
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 1)
        timer.setEventHandler { [weak self] in self?.poll() }
        timer.resume()
        self.timer = timer
    }

    /// Also delivers connections, whole data buffers and disconnections to `handler`. Call before `start`.
    func observeDetails(_ handler: @escaping @MainActor (Detail) -> Void) {
        queue.async { [weak self] in self?.onDetail = handler }
    }

    enum Reset {
        case dose
        case spectrum(acquisitionID: UUID?)

        var acquisitionID: UUID? {
            if case .spectrum(let id) = self { return id }
            return nil
        }
    }

    func reset(_ command: Reset, serialNumber: String) {
        queue.async { [weak self] in
            guard let self else { return }
            guard !serialNumber.isEmpty, let device, device.info.serialNumber == serialNumber else {
                emit(.resetFailed(acquisitionID: command.acquisitionID, message: RadiacodeError.disconnected.localizedDescription))
                return
            }
            do {
                switch command {
                case .dose: try device.resetDose()
                case .spectrum(let id):
                    try device.resetSpectrum()
                    emit(.spectrumReset(acquisitionID: id))
                    poll()
                }
            } catch {
                emit(.resetFailed(acquisitionID: command.acquisitionID, message: error.localizedDescription))
                if case RadiacodeError.rejected = error { return }
                drop(error)
            }
        }
    }

    /// Runs only on the connection the caller saw, even when the same detector has since reconnected.
    func perform<T>(on sessionID: UUID, _ body: @escaping (RadiacodeDevice) throws -> T, completion: @escaping @MainActor (Result<T, Error>) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            let result: Result<T, Error>
            if self.sessionID == sessionID, let device {
                do {
                    result = .success(try body(device))
                } catch {
                    switch error as? RadiacodeError {
                    case .rejected, .invalidArgument, nil: break
                    default: drop(error)
                    }
                    result = .failure(error)
                }
            } else {
                result = .failure(RadiacodeError.disconnected)
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(result) } }
        }
    }

    private func poll() {
        withDevice { device in
            let buffer = try device.readDataBufferContents()
            emit(.records(buffer.records, receivedAtUptime: ProcessInfo.processInfo.systemUptime))
            emitDetail(.buffer(buffer))
            emit(.spectrum(try device.readSpectrum()))
        }
    }

    /// Runs `body` on the open session, opening one first if needed. Any error drops the session,
    /// which releases the USB interface, so the next poll reconnects from scratch.
    private func withDevice(_ body: (RadiacodeDevice) throws -> Void) {
        do {
            let session = try device ?? connect()
            try body(session)
        } catch {
            drop(error)
        }
    }

    private func drop(_ error: Error) {
        if device != nil { emitDetail(.disconnected) }
        device = nil
        sessionID = nil
        emit(.failed(error.localizedDescription))
    }

    private func connect() throws -> RadiacodeDevice {
        let session = try RadiacodeDevice()
        let id = UUID()
        device = session
        sessionID = id
        emit(.connected(session.info))
        emitDetail(.connected(session.info, sessionID: id))
        return session
    }

    private func emit(_ event: Event) {
        guard let onEvent else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated { onEvent(event) }
        }
    }

    private func emitDetail(_ detail: Detail) {
        guard let onDetail else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated { onDetail(detail) }
        }
    }
}

/// Device identity, state, settings and event log for `DeviceView`, fed by a `DevicePoller`.
/// Reads run when the device connects and on `refresh()`; each setting change is written, then read back.
@Observable @MainActor
final class DeviceController {
    struct LoggedEvent: Identifiable {
        let id = UUID()
        /// When the app received it: buffer timestamps are unreliable (cdump/radiacode#40).
        let received: Date
        let event: DeviceEvent
    }

    private(set) var info: RadiacodeDevice.Info?
    private(set) var versions: DeviceVersions?
    private(set) var hardwareSerial: String?
    private(set) var settings: DeviceSettings?
    private(set) var alarmLimits: AlarmLimits?
    private(set) var diagnostics: DeviceDiagnostics?
    private(set) var calibration: EnergyCalibration?
    /// Spectrum since power-on, unaffected by spectrum resets.
    private(set) var accumulatedSpectrum: Spectrum?
    private(set) var configuration: String?
    private(set) var status: DeviceStatus?
    private(set) var lastDoseRateEntry: DoseRateEntry?
    /// Newest first.
    private(set) var events: [LoggedEvent] = []
    private(set) var sessionID: UUID?
    private var pendingOperations = 0
    var isBusy: Bool { pendingOperations > 0 }
    private(set) var lastError: String?

    var isConnected: Bool { info != nil }

    /// Labels of the screen timeouts as the device names them, by register value.
    var displayOffTimeLabels: [String] {
        configuration.map { DeviceSettings.displayOffTimeLabels(inConfiguration: $0) } ?? []
    }

    /// Threshold ranges the device accepts, from its configuration.
    var alarmRanges: AlarmRanges? {
        configuration.flatMap(AlarmRanges.init(configuration:))
    }

    @ObservationIgnored private var poller: DevicePoller?
    private static let eventLimit = 500

    nonisolated init() {}

    /// Call once, before `poller.start`.
    func attach(to poller: DevicePoller) {
        self.poller = poller
        poller.observeDetails { [weak self] detail in self?.apply(detail) }
    }

    /// Reads identity, settings, thresholds, sensors, calibration and the power-on spectrum again.
    func refresh() {
        run({ device in
            Snapshot(
                versions: try device.readVersions(),
                hardwareSerial: try device.readHardwareSerial(),
                configuration: try device.readConfiguration(),
                settings: try device.readSettings(),
                alarmLimits: try device.readAlarmLimits(),
                diagnostics: try device.readDiagnostics(),
                calibration: try device.readEnergyCalibration(),
                accumulatedSpectrum: try device.readAccumulatedSpectrum()
            )
        }) { [weak self] snapshot in
            guard let self else { return }
            versions = snapshot.versions
            hardwareSerial = snapshot.hardwareSerial
            configuration = snapshot.configuration
            settings = snapshot.settings
            alarmLimits = snapshot.alarmLimits
            diagnostics = snapshot.diagnostics
            calibration = snapshot.calibration
            accumulatedSpectrum = snapshot.accumulatedSpectrum
        }
    }

    func clearEvents() {
        events.removeAll()
    }

    // MARK: - Settings

    func setSoundEnabled(_ on: Bool) { change { try $0.setSoundEnabled(on) } }
    func setVibrationEnabled(_ on: Bool) { change { try $0.setVibrationEnabled(on) } }
    func setSoundTriggers(_ triggers: AlertTriggers) { change { try $0.setSoundTriggers(triggers) } }
    func setVibrationTriggers(_ triggers: AlertTriggers) { change { try $0.setVibrationTriggers(triggers) } }
    func setDisplayBrightness(_ level: Int) { change { try $0.setDisplayBrightness(level) } }
    func setDisplayOffTime(_ time: DisplayOffTime) { change { try $0.setDisplayOffTime(time) } }
    func setDisplayDirection(_ direction: DisplayDirection) { change { try $0.setDisplayDirection(direction) } }
    func setDisplayUnits(_ units: DisplayUnits) { change { try $0.setDisplayUnits(units) } }
    func setAlarmLimits(_ limits: AlarmLimits) { change { try $0.setAlarmLimits(limits) } }

    func playSignal() {
        run({ try $0.playSignal() }) { _ in }
    }

    // MARK: - Private

    private struct Snapshot {
        var versions: DeviceVersions
        var hardwareSerial: String
        var configuration: String
        var settings: DeviceSettings
        var alarmLimits: AlarmLimits
        var diagnostics: DeviceDiagnostics
        var calibration: EnergyCalibration
        var accumulatedSpectrum: Spectrum
    }

    /// Writes, then reads settings and thresholds back so the view shows what the device really holds,
    /// including after a refusal.
    private func change(_ write: @escaping (RadiacodeDevice) throws -> Void) {
        run({ device in
            var failure: Error?
            do { try write(device) } catch { failure = error }
            let state = (try device.readSettings(), try device.readAlarmLimits())
            if let failure { throw ChangeFailure(error: failure, settings: state.0, alarmLimits: state.1) }
            return state
        }) { [weak self] state in
            self?.settings = state.0
            self?.alarmLimits = state.1
        }
    }

    private struct ChangeFailure: Error {
        let error: Error
        let settings: DeviceSettings
        let alarmLimits: AlarmLimits
    }

    private func run<T>(_ body: @escaping (RadiacodeDevice) throws -> T, then apply: @escaping @MainActor (T) -> Void) {
        guard let poller, let sessionID else { return }
        pendingOperations += 1
        poller.perform(on: sessionID, body) { [weak self] result in
            guard let self, self.sessionID == sessionID else { return }
            pendingOperations -= 1
            switch result {
            case .success(let value):
                lastError = nil
                apply(value)
            case .failure(let failure as ChangeFailure):
                settings = failure.settings
                alarmLimits = failure.alarmLimits
                lastError = failure.error.localizedDescription
            case .failure(let error):
                lastError = error.localizedDescription
            }
        }
    }

    private func apply(_ detail: DevicePoller.Detail) {
        switch detail {
        case .connected(let info, let sessionID):
            self.sessionID = sessionID
            self.info = info
            refresh()
        case .buffer(let buffer):
            for case .status(let value) in buffer.records { status = value }
            if let entry = buffer.doseRateEntries.last { lastDoseRateEntry = entry }
            let now = Date()
            events.insert(contentsOf: buffer.events.reversed().map { LoggedEvent(received: now, event: $0) }, at: 0)
            if events.count > Self.eventLimit { events.removeLast(events.count - Self.eventLimit) }
        case .disconnected:
            sessionID = nil
            pendingOperations = 0
            info = nil
            versions = nil
            hardwareSerial = nil
            configuration = nil
            settings = nil
            alarmLimits = nil
            diagnostics = nil
            calibration = nil
            accumulatedSpectrum = nil
            status = nil
            lastDoseRateEntry = nil
            events.removeAll()
            lastError = nil
        }
    }
}
