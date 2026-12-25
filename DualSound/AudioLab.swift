import AVFAudio
import CallKit
import Combine
import Dispatch
import Foundation
import UIKit

@MainActor
final class AudioLab: NSObject, ObservableObject {
    @Published private(set) var experiment: Experiment?
    @Published private(set) var isStarting = false
    @Published private(set) var route: RouteSnapshot?
    @Published private(set) var status = "Ready to test"
    @Published private(set) var entries: [LogEntry] = [] {
        didSet { invalidateReports() }
    }
    @Published private(set) var droppedEntryCount = 0
    @Published var metadata = RunMetadata() {
        didSet { invalidateReports() }
    }

    private let session = AVAudioSession.sharedInstance()
    private let callObserver = CXCallObserver()
    private var ownsActiveSession = false
    private var mediaServicesUnavailable = false
    private var interruptionPending = false
    private var startAttempt: UUID?
    private var player: AVAudioPlayer?
    private var microphone: MicrophoneProbe?
    private var microphoneFramesObserved = false
    private var entryID = 0
    private var cachedJSONReport: Data?
    private var cachedMarkdownReport: String?
    private static let logLimit = 200

    override init() {
        super.init()
        callObserver.setDelegate(self, queue: .main)
    }

    func start(_ selected: Experiment) async {
        guard experiment == nil else { return }
        guard !mediaServicesUnavailable else {
            status = "Audio services are unavailable. Wait for iOS to reset them."
            return
        }

        let attempt = UUID()
        startAttempt = attempt
        experiment = selected
        isStarting = true
        status = "Starting test…"
        record(.startRequested, experiment: selected)

        do {
            switch selected {
            case .externalPlayback:
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            case .microphoneProbe:
                let permitted = await requestMicrophonePermission()
                guard startAttempt == attempt else { return }
                guard permitted else { throw TestFailure.microphonePermission }
                guard UIApplication.shared.applicationState != .background else {
                    throw TestFailure.microphoneRequiresForeground
                }
                try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothA2DP])
            }

            try session.setActive(true)
            ownsActiveSession = true
            if selected == .microphoneProbe {
                try await waitForBuiltInMicrophone(attempt: attempt)
                guard startAttempt == attempt else { return }
                microphone = try MicrophoneProbe { [weak self] in
                    self?.inputFramesArrived(attempt: attempt) ?? false
                }
            }

            let tone = try AVAudioPlayer(data: CalibrationTone.cachedWAV)
            tone.numberOfLoops = -1
            guard tone.play() else { throw TestFailure.toneCouldNotPlay }
            player = tone
            isStarting = false
            status = "Test running"
            record(.started, experiment: selected)
        } catch is CancellationError {
            guard startAttempt == attempt else { return }
            endTest(event: .stopped, detail: "Start canceled")
        } catch {
            guard startAttempt == attempt else { return }
            endTest(event: .sessionFailed, detail: Self.describe(error))
        }
    }

    func stop() {
        guard experiment != nil else { return }
        endTest(event: .stopped, detail: isStarting ? "Start canceled" : "Stopped by user")
    }

    func clearLog() {
        entries.removeAll()
        droppedEntryCount = 0
        entryID = 0
        if experiment == nil {
            status = "Log cleared. Ready to test."
        }
    }

    func enteredBackground() {
        guard experiment == .microphoneProbe else { return }
        endTest(event: .stopped, detail: "Microphone probe stopped when the app entered the background")
    }

    func returnedToForeground() {
        route = currentSnapshot()
    }

    func checkpoint(experiment selected: Experiment, phase: CallPhase, observation: ListeningObservation) {
        let activeExperiment = experiment ?? selected
        record(
            .checkpoint,
            experiment: activeExperiment,
            detail: experiment == nil ? "Saved while no test session was active" : nil,
            callPhase: activeExperiment == .externalPlayback ? phase : nil,
            observation: observation
        )
    }

    func diagnosticReport() -> Data? {
        guard !entries.isEmpty else { return nil }
        if let cachedJSONReport { return cachedJSONReport }
        let encoded = buildReport().encode()
        cachedJSONReport = encoded
        return encoded
    }

    func markdownSummary() -> String? {
        guard !entries.isEmpty else { return nil }
        if let cachedMarkdownReport { return cachedMarkdownReport }
        let summary = buildReport().markdownSummary()
        cachedMarkdownReport = summary
        return summary
    }

    func routeChanged(_ notification: Notification) {
        guard let experiment, ownsActiveSession else { return }
        if experiment == .microphoneProbe, microphone != nil, !hasBuiltInMicrophone {
            endTest(event: .stopped, detail: "The input route moved away from the iPhone mic")
            return
        }

        let reasonText: String
        if let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
           let reason = AVAudioSession.RouteChangeReason(rawValue: raw) {
            reasonText = Self.describeRouteChangeReason(reason)
        } else {
            reasonText = "unknown reason"
        }

        var parts = ["Reason: \(reasonText)"]
        if let previous = notification.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription {
            let prevInputs = previous.inputs.map { Self.portName($0.portType) }
            let prevOutputs = previous.outputs.map { Self.portName($0.portType) }
            let inText = prevInputs.isEmpty ? "none" : prevInputs.joined(separator: ", ")
            let outText = prevOutputs.isEmpty ? "none" : prevOutputs.joined(separator: ", ")
            parts.append("previous: \(inText) -> \(outText)")
        }
        record(.routeChanged, experiment: experiment, detail: parts.joined(separator: "; "))
    }

    func interruptionChanged(_ notification: Notification) {
        guard let number = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: number) else { return }

        switch type {
        case .began:
            guard experiment != nil else { return }
            interruptionPending = true
            let reasonDetail: String
            if let rawReason = notification.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt,
               let reason = AVAudioSession.InterruptionReason(rawValue: rawReason) {
                reasonDetail = " (reason: \(Self.describeInterruptionReason(reason)))"
            } else {
                reasonDetail = ""
            }
            // iOS deactivates the interrupted session. Leave reactivation to an explicit Start.
            endTest(
                event: .interruptionBegan,
                detail: "iOS interrupted the test\(reasonDetail). Start it again when ready.",
                deactivate: false
            )
        case .ended:
            guard interruptionPending else { return }
            interruptionPending = false
            var detail = "iOS reported the end of an interruption"
            if let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt {
                let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
                detail += options.contains(.shouldResume) ? " (shouldResume: true)" : " (shouldResume: false)"
            }
            record(.interruptionEnded, experiment: experiment, detail: detail)
        @unknown default:
            break
        }
    }

    func silenceSecondaryAudioHintChanged(_ notification: Notification) {
        guard experiment != nil, ownsActiveSession else { return }
        guard let rawType = notification.userInfo?[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt,
              let hintType = AVAudioSession.SilenceSecondaryAudioHintType(rawValue: rawType) else { return }
        let label = hintType == .begin ? "begin (another app started primary audio)" : "end (primary audio stopped)"
        record(.silenceSecondaryAudioHint, experiment: experiment, detail: "Hint: \(label)")
    }

    func microphoneConfigurationChanged(_ notification: Notification) {
        guard let microphone,
              let engine = notification.object as? AVAudioEngine,
              engine === microphone.engine,
              !engine.isRunning else { return }
        endTest(event: .stopped, detail: "iOS changed the microphone format. Start the probe again when ready.")
    }

    func mediaServicesLost() {
        if experiment != nil {
            endTest(event: .mediaServicesLost, detail: "iOS audio services became unavailable", deactivate: false)
        }
        mediaServicesUnavailable = true
        status = "iOS audio services became unavailable"
    }

    func mediaServicesReset() {
        mediaServicesUnavailable = false
        interruptionPending = false
        if experiment != nil {
            endTest(event: .mediaServicesReset, detail: "iOS reset audio services. Start the test again when ready.", deactivate: false)
        } else {
            status = "iOS reset audio services. Ready to test."
            if !entries.isEmpty { record(.mediaServicesReset, experiment: nil) }
        }
    }

    private func buildReport() -> DiagnosticReport {
        DiagnosticReport(
            iOSVersion: UIDevice.current.systemVersion,
            metadata: metadata,
            droppedEntryCount: droppedEntryCount,
            entries: entries
        )
    }

    private func invalidateReports() {
        cachedJSONReport = nil
        cachedMarkdownReport = nil
    }

    private func waitForBuiltInMicrophone(attempt: UUID) async throws {
        let available = session.availableInputs?.map { Self.portName($0.portType) } ?? []
        let availableList = available.isEmpty ? "none" : available.joined(separator: ", ")

        guard let input = session.availableInputs?.first(where: { $0.portType == .builtInMic }) else {
            throw TestFailure.builtInMicUnavailable(availableList)
        }
        try session.setPreferredInput(input)

        for _ in 0..<10 {
            guard startAttempt == attempt else { throw CancellationError() }
            if hasBuiltInMicrophone { return }
            try await Task.sleep(nanoseconds: 150_000_000)
        }
        guard startAttempt == attempt else { throw CancellationError() }
        guard hasBuiltInMicrophone else {
            let currentInputs = session.currentRoute.inputs.map { Self.portName($0.portType) }
            let currentList = currentInputs.isEmpty ? "none" : currentInputs.joined(separator: ", ")
            throw TestFailure.builtInMicNotSelected(currentList)
        }
    }

    private var hasBuiltInMicrophone: Bool {
        let inputs = session.currentRoute.inputs
        return !inputs.isEmpty && inputs.allSatisfy { $0.portType == .builtInMic }
    }

    private func requestMicrophonePermission() async -> Bool {
        if #available(iOS 17, *) {
            return await AVAudioApplication.requestRecordPermission()
        }
        return await withCheckedContinuation { continuation in
            session.requestRecordPermission { continuation.resume(returning: $0) }
        }
    }

    @discardableResult
    private func inputFramesArrived(attempt: UUID) -> Bool {
        guard startAttempt == attempt, microphone != nil, hasBuiltInMicrophone else { return false }
        guard !microphoneFramesObserved else { return true }
        microphoneFramesObserved = true
        record(.microphoneFramesReceived, experiment: .microphoneProbe)
        return true
    }

    private func endTest(event: Event, detail: String, deactivate: Bool = true) {
        record(event, experiment: experiment, detail: detail)
        player?.stop()
        player = nil
        microphone?.stop()
        microphone = nil
        microphoneFramesObserved = false

        if deactivate, ownsActiveSession {
            do {
                try session.setActive(false, options: [.notifyOthersOnDeactivation])
            } catch {
                record(.deactivationFailed, experiment: experiment, detail: Self.describe(error))
            }
        }

        ownsActiveSession = false
        isStarting = false
        startAttempt = nil
        experiment = nil
        route = nil
        status = detail
    }

    private func record(
        _ event: Event,
        experiment: Experiment?,
        detail: String? = nil,
        callPhase: CallPhase? = nil,
        observation: ListeningObservation? = nil
    ) {
        route = currentSnapshot()
        entryID += 1
        if entries.count == Self.logLimit {
            entries.removeFirst()
            droppedEntryCount += 1
        }
        entries.append(LogEntry(
            id: entryID,
            timestamp: Date(),
            event: event,
            experiment: experiment,
            detail: detail,
            callPhase: callPhase,
            listeningObservation: observation,
            route: route
        ))
    }

    private func currentSnapshot() -> RouteSnapshot? {
        guard ownsActiveSession else { return nil }
        let current = session.currentRoute
        let isProbing = experiment == .microphoneProbe
        let sampleRate = session.sampleRate
        return RouteSnapshot(
            category: session.category.rawValue,
            mode: session.mode.rawValue,
            inputs: isProbing ? current.inputs.map { Self.portName($0.portType) } : [],
            outputs: current.outputs.map { Self.portName($0.portType) },
            sampleRateHz: sampleRate.isFinite && sampleRate > 0 ? sampleRate : nil,
            inputChannels: isProbing ? session.inputNumberOfChannels : nil,
            outputChannels: session.outputNumberOfChannels,
            outputVolume: session.outputVolume,
            secondaryAudioShouldBeSilencedHint: session.secondaryAudioShouldBeSilencedHint,
            isOtherAudioPlaying: session.isOtherAudioPlaying,
            tonePlaying: player?.isPlaying == true,
            microphoneFramesObserved: isProbing ? microphoneFramesObserved : nil
        )
    }

    private static func portName(_ type: AVAudioSession.Port) -> String {
        switch type {
        case .bluetoothA2DP: "Bluetooth A2DP"
        case .bluetoothHFP: "Bluetooth HFP"
        case .bluetoothLE: "Bluetooth LE"
        case .builtInMic: "iPhone mic"
        case .builtInReceiver: "iPhone receiver"
        case .builtInSpeaker: "iPhone speaker"
        case .headphones: "Wired headphones"
        case .headsetMic: "Headset mic"
        case .carAudio: "CarPlay / car audio"
        case .usbAudio: "USB audio"
        case .airPlay: "AirPlay"
        default: type.rawValue
        }
    }

    private static func describeRouteChangeReason(_ reason: AVAudioSession.RouteChangeReason) -> String {
        switch reason {
        case .unknown: "unknown"
        case .newDeviceAvailable: "newDeviceAvailable"
        case .oldDeviceUnavailable: "oldDeviceUnavailable"
        case .categoryChange: "categoryChange"
        case .override: "override"
        case .wakeFromSleep: "wakeFromSleep"
        case .noSuitableRouteForCategory: "noSuitableRouteForCategory"
        case .routeConfigurationChange: "routeConfigurationChange"
        @unknown default: "reason(\(reason.rawValue))"
        }
    }

    private static func describeInterruptionReason(_ reason: AVAudioSession.InterruptionReason) -> String {
        switch reason {
        case .default: "default"
        case .appWasSuspended: "appWasSuspended"
        case .builtInMicMuted: "builtInMicMuted"
        case .routeDisconnected: "routeDisconnected"
        @unknown default: "reason(\(reason.rawValue))"
        }
    }

    private static func describe(_ error: Error) -> String {
        if let failure = error as? TestFailure {
            return failure.message
        }
        let failure = error as NSError
        if failure.domain == NSOSStatusErrorDomain,
           failure.code == AVAudioSession.ErrorCode.insufficientPriority.rawValue {
            return "iOS denied this audio session because another session has priority."
        }
        return "Audio operation failed (\(failure.domain), \(failure.code))."
    }
}

extension AudioLab: CXCallObserverDelegate {
    nonisolated func callObserver(_ callObserver: CXCallObserver, callChanged call: CXCall) {
        let state: String
        if call.hasEnded {
            state = "ended"
        } else if call.isOnHold {
            state = "onHold"
        } else if call.hasConnected {
            state = "connected"
        } else if call.isOutgoing {
            state = "dialing"
        } else {
            state = "incoming"
        }
        let direction = call.isOutgoing ? "outgoing" : "incoming"
        Task { @MainActor [weak self] in
            guard let self, self.experiment != nil || !self.entries.isEmpty else { return }
            self.record(.callStateChanged, experiment: self.experiment, detail: "Call \(state) (\(direction))")
        }
    }
}

@MainActor
private final class MicrophoneProbe {
    let engine: AVAudioEngine
    private let input: AVAudioInputNode
    private let signal: any DispatchSourceUserDataOr
    private var canceled = false

    init(onFrames: @escaping @MainActor () -> Bool) throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw TestFailure.microphoneFormatUnavailable
        }

        let signal = DispatchSource.makeUserDataOrSource(queue: .main)
        self.engine = engine
        self.input = input
        self.signal = signal

        signal.setEventHandler { [weak self] in
            Task { @MainActor in
                guard let self, !self.canceled else { return }
                if onFrames() {
                    self.canceled = true
                    self.signal.cancel()
                }
            }
        }
        signal.activate()

        // The tap discards samples. The only signal it sends is whether a buffer held frames.
        let tap: @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void = { buffer, _ in
            if buffer.frameLength > 0 { signal.or(data: 1) }
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: tap)
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            canceled = true
            signal.cancel()
            throw error
        }
    }

    func stop() {
        engine.stop()
        input.removeTap(onBus: 0)
        if !canceled {
            canceled = true
            signal.cancel()
        }
    }
}

private enum TestFailure: Error {
    case microphonePermission
    case microphoneRequiresForeground
    case builtInMicUnavailable(String)
    case builtInMicNotSelected(String)
    case microphoneFormatUnavailable
    case toneCouldNotPlay

    var message: String {
        switch self {
        case .microphonePermission:
            "Microphone access is required for this probe. You can change it in Settings."
        case .microphoneRequiresForeground:
            "Open this app to run the microphone probe."
        case .builtInMicUnavailable(let available):
            "iOS did not offer the iPhone mic for this session (available: \(available))."
        case .builtInMicNotSelected(let current):
            "iOS did not select the iPhone mic after the app requested it (current: \(current))."
        case .microphoneFormatUnavailable:
            "iOS did not provide a usable microphone format."
        case .toneCouldNotPlay:
            "The test tone could not start."
        }
    }
}
