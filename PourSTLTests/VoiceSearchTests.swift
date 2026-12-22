import XCTest
@testable import PourSTL

final class VoiceSearchTests: XCTestCase {
    func testPolicyRequiresRecognizerSpeechAndMicrophone() {
        XCTAssertEqual(
            VoiceSearchPolicy.readiness(
                recognizerAvailable: false,
                supportsOnDeviceRecognition: true,
                speech: .authorized,
                microphone: .authorized
            ),
            .unavailable
        )
        XCTAssertEqual(
            VoiceSearchPolicy.readiness(
                recognizerAvailable: true,
                supportsOnDeviceRecognition: true,
                speech: .restricted,
                microphone: .authorized
            ),
            .restricted
        )
        XCTAssertEqual(
            VoiceSearchPolicy.readiness(
                recognizerAvailable: true,
                supportsOnDeviceRecognition: true,
                speech: .denied,
                microphone: .authorized
            ),
            .denied
        )
        XCTAssertEqual(
            VoiceSearchPolicy.readiness(
                recognizerAvailable: true,
                supportsOnDeviceRecognition: true,
                speech: .authorized,
                microphone: .denied
            ),
            .denied
        )
        XCTAssertEqual(
            VoiceSearchPolicy.readiness(
                recognizerAvailable: true,
                supportsOnDeviceRecognition: true,
                speech: .notDetermined,
                microphone: .authorized
            ),
            .needsPermission
        )
        XCTAssertEqual(
            VoiceSearchPolicy.readiness(
                recognizerAvailable: true,
                supportsOnDeviceRecognition: true,
                speech: .authorized,
                microphone: .notDetermined
            ),
            .needsPermission
        )
        XCTAssertEqual(
            VoiceSearchPolicy.readiness(
                recognizerAvailable: true,
                supportsOnDeviceRecognition: true,
                speech: .authorized,
                microphone: .authorized
            ),
            .ready
        )
    }

    func testPolicyTreatsMissingOnDeviceRecognitionAsUnavailable() {
        XCTAssertEqual(
            VoiceSearchPolicy.readiness(
                recognizerAvailable: true,
                supportsOnDeviceRecognition: false,
                speech: .authorized,
                microphone: .authorized
            ),
            .unavailable
        )
        XCTAssertEqual(
            VoiceSearchReadiness.unavailable.fallbackMessage,
            "On-device voice search isn’t available on this device. Type a drink, ingredient, or brand instead."
        )
    }

    func testQueryCleaningCollapsesWhitespace() {
        XCTAssertEqual(VoiceSearchQuery.cleaned("  Negroni   gin "), "Negroni gin")
        XCTAssertEqual(VoiceSearchQuery.cleaned("\n"), "")
    }

    @MainActor
    func testControllerAppliesSpokenSearchAndClearsOnCancel() async {
        let fake = FakeVoiceRecognizer()
        fake.available = true
        fake.speech = .authorized
        fake.microphone = .authorized
        let controller = VoiceSearchController(recognizer: fake)

        await controller.prepare()
        XCTAssertEqual(controller.readiness, .ready)

        controller.startListening()
        XCTAssertEqual(controller.phase, .listening)
        fake.emitPartial("  Paper   Plane ")
        await waitUntil { controller.transcript == "  Paper   Plane " }
        XCTAssertTrue(controller.canApply)
        XCTAssertEqual(controller.commitQuery(), "Paper Plane")
        XCTAssertEqual(controller.phase, .stopped)
        XCTAssertTrue(fake.didStop)

        controller.cancel()
        XCTAssertEqual(controller.transcript, "")
        XCTAssertEqual(controller.typedFallback, "")
        XCTAssertFalse(controller.canApply)
        XCTAssertEqual(controller.phase, .idle)
        XCTAssertTrue(fake.didStop)
    }

    @MainActor
    func testDeniedPermissionsStayOnFallbackWithoutListening() async {
        let fake = FakeVoiceRecognizer()
        fake.available = true
        fake.speech = .denied
        fake.microphone = .authorized
        let controller = VoiceSearchController(recognizer: fake)

        await controller.prepare()
        XCTAssertEqual(controller.readiness, .denied)
        controller.startListening()
        XCTAssertEqual(controller.phase, .idle)
        XCTAssertFalse(fake.didStart)

        controller.typedFallback = "gin"
        XCTAssertEqual(controller.commitQuery(), "gin")
    }

    @MainActor
    func testUnavailableRecognizerDoesNotRequestPermission() async {
        let fake = FakeVoiceRecognizer()
        fake.available = false
        fake.speech = .notDetermined
        fake.microphone = .notDetermined
        let controller = VoiceSearchController(recognizer: fake)

        await controller.prepare()
        XCTAssertEqual(controller.readiness, .unavailable)
        XCTAssertFalse(fake.didRequestSpeech)
        XCTAssertFalse(fake.didRequestMicrophone)
    }

    @MainActor
    func testUnsupportedOnDeviceRecognitionStaysUnavailableWithoutListening() async {
        let fake = FakeVoiceRecognizer()
        fake.available = true
        fake.onDevice = false
        fake.speech = .authorized
        fake.microphone = .authorized
        let controller = VoiceSearchController(recognizer: fake)

        await controller.prepare()
        XCTAssertEqual(controller.readiness, .unavailable)
        controller.startListening()
        XCTAssertEqual(controller.phase, .idle)
        XCTAssertFalse(fake.didStart)
        XCTAssertFalse(fake.didRequestSpeech)
        XCTAssertFalse(fake.didRequestMicrophone)

        controller.typedFallback = "Negroni"
        XCTAssertEqual(controller.commitQuery(), "Negroni")
    }

    @MainActor
    func testTypedCorrectionOverridesSpokenTranscript() async {
        let fake = FakeVoiceRecognizer()
        let controller = VoiceSearchController(recognizer: fake)
        await controller.prepare()
        controller.startListening()
        fake.emitPartial("Paper Plane")
        await waitUntil { controller.transcript == "Paper Plane" }
        XCTAssertEqual(controller.activeQuery, "Paper Plane")

        controller.updateTypedQuery("Negroni")
        XCTAssertEqual(controller.activeQuery, "Negroni")
        XCTAssertEqual(controller.commitQuery(), "Negroni")
    }

    @MainActor
    func testLaterSpeechResultsUpdateTheQueryUntilTheUserEdits() async {
        let fake = FakeVoiceRecognizer()
        let controller = VoiceSearchController(recognizer: fake)
        await controller.prepare()
        controller.startListening()

        fake.emitPartial("Paper")
        await waitUntil { controller.activeQuery == "Paper" }
        fake.emitPartial("Paper Plane")
        await waitUntil { controller.activeQuery == "Paper Plane" }
        fake.emitFinal("Paper Plane please")
        await waitUntil { controller.phase == .stopped }
        XCTAssertEqual(controller.activeQuery, "Paper Plane please")
        XCTAssertEqual(controller.typedFallback, "Paper Plane please")

        controller.startListening()
        fake.emitPartial("Gimlet")
        await waitUntil { controller.activeQuery == "Gimlet" }
        controller.updateTypedQuery("Negroni")
        fake.emitFinal("Gimlet sour")
        await waitUntil { controller.phase == .stopped }
        XCTAssertEqual(controller.transcript, "Gimlet sour")
        XCTAssertEqual(controller.activeQuery, "Negroni")
    }

    @MainActor
    func testClearedCorrectionDoesNotSearchTheSpokenTranscript() async {
        let fake = FakeVoiceRecognizer()
        let controller = VoiceSearchController(recognizer: fake)
        await controller.prepare()
        controller.startListening()
        fake.emitFinal("Paper Plane")
        await waitUntil { controller.phase == .stopped }
        XCTAssertEqual(controller.activeQuery, "Paper Plane")

        controller.updateTypedQuery("")
        XCTAssertEqual(controller.typedFallback, "")
        XCTAssertEqual(controller.activeQuery, "")
        XCTAssertFalse(controller.canApply)
        XCTAssertNil(controller.commitQuery())
    }

    @MainActor
    func testFinalResultStopsTheRecognizer() async {
        let fake = FakeVoiceRecognizer()
        let controller = VoiceSearchController(recognizer: fake)
        await controller.prepare()
        controller.startListening()
        fake.emitFinal("Gimlet")
        await waitUntil { controller.phase == .stopped }
        XCTAssertEqual(controller.transcript, "Gimlet")
        XCTAssertTrue(fake.didStop)
        XCTAssertFalse(fake.isCapturing)
    }

    @MainActor
    func testRecognitionErrorStopsTheRecognizer() async {
        let fake = FakeVoiceRecognizer()
        let controller = VoiceSearchController(recognizer: fake)
        await controller.prepare()
        controller.startListening()
        fake.emitError("No speech detected")
        await waitUntil { controller.phase == .failed("No speech detected") }
        XCTAssertTrue(fake.didStop)
        XCTAssertFalse(fake.isCapturing)
    }

    @MainActor
    func testIntentionalStopIgnoresCancellationError() async {
        let fake = FakeVoiceRecognizer()
        let controller = VoiceSearchController(recognizer: fake)
        await controller.prepare()
        controller.startListening()
        controller.stopListening()
        XCTAssertEqual(controller.phase, .stopped)
        fake.emitError("Recognition request was canceled")
        await waitUntil { fake.didStop }
        XCTAssertEqual(controller.phase, .stopped)
    }

    @MainActor
    func testPrepareDoesNotResetAnActiveListeningSession() async {
        let fake = FakeVoiceRecognizer()
        let controller = VoiceSearchController(recognizer: fake)
        await controller.prepare()
        controller.startListening()
        XCTAssertEqual(controller.phase, .listening)

        await controller.prepare(requestPermissions: false)
        XCTAssertEqual(controller.phase, .listening)
        XCTAssertEqual(controller.readiness, .ready)
    }

    @MainActor
    func testSimulatedReadinessSkipsTheLiveRecognizer() async {
        let fake = FakeVoiceRecognizer()
        let controller = VoiceSearchController(recognizer: fake)
        await controller.prepare(simulated: .denied, requestPermissions: false)
        XCTAssertEqual(controller.readiness, .denied)
        XCTAssertFalse(fake.didRequestSpeech)
        controller.applyTranscript("Negroni")
        XCTAssertEqual(controller.commitQuery(), "Negroni")
    }

    func testSpeechUsageDescriptionsMatchThePromptCopy() {
        XCTAssertEqual(
            Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") as? String,
            "PourSTL uses speech recognition to search recipes from what you say. Audio is processed on this device and is not stored."
        )
        XCTAssertEqual(
            Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") as? String,
            "PourSTL uses the microphone for voice search of recipes. Audio stays on this device and is not stored."
        )
    }

    @MainActor
    private func waitUntil(_ condition: @escaping () -> Bool) async {
        for _ in 0..<20 {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}

private final class FakeVoiceRecognizer: VoiceRecognizing {
    var available = true
    var onDevice = true
    var speech: SpeechAuthorizationState = .authorized
    var microphone: MicrophoneAuthorizationState = .authorized
    var didStart = false
    var didStop = false
    var didRequestSpeech = false
    var didRequestMicrophone = false
    var isCapturing = false
    private var onPartial: ((String) -> Void)?
    private var onFinal: ((String) -> Void)?
    private var onError: ((String) -> Void)?

    var isAvailable: Bool { available }
    var supportsOnDeviceRecognition: Bool { onDevice }

    func speechAuthorization() -> SpeechAuthorizationState { speech }
    func microphoneAuthorization() -> MicrophoneAuthorizationState { microphone }

    func requestSpeechAuthorization() async -> SpeechAuthorizationState {
        didRequestSpeech = true
        return speech
    }

    func requestMicrophoneAuthorization() async -> MicrophoneAuthorizationState {
        didRequestMicrophone = true
        return microphone
    }

    func start(
        onPartial: @escaping (String) -> Void,
        onFinal: @escaping (String) -> Void,
        onError: @escaping (String) -> Void
    ) {
        didStart = true
        isCapturing = true
        self.onPartial = onPartial
        self.onFinal = onFinal
        self.onError = onError
    }

    func stop() {
        didStop = true
        isCapturing = false
    }

    func emitPartial(_ text: String) {
        onPartial?(text)
    }

    func emitFinal(_ text: String) {
        onFinal?(text)
    }

    func emitError(_ message: String) {
        onError?(message)
    }
}
