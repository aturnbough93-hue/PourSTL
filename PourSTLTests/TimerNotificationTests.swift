import UserNotifications
import XCTest
@testable import PourSTL

final class TimerNotificationTests: XCTestCase {
    func testCopyUsesTheRecipeNameWhenPresent() {
        XCTAssertEqual(TimerAlertCopy.title(recipeName: "Negroni"), "Negroni timer")
        XCTAssertEqual(TimerAlertCopy.body(recipeName: "Negroni"), "Negroni is ready.")
        XCTAssertEqual(TimerAlertCopy.title(recipeName: "  "), "Timer complete")
        XCTAssertEqual(TimerAlertCopy.body(recipeName: nil), "Your prep timer is done.")
        XCTAssertEqual(TimerAlertCopy.identifier, "bar.pourstl.app.timer.complete")
    }

    func testFireIntervalRequiresAFutureEndDate() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertNil(TimerAlertPolicy.fireInterval(endsAt: now, now: now))
        XCTAssertNil(TimerAlertPolicy.fireInterval(endsAt: now.addingTimeInterval(-1), now: now))
        XCTAssertEqual(
            TimerAlertPolicy.fireInterval(endsAt: now.addingTimeInterval(30), now: now),
            30
        )
        XCTAssertEqual(
            TimerAlertPolicy.fireInterval(endsAt: now.addingTimeInterval(0.01), now: now),
            TimerAlertPolicy.minimumInterval
        )
    }

    func testSchedulingRequiresAuthorizationAndANormalLaunch() {
        XCTAssertTrue(TimerAlertPolicy.shouldSchedule(authorization: .authorized, uiTesting: false))
        XCTAssertTrue(TimerAlertPolicy.shouldSchedule(authorization: .provisional, uiTesting: false))
        XCTAssertFalse(TimerAlertPolicy.shouldSchedule(authorization: .denied, uiTesting: false))
        XCTAssertFalse(TimerAlertPolicy.shouldSchedule(authorization: .notDetermined, uiTesting: false))
        XCTAssertFalse(TimerAlertPolicy.shouldSchedule(authorization: .authorized, uiTesting: true))
    }

    func testBannerPresentsUnlessTheLiveTimerIsProvidingFeedback() {
        XCTAssertFalse(TimerAlertPolicy.shouldPresentAlert(liveTimerProvidesFeedback: true))
        XCTAssertTrue(TimerAlertPolicy.shouldPresentAlert(liveTimerProvidesFeedback: false))
    }

    func testOpenTimerStaysLiveAfterItCompletesOnScreen() {
        XCTAssertTrue(TimerAlertPolicy.timerIsLive(isRunning: true, didComplete: false, sceneIsActive: true))
        XCTAssertTrue(TimerAlertPolicy.timerIsLive(isRunning: false, didComplete: true, sceneIsActive: true))
        XCTAssertFalse(TimerAlertPolicy.timerIsLive(isRunning: false, didComplete: false, sceneIsActive: true))
        XCTAssertFalse(TimerAlertPolicy.timerIsLive(isRunning: true, didComplete: false, sceneIsActive: false))
        XCTAssertFalse(TimerAlertPolicy.timerIsLive(isRunning: false, didComplete: true, sceneIsActive: false))
    }

    func testAuthorizationStatusMapping() {
        XCTAssertEqual(SystemTimerNotificationScheduler.map(.notDetermined), .notDetermined)
        XCTAssertEqual(SystemTimerNotificationScheduler.map(.denied), .denied)
        XCTAssertEqual(SystemTimerNotificationScheduler.map(.authorized), .authorized)
        XCTAssertEqual(SystemTimerNotificationScheduler.map(.provisional), .provisional)
        XCTAssertEqual(SystemTimerNotificationScheduler.map(.ephemeral), .authorized)
    }

    @MainActor
    func testStartRequestsPermissionThenSchedulesWhenAllowed() async {
        let scheduler = FakeTimerNotificationScheduler()
        scheduler.authorization = .notDetermined
        scheduler.requestResult = .authorized
        let alerts = TimerAlertController(scheduler: scheduler, uiTesting: false)
        let endsAt = Date().addingTimeInterval(30)

        await alerts.prepareForStart()
        await alerts.arm(endsAt: endsAt, recipeName: "Negroni")

        XCTAssertEqual(scheduler.requestCount, 1)
        XCTAssertEqual(alerts.authorization, .authorized)
        XCTAssertEqual(scheduler.scheduled.count, 1)
        XCTAssertEqual(scheduler.scheduled.first?.recipeName, "Negroni")
        XCTAssertEqual(scheduler.scheduled.first?.date, endsAt)
        XCTAssertFalse(alerts.showsDeniedCaption)
    }

    @MainActor
    func testDeniedPermissionKeepsTheTimerLocalAndShowsTheCaption() async {
        let scheduler = FakeTimerNotificationScheduler()
        scheduler.authorization = .denied
        let alerts = TimerAlertController(scheduler: scheduler, uiTesting: false)

        await alerts.prepareForStart()
        await alerts.arm(endsAt: Date().addingTimeInterval(15), recipeName: nil)

        XCTAssertEqual(scheduler.requestCount, 0)
        XCTAssertTrue(scheduler.scheduled.isEmpty)
        XCTAssertTrue(alerts.showsDeniedCaption)
        XCTAssertGreaterThanOrEqual(scheduler.cancelCount, 1)
    }

    @MainActor
    func testUITestingNeverPromptsOrSchedules() async {
        let scheduler = FakeTimerNotificationScheduler()
        scheduler.authorization = .authorized
        let alerts = TimerAlertController(scheduler: scheduler, uiTesting: true)

        await alerts.prepareForStart()
        await alerts.arm(endsAt: Date().addingTimeInterval(15), recipeName: "Negroni")

        XCTAssertEqual(scheduler.requestCount, 0)
        XCTAssertTrue(scheduler.scheduled.isEmpty)
        XCTAssertFalse(alerts.showsDeniedCaption)
    }

    @MainActor
    func testStopCancelsAPendingAlert() async {
        let scheduler = FakeTimerNotificationScheduler()
        scheduler.authorization = .authorized
        let alerts = TimerAlertController(scheduler: scheduler, uiTesting: false)

        await alerts.prepareForStart()
        await alerts.arm(endsAt: Date().addingTimeInterval(45), recipeName: "Daiquiri")
        XCTAssertEqual(scheduler.scheduled.count, 1)
        await alerts.cancel(clearDelivered: true)

        XCTAssertTrue(scheduler.scheduled.isEmpty)
        XCTAssertEqual(scheduler.cancelCount, 1)
        XCTAssertEqual(scheduler.clearDeliveredCount, 1)
    }

    @MainActor
    func testCancelDuringArmDoesNotLeaveAStaleAlert() async {
        let scheduler = FakeTimerNotificationScheduler()
        scheduler.authorization = .authorized
        scheduler.scheduleDelayNanoseconds = 50_000_000
        let alerts = TimerAlertController(scheduler: scheduler, uiTesting: false)
        let endsAt = Date().addingTimeInterval(30)

        await alerts.prepareForStart()
        async let arming: Void = alerts.arm(endsAt: endsAt, recipeName: "Negroni")
        await scheduler.waitUntilSchedulingStarted()
        await alerts.cancel(clearDelivered: true)
        await arming

        XCTAssertTrue(scheduler.scheduled.isEmpty)
        XCTAssertGreaterThanOrEqual(scheduler.cancelCount, 1)
    }

    @MainActor
    func testSettingsRefreshDoesNotRearmAfterCancel() async {
        let scheduler = FakeTimerNotificationScheduler()
        scheduler.authorization = .denied
        scheduler.authorizationDelayNanoseconds = 40_000_000
        let alerts = TimerAlertController(scheduler: scheduler, uiTesting: false)
        let endsAt = Date().addingTimeInterval(20)

        await alerts.prepareForStart()
        scheduler.authorization = .authorized
        scheduler.resetAuthorizationReadFlag()
        async let refresh: Void = alerts.refreshAfterSettingsChange(runningEndsAt: endsAt, recipeName: "Negroni")
        await scheduler.waitUntilAuthorizationReadStarted()
        await alerts.cancel(clearDelivered: true)
        await refresh

        XCTAssertTrue(scheduler.scheduled.isEmpty)
    }

    @MainActor
    func testSettingsRefreshRearmsARunningTimer() async {
        let scheduler = FakeTimerNotificationScheduler()
        scheduler.authorization = .denied
        let alerts = TimerAlertController(scheduler: scheduler, uiTesting: false)
        let endsAt = Date().addingTimeInterval(20)

        await alerts.prepareForStart()
        await alerts.arm(endsAt: endsAt, recipeName: "Negroni")
        XCTAssertTrue(scheduler.scheduled.isEmpty)
        XCTAssertTrue(alerts.showsDeniedCaption)

        scheduler.authorization = .authorized
        await alerts.refreshAfterSettingsChange(runningEndsAt: endsAt, recipeName: "Negroni")

        XCTAssertEqual(alerts.authorization, .authorized)
        XCTAssertFalse(alerts.showsDeniedCaption)
        XCTAssertEqual(scheduler.scheduled.count, 1)
        XCTAssertEqual(scheduler.scheduled.first?.date, endsAt)
    }

    @MainActor
    func testPastEndDateDoesNotSchedule() async {
        let scheduler = FakeTimerNotificationScheduler()
        scheduler.authorization = .authorized
        let alerts = TimerAlertController(scheduler: scheduler, uiTesting: false)
        let now = Date()

        await alerts.prepareForStart()
        await alerts.arm(endsAt: now.addingTimeInterval(-2), recipeName: "Negroni", now: now)

        XCTAssertTrue(scheduler.scheduled.isEmpty)
        XCTAssertEqual(scheduler.cancelCount, 1)
    }
}

private final class FakeTimerNotificationScheduler: TimerNotificationScheduling {
    var authorization: TimerNotificationAuthorization = .notDetermined
    var requestResult: TimerNotificationAuthorization = .authorized
    var requestCount = 0
    var scheduled: [(date: Date, recipeName: String?)] = []
    var cancelCount = 0
    var clearDeliveredCount = 0
    var scheduleDelayNanoseconds: UInt64 = 0
    var authorizationDelayNanoseconds: UInt64 = 0
    private var schedulingStarted = false
    private var authorizationReadStarted = false

    func currentAuthorization() async -> TimerNotificationAuthorization {
        authorizationReadStarted = true
        if authorizationDelayNanoseconds > 0 {
            try? await Task.sleep(nanoseconds: authorizationDelayNanoseconds)
        }
        return authorization
    }

    func waitUntilSchedulingStarted() async {
        while !schedulingStarted {
            await Task.yield()
        }
    }

    func waitUntilAuthorizationReadStarted() async {
        while !authorizationReadStarted {
            await Task.yield()
        }
    }

    func resetAuthorizationReadFlag() {
        authorizationReadStarted = false
    }

    func requestAuthorization() async -> TimerNotificationAuthorization {
        requestCount += 1
        authorization = requestResult
        return requestResult
    }

    func scheduleCompletion(at date: Date, recipeName: String?) async {
        schedulingStarted = true
        if scheduleDelayNanoseconds > 0 {
            try? await Task.sleep(nanoseconds: scheduleDelayNanoseconds)
        }
        scheduled.append((date, recipeName))
    }

    func cancelPending() async {
        cancelCount += 1
        scheduled.removeAll()
    }

    func clearDelivered() async {
        clearDeliveredCount += 1
    }
}
