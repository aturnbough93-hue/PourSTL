import Foundation
import Observation
import UIKit
import UserNotifications

/// Copy and identifiers for the on-device timer completion alert.
enum TimerAlertCopy {
    static let identifier = "bar.pourstl.app.timer.complete"

    static func title(recipeName: String?) -> String {
        let trimmed = recipeName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Timer complete" : "\(trimmed) timer"
    }

    static func body(recipeName: String?) -> String {
        let trimmed = recipeName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Your prep timer is done." : "\(trimmed) is ready."
    }

    static let deniedCaption =
        "Alerts are off. Keep PourSTL open to feel the timer finish, or allow notifications in Settings."
}

enum TimerNotificationAuthorization: Equatable {
    case notDetermined
    case denied
    case authorized
    case provisional
}

/// Schedules a local alert when a running timer finishes. Nothing is sent off the device.
protocol TimerNotificationScheduling: AnyObject {
    func currentAuthorization() async -> TimerNotificationAuthorization
    func requestAuthorization() async -> TimerNotificationAuthorization
    func scheduleCompletion(at date: Date, recipeName: String?) async
    func cancelPending() async
    func clearDelivered() async
}

enum TimerAlertPolicy {
    /// `UNTimeIntervalNotificationTrigger` requires a positive interval.
    static let minimumInterval: TimeInterval = 0.1

    static func fireInterval(endsAt: Date, now: Date) -> TimeInterval? {
        let remaining = endsAt.timeIntervalSince(now)
        guard remaining > 0 else { return nil }
        return max(remaining, minimumInterval)
    }

    static func shouldSchedule(authorization: TimerNotificationAuthorization, uiTesting: Bool) -> Bool {
        guard !uiTesting else { return false }
        switch authorization {
        case .authorized, .provisional:
            return true
        case .notDetermined, .denied:
            return false
        }
    }

    /// The open timer screen signals completion itself, so it stays live after finishing.
    /// Otherwise an alert already on its way would repeat what the person just saw.
    static func timerIsLive(isRunning: Bool, didComplete: Bool, sceneIsActive: Bool) -> Bool {
        (isRunning || didComplete) && sceneIsActive
    }

    /// Keep the banner quiet only while the live timer UI is actually providing feedback.
    static func shouldPresentAlert(liveTimerProvidesFeedback: Bool) -> Bool {
        !liveTimerProvidesFeedback
    }
}

/// Tracks whether the on-screen timer is currently able to signal completion.
@MainActor
final class TimerAlertSession {
    static let shared = TimerAlertSession()
    var liveTimerProvidesFeedback = false
}

/// Arms and cancels the timer alert around start, stop, completion, and sheet dismissal.
@MainActor
@Observable
final class TimerAlertController {
    private let scheduler: TimerNotificationScheduling
    private let uiTesting: Bool
    private(set) var authorization: TimerNotificationAuthorization = .notDetermined
    private var generation = 0
    private var serial: Task<Void, Never>?

    init(
        scheduler: TimerNotificationScheduling = SystemTimerNotificationScheduler.shared,
        uiTesting: Bool = LaunchConfiguration.isUITesting
    ) {
        self.scheduler = scheduler
        self.uiTesting = uiTesting
    }

    var showsDeniedCaption: Bool {
        !uiTesting && authorization == .denied
    }

    func prepareForStart() async {
        guard !uiTesting else {
            authorization = .denied
            return
        }
        var status = await scheduler.currentAuthorization()
        if status == .notDetermined {
            status = await scheduler.requestAuthorization()
        }
        authorization = status
    }

    /// Re-reads Settings without prompting, then arms a running timer if alerts are now allowed.
    func refreshAfterSettingsChange(runningEndsAt: Date?, recipeName: String?) async {
        guard !uiTesting else { return }
        let token = generation
        authorization = await scheduler.currentAuthorization()
        guard token == generation, let runningEndsAt else { return }
        await arm(endsAt: runningEndsAt, recipeName: recipeName)
    }

    func arm(endsAt: Date, recipeName: String?, now: Date = Date()) async {
        let token = generation
        await enqueue {
            guard token == self.generation else { return }
            guard TimerAlertPolicy.shouldSchedule(authorization: self.authorization, uiTesting: self.uiTesting) else {
                await self.scheduler.cancelPending()
                return
            }
            guard TimerAlertPolicy.fireInterval(endsAt: endsAt, now: now) != nil else {
                await self.scheduler.cancelPending()
                return
            }
            await self.scheduler.scheduleCompletion(at: endsAt, recipeName: recipeName)
        }
    }

    func cancel(clearDelivered: Bool) async {
        generation += 1
        await enqueue {
            await self.scheduler.cancelPending()
            if clearDelivered {
                await self.scheduler.clearDelivered()
            }
        }
    }

    private func enqueue(_ work: @escaping @MainActor () async -> Void) async {
        let previous = serial
        let task = Task { @MainActor in
            await previous?.value
            await work()
        }
        serial = task
        await task.value
    }
}

final class SystemTimerNotificationScheduler: TimerNotificationScheduling {
    static let shared = SystemTimerNotificationScheduler()

    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func currentAuthorization() async -> TimerNotificationAuthorization {
        Self.map(await center.notificationSettings().authorizationStatus)
    }

    func requestAuthorization() async -> TimerNotificationAuthorization {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            return granted ? .authorized : .denied
        } catch {
            return .denied
        }
    }

    func scheduleCompletion(at date: Date, recipeName: String?) async {
        await cancelPending()
        guard let interval = TimerAlertPolicy.fireInterval(endsAt: date, now: Date()) else { return }
        let content = UNMutableNotificationContent()
        content.title = TimerAlertCopy.title(recipeName: recipeName)
        content.body = TimerAlertCopy.body(recipeName: recipeName)
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(
            identifier: TimerAlertCopy.identifier,
            content: content,
            trigger: trigger
        )
        try? await center.add(request)
    }

    func cancelPending() async {
        center.removePendingNotificationRequests(withIdentifiers: [TimerAlertCopy.identifier])
    }

    func clearDelivered() async {
        center.removeDeliveredNotifications(withIdentifiers: [TimerAlertCopy.identifier])
    }

    static func map(_ status: UNAuthorizationStatus) -> TimerNotificationAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .authorized, .ephemeral: return .authorized
        case .provisional: return .provisional
        @unknown default: return .denied
        }
    }
}

/// Foreground timer UI already shows completion and plays haptics, so the banner stays quiet
/// while that live timer is active. Inactive scenes, relaunch, and background still present.
final class TimerNotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = TimerNotificationPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        if notification.request.identifier == TimerAlertCopy.identifier {
            let liveFeedback = await MainActor.run {
                TimerAlertSession.shared.liveTimerProvidesFeedback
                    && UIApplication.shared.applicationState == .active
            }
            return TimerAlertPolicy.shouldPresentAlert(liveTimerProvidesFeedback: liveFeedback)
                ? [.banner, .sound, .list]
                : []
        }
        return [.banner, .sound, .list]
    }
}
