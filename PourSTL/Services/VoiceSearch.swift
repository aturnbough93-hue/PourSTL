import AVFoundation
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
    static func readiness(
        recognizerAvailable: Bool,
        supportsOnDeviceRecognition: Bool,
        speech: SpeechAuthorizationState,
        microphone: MicrophoneAuthorizationState
    ) -> VoiceSearchReadiness {
        guard recognizerAvailable, supportsOnDeviceRecognition else { return .unavailable }
        if speech == .restricted { return .restricted }
        if speech == .denied || microphone == .denied { return .denied }
        if speech == .notDetermined || microphone == .notDetermined { return .needsPermission }
        if speech == .authorized && microphone == .authorized { return .ready }
        return .unavailable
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

    init(recognizer: VoiceRecognizing = LiveVoiceRecognizer()) {
        self.recognizer = recognizer
    }

    var canApply: Bool {
        !VoiceSearchQuery.cleaned(activeQuery).isEmpty
    }

    var activeQuery: String {
        let spoken = VoiceSearchQuery.cleaned(transcript)
        if !spoken.isEmpty { return spoken }
        return VoiceSearchQuery.cleaned(typedFallback)
    }

    func prepare(
        simulated: VoiceSearchReadiness? = nil,
        requestPermissions: Bool = true
    ) async {
        if let simulated {
            readiness = simulated
            phase = simulated == .needsPermission ? .requestingPermission : .idle
            return
        }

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

        phase = .requestingPermission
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
        phase = .idle
    }

    func startListening() {
        guard readiness == .ready else { return }
        transcript = ""
        phase = .listening
        recognizer.start(
            onPartial: { [weak self] text in
                Task { @MainActor in
                    self?.transcript = text
                }
            },
            onFinal: { [weak self] text in
                Task { @MainActor in
                    guard let self else { return }
                    if !text.isEmpty { self.transcript = text }
                    if self.phase == .listening { self.phase = .stopped }
                }
            },
            onError: { [weak self] message in
                Task { @MainActor in
                    self?.phase = .failed(message)
                }
            }
        )
    }

    func stopListening() {
        recognizer.stop()
        if phase == .listening { phase = .stopped }
    }

    func cancel() {
        recognizer.stop()
        transcript = ""
        typedFallback = ""
        appliedQuery = nil
        phase = .idle
    }

    func applyTranscript(_ text: String) {
        transcript = text
        phase = .stopped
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
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    override init() {
        super.init()
        recognizer?.delegate = self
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
        stop()
        guard let recognizer, recognizer.isAvailable else {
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

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            onError("PourSTL couldn’t start the microphone.")
            return
        }

        let input = audioEngine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            onError("This device has no usable microphone input.")
            return
        }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            input.removeTap(onBus: 0)
            onError("PourSTL couldn’t start listening.")
            return
        }

        task = recognizer.recognitionTask(with: request) { result, error in
            if let result {
                let text = result.bestTranscription.formattedString
                if result.isFinal {
                    onFinal(text)
                } else {
                    onPartial(text)
                }
            }
            if let error {
                onError(error.localizedDescription)
            }
        }
    }

    func stop() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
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
