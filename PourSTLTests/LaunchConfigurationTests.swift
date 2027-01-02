import XCTest
@testable import PourSTL

final class LaunchConfigurationTests: XCTestCase {
    func testCameraUsageDescriptionMatchesThePromptCopy() {
        let expected = "PourSTL uses the camera to scan bottle barcodes into My Bar. Camera images stay on this iPhone. Saved product codes sync with your inventory."
        let actual = Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") as? String
        XCTAssertEqual(actual, expected)
    }

    func testUITestingHooksStayOffWithoutTheLaunchArgument() {
        XCTAssertFalse(LaunchConfiguration.isUITesting)
        XCTAssertFalse(LaunchConfiguration.usesEphemeralStore)
        XCTAssertNil(LaunchConfiguration.simulatedReadiness())
    }

    func testCameraStatusArgumentFeedsTheAuthorizationPolicy() {
        XCTAssertEqual(
            LaunchConfiguration.simulatedReadiness(
                arguments: ["-uiTesting", "-cameraStatus=denied"],
                uiTesting: true
            ),
            .denied
        )
        XCTAssertEqual(
            LaunchConfiguration.simulatedReadiness(
                arguments: ["-uiTesting", "-cameraStatus=restricted"],
                uiTesting: true
            ),
            .restricted
        )
        XCTAssertEqual(
            LaunchConfiguration.simulatedReadiness(
                arguments: ["-uiTesting", "-cameraStatus=authorized"],
                uiTesting: true
            ),
            .ready
        )
        XCTAssertNil(
            LaunchConfiguration.simulatedReadiness(
                arguments: ["-cameraStatus=denied"],
                uiTesting: false
            )
        )
        XCTAssertNil(LaunchConfiguration.simulatedReadiness(arguments: ["-uiTesting"], uiTesting: true))
        XCTAssertNil(LaunchConfiguration.cameraStatus(in: ["-cameraStatus=nope"]))
    }

    func testSpeechStatusArgumentFeedsVoiceSearchReadiness() {
        XCTAssertEqual(
            LaunchConfiguration.simulatedVoiceReadiness(
                arguments: ["-uiTesting", "-speechStatus=denied"],
                uiTesting: true
            ),
            .denied
        )
        XCTAssertEqual(
            LaunchConfiguration.simulatedVoiceReadiness(
                arguments: ["-uiTesting"],
                uiTesting: true
            ),
            .unavailable
        )
        XCTAssertNil(
            LaunchConfiguration.simulatedVoiceReadiness(
                arguments: ["-speechStatus=denied"],
                uiTesting: false
            )
        )
        XCTAssertEqual(
            LaunchConfiguration.simulatedVoiceTranscript(
                arguments: ["-uiTesting", "-voiceTranscript=Paper_Plane"],
                uiTesting: true
            ),
            "Paper Plane"
        )
    }

    func testSiteLinksPointAtThePourSite() {
        XCTAssertEqual(SiteLinks.home.absoluteString, "https://pourstl.com")
        XCTAssertEqual(SiteLinks.privacy.absoluteString, "https://pourstl.com/privacy")
        XCTAssertEqual(SiteLinks.support.absoluteString, "https://pourstl.com/support")
        XCTAssertEqual(SiteLinks.supportEmail, "aturnbough93-1djw53@mail.grokbot.com")
        XCTAssertEqual(SiteLinks.supportMailto.absoluteString, "mailto:aturnbough93-1djw53@mail.grokbot.com")
    }
}
