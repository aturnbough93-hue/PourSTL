import Foundation

/// Debug-only launch switches for the simulator QA pass.
///
/// `-demoInventory` remains the seeding path in `SeedData`. `-uiTesting` does not
/// add bottles. It skips onboarding and, when asked, feeds `BarcodeCameraPolicy`
/// a simulated authorization. `-appStoreScreenshots` is a DEBUG screenshot seam:
/// it stocks the DrinkArt classics and ranks those drinks first. None of these
/// flags change a normal launch, and a Release build ignores them.
enum LaunchConfiguration {
    static func cameraStatus(in arguments: [String]) -> CameraAuthorizationState? {
        guard let raw = arguments.first(where: { $0.hasPrefix("-cameraStatus=") }) else { return nil }
        switch String(raw.dropFirst("-cameraStatus=".count)) {
        case "denied": return .denied
        case "restricted": return .restricted
        case "authorized": return .authorized
        case "notDetermined": return .notDetermined
        default: return nil
        }
    }

    static func speechStatus(in arguments: [String]) -> VoiceSearchReadiness? {
        guard let raw = arguments.first(where: { $0.hasPrefix("-speechStatus=") }) else { return nil }
        switch String(raw.dropFirst("-speechStatus=".count)) {
        case "denied": return .denied
        case "restricted": return .restricted
        case "authorized": return .ready
        case "unavailable": return .unavailable
        case "notDetermined": return .needsPermission
        default: return nil
        }
    }

    static func voiceTranscript(in arguments: [String]) -> String? {
        guard let raw = arguments.first(where: { $0.hasPrefix("-voiceTranscript=") }) else { return nil }
        let value = String(raw.dropFirst("-voiceTranscript=".count))
        return value.isEmpty ? nil : value.replacingOccurrences(of: "_", with: " ")
    }

    /// A simulated authorization is only applied for `-uiTesting`. The policy still
    /// decides the screen, and a normal launch always gets `nil` here.
    static func simulatedReadiness(arguments: [String], uiTesting: Bool) -> BarcodeCameraReadiness? {
        guard uiTesting, let status = cameraStatus(in: arguments) else { return nil }
        return BarcodeCameraPolicy.readiness(hardwarePresent: true, authorization: status)
    }

    static var isUITesting: Bool { debugFlag("-uiTesting") }
    static var testsWithPro: Bool { isUITesting && debugFlag("-uiTestingPro") }
    /// Screenshot launches only. Release builds always return false.
    static var appStoreScreenshots: Bool { debugFlag("-appStoreScreenshots") }

    static func appStoreScreenshots(arguments: [String]) -> Bool {
        #if DEBUG
        return arguments.contains("-appStoreScreenshots")
        #else
        return false
        #endif
    }

    static var settingsDefaults: UserDefaults {
        #if DEBUG
        if testsWithPro {
            let suite = "bar.pourstl.app.pro-ui-tests"
            if let defaults = UserDefaults(suiteName: suite) {
                defaults.removePersistentDomain(forName: suite)
                return defaults
            }
            preconditionFailure("Could not initialize Pro UI test settings.")
        }
        #endif
        return .standard
    }

    /// UI tests launch clean so `-demoInventory` can seed the empty store.
    static var usesEphemeralStore: Bool { isUITesting }

    static func simulatedReadiness() -> BarcodeCameraReadiness? {
        simulatedReadiness(arguments: ProcessInfo.processInfo.arguments, uiTesting: isUITesting)
    }

    /// UI tests never open the microphone. Without `-speechStatus=`, voice search
    /// uses the typed fallback so the simulator pass stays deterministic.
    static func simulatedVoiceReadiness(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        uiTesting: Bool = isUITesting
    ) -> VoiceSearchReadiness? {
        guard uiTesting else { return nil }
        return speechStatus(in: arguments) ?? .unavailable
    }

    static func simulatedVoiceTranscript(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        uiTesting: Bool = isUITesting
    ) -> String? {
        guard uiTesting else { return nil }
        return voiceTranscript(in: arguments)
    }

    private static func debugFlag(_ name: String) -> Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains(name)
        #else
        return false
        #endif
    }
}
