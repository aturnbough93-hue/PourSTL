import AVFoundation
import Combine
import Foundation
import Speech

enum SpeechAuthorizationState: Equatable {
    case notDetermined
    case restricted
    case denied
    case authorized
}

enum MicrophoneAuthorizationState: Equatable {
    case notDetermined
    case denied
    case authorized
}

enum VoiceSearchReadiness: Equatable {
    case ready
    case needsPermission
    case denied
    case restricted
    case unavailable

    var fallbackTitle: String? {
        switch self {
        case .ready, .needsPermission: return nil
        case .denied: return "Microphone or speech access is off"
        case .restricted: return "Speech recognition is restricted"
        case .unavailable: return "Voice search isn’t available"
        }
    }

    var fallbackMessage: String? {
        switch self {
        case .ready, .needsPermission:
            return nil
        case .denied:
            return "PourSTL needs the microphone and speech recognition to hear a drink or ingredient. You can allow access in Settings, or type the search instead."
        case .restricted:
            return "This device doesn’t allow PourSTL to use speech recognition. Type a drink, ingredient, or brand instead."
        case .unavailable:
            return "On-device voice search isn’t available on this device. Type a drink, ingredient, or brand instead."
        }
    }

    var offersSettings: Bool { self == .denied }
}

enum VoiceSearchPolicy {
    /// Apple asks apps to request access before any other speech work, so the
    /// recognizer is only checked once speech and microphone access are granted.
    static func readiness(
        recognizerAvailable: @autoclosure () -> Bool,
        supportsOnDeviceRecognition: @autoclosure () -> Bool,
        speech: SpeechAuthorizationState,
        microphone: MicrophoneAuthorizationState
    ) -> VoiceSearchReadiness {
        if speech == .restricted { return .restricted }
        if speech == .denied || microphone == .denied { return .denied }
        if speech == .notDetermined || microphone == .notDetermined { return .needsPermission }
        guard recognizerAvailable(), supportsOnDeviceRecognition() else { return .unavailable }
        return .ready
    }
}

enum VoiceSearchQuery {
    static func cleaned(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }
}

enum VoiceSearchPhase: Equatable {
    case idle
    case requestingPermission
    case listening
    case stopped
    case failed(String)
}

/// Testable voice-search state. The live controller feeds transcripts from
/// `SFSpeechRecognizer`; unit tests drive the same transitions directly.
@MainActor
final class VoiceSearchController: ObservableObject {
    @Published private(set) var readiness: VoiceSearchReadiness?
    @Published private(set) var phase: VoiceSearchPhase = .idle
    @Published var transcript = ""
    @Published var typedFallback = ""

    private let recognizer: VoiceRecognizing
    private var appliedQuery: String?
    private var listenGeneration = 0
    private var isPreparing = false
    private var userEditedQuery = false

    init(recognizer: VoiceRecognizing = LiveVoiceRecognizer()) {
        self.recognizer = recognizer
    }

    var canApply: Bool {
        !VoiceSearchQuery.cleaned(activeQuery).isEmpty
    }

    var activeQuery: String {
        if userEditedQuery {
            return VoiceSearchQuery.cleaned(typedFallback)
        }
        let typed = VoiceSearchQuery.cleaned(typedFallback)
        if !typed.isEmpty { return typed }
        return VoiceSearchQuery.cleaned(transcript)
    }

    func prepare(
        simulated: VoiceSearchReadiness? = nil,
        requestPermissions: Bool = true
    ) async {
        if let simulated {
            readiness = simulated
            if phase != .listening {
                phase = simulated == .needsPermission ? .requestingPermission : .idle
            }
            return
        }

        guard !isPreparing else { return }
        isPreparing = true
        defer { isPreparing = false }

        var speech = recognizer.speechAuthorization()
        var microphone = recognizer.microphoneAuthorization()
        var decision = VoiceSearchPolicy.readiness(
            recognizerAvailable: recognizer.isAvailable,
            supportsOnDeviceRecognition: recognizer.supportsOnDeviceRecognition,
            speech: speech,
            microphone: microphone
        )
        readiness = decision
        guard decision == .needsPermission, requestPermissions else { return }

        if phase != .listening {
            phase = .requestingPermission
        }
        if speech == .notDetermined {
            speech = await recognizer.requestSpeechAuthorization()
        }
        if microphone == .notDetermined {
            microphone = await recognizer.requestMicrophoneAuthorization()
        }
        decision = VoiceSearchPolicy.readiness(
            recognizerAvailable: recognizer.isAvailable,
            supportsOnDeviceRecognition: recognizer.supportsOnDeviceRecognition,
            speech: speech,
            microphone: microphone
        )
        readiness = decision
        if phase != .listening {
            phase = .idle
        }
    }

    func startListening() {
        guard readiness == .ready else { return }
        listenGeneration += 1
        let generation = listenGeneration
        transcript = ""
        typedFallback = ""
        userEditedQuery = false
        phase = .listening
        recognizer.start(
            onPartial: { [weak self] text in
                Task { @MainActor in
                    guard let self, self.listenGeneration == generation else { return }
                    self.applySpokenText(text)
                }
            },
            onFinal: { [weak self] text in
                Task { @MainActor in
                    guard let self, self.listenGeneration == generation else { return }
                    self.applySpokenText(text)
                    self.finishListening()
                }
            },
            onError: { [weak self] message in
                Task { @MainActor in
                    guard let self, self.listenGeneration == generation else { return }
                    guard self.phase == .listening else { return }
                    self.recognizer.stop()
                    self.phase = .failed(message)
                }
            }
        )
    }

    func stopListening() {
        listenGeneration += 1
        recognizer.stop()
        if phase == .listening { phase = .stopped }
    }

    func cancel() {
        listenGeneration += 1
        recognizer.stop()
        transcript = ""
        typedFallback = ""
        userEditedQuery = false
        appliedQuery = nil
        phase = .idle
    }

    func updateTypedQuery(_ text: String) {
        typedFallback = text
        userEditedQuery = true
    }

    func applyTranscript(_ text: String) {
        applySpokenText(text)
        phase = .stopped
    }

    private func applySpokenText(_ text: String) {
        transcript = text
        if !userEditedQuery {
            typedFallback = text
        }
    }

    private func finishListening() {
        recognizer.stop()
        if phase == .listening { phase = .stopped }
    }

    @discardableResult
    func commitQuery() -> String? {
        let query = activeQuery
        guard !query.isEmpty else { return nil }
        stopListening()
        appliedQuery = query
        return query
    }
}

protocol VoiceRecognizing: AnyObject {
    var isAvailable: Bool { get }
    var supportsOnDeviceRecognition: Bool { get }
    func speechAuthorization() -> SpeechAuthorizationState
    func microphoneAuthorization() -> MicrophoneAuthorizationState
    func requestSpeechAuthorization() async -> SpeechAuthorizationState
    func requestMicrophoneAuthorization() async -> MicrophoneAuthorizationState
    func start(
        onPartial: @escaping (String) -> Void,
        onFinal: @escaping (String) -> Void,
        onError: @escaping (String) -> Void
    )
    func stop()
}

final class LiveVoiceRecognizer: NSObject, VoiceRecognizing, SFSpeechRecognizerDelegate {
    /// Created on first use, which is after access is granted.
    private lazy var recognizer: SFSpeechRecognizer? = {
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        recognizer?.delegate = self
        return recognizer
    }()
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var tapInstalled = false
    private var sessionID = 0
    private let audioQueue = DispatchQueue(label: "bar.pourstl.app.voice-search")

    override init() {
        super.init()
        installAudioQueueSpecific()
    }

    var isAvailable: Bool { recognizer?.isAvailable == true }
    var supportsOnDeviceRecognition: Bool { recognizer?.supportsOnDeviceRecognition == true }

    func speechAuthorization() -> SpeechAuthorizationState {
        SpeechAuthorizationState(SFSpeechRecognizer.authorizationStatus())
    }

    func microphoneAuthorization() -> MicrophoneAuthorizationState {
        MicrophoneAuthorizationState(AVAudioApplication.shared.recordPermission)
    }

    func requestSpeechAuthorization() async -> SpeechAuthorizationState {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: SpeechAuthorizationState(status))
            }
        }
    }

    func requestMicrophoneAuthorization() async -> MicrophoneAuthorizationState {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted ? .authorized : .denied)
            }
        }
    }

    func start(
        onPartial: @escaping (String) -> Void,
        onFinal: @escaping (String) -> Void,
        onError: @escaping (String) -> Void
    ) {
        onAudioQueue {
            self.stopOnAudioQueue()
            self.sessionID += 1
            let session = self.sessionID
            guard let recognizer = self.recognizer, recognizer.isAvailable else {
                onError("Speech recognition isn’t available right now.")
                return
            }
            guard recognizer.supportsOnDeviceRecognition else {
                onError("On-device speech recognition isn’t available on this device.")
                return
            }

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = true
            self.request = request

            let audioSession = AVAudioSession.sharedInstance()
            do {
                try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
                try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                self.stopOnAudioQueue()
                onError("PourSTL couldn’t start the microphone.")
                return
            }

            let input = self.audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                self.stopOnAudioQueue()
                onError("This device has no usable microphone input.")
                return
            }
            if self.tapInstalled {
                input.removeTap(onBus: 0)
                self.tapInstalled = false
            }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            self.tapInstalled = true

            self.audioEngine.prepare()
            do {
                try self.audioEngine.start()
            } catch {
                self.stopOnAudioQueue()
                onError("PourSTL couldn’t start listening.")
                return
            }

            self.task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                self.audioQueue.async {
                    guard self.sessionID == session else { return }
                    if let result {
                        let text = result.bestTranscription.formattedString
                        if result.isFinal {
                            onFinal(text)
                            self.stopOnAudioQueue()
                        } else {
                            onPartial(text)
                        }
                    }
                    if error != nil {
                        onError(error?.localizedDescription ?? "Speech recognition failed.")
                        self.stopOnAudioQueue()
                    }
                }
            }
        }
    }

    func stop() {
        onAudioQueue {
            self.sessionID += 1
            self.stopOnAudioQueue()
        }
    }

    private func onAudioQueue(_ work: @escaping () -> Void) {
        if DispatchQueue.getSpecific(key: Self.audioQueueKey) != nil {
            work()
        } else {
            audioQueue.sync(execute: work)
        }
    }

    private func stopOnAudioQueue() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request?.endAudio()
        let currentTask = task
        task = nil
        request = nil
        currentTask?.cancel()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static let audioQueueKey = DispatchSpecificKey<UInt8>()

    private func installAudioQueueSpecific() {
        audioQueue.setSpecific(key: Self.audioQueueKey, value: 1)
    }
}

private extension SpeechAuthorizationState {
    init(_ status: SFSpeechRecognizerAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .denied: self = .denied
        case .restricted: self = .restricted
        case .authorized: self = .authorized
        @unknown default: self = .denied
        }
    }
}

private extension MicrophoneAuthorizationState {
    init(_ permission: AVAudioApplication.recordPermission) {
        switch permission {
        case .undetermined: self = .notDetermined
        case .denied: self = .denied
        case .granted: self = .authorized
        @unknown default: self = .denied
        }
    }
}
