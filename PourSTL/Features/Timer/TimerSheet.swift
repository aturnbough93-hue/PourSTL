import SwiftUI

/// Cocktail timer with a large circular progress ring and calibrated haptics
/// at the 10s, 5s and completion milestones. Respects Reduce Motion.
/// A local notification covers lock and background if the bartender allows alerts.
struct TimerSheet: View {
    var recipeName: String? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedSeconds: TimeInterval = 30
    @State private var endsAt: Date? = nil
    @State private var lastWholeSecond: Int? = nil
    @State private var didComplete = false
    @State private var alerts = TimerAlertController()

    private let presets: [TimeInterval] = [15, 30, 45, 60, 90, 120]

    private var isRunning: Bool { endsAt != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    presetChips
                    ring
                    controls
                    if alerts.showsDeniedCaption {
                        Text(TimerAlertCopy.deniedCaption)
                            .font(.footnote)
                            .foregroundStyle(PourColor.textSecondary)
                            .multilineTextAlignment(.center)
                            .accessibilityLabel(TimerAlertCopy.deniedCaption)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
            }
            .background(PourColor.background)
            .navigationTitle(recipeName ?? "Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismissTimer() }
                        .accessibilityLabel("Done")
                        .accessibilityAddTraits(.isButton)
                }
            }
        }
        .onAppear { updateLiveFeedback() }
        .onChange(of: scenePhase) { _, phase in
            updateLiveFeedback()
            if phase == .active {
                completeIfNeeded(at: Date())
                Task { await refreshAlertsAfterBecomingActive() }
            }
        }
        .onChange(of: isRunning) { _, _ in
            updateLiveFeedback()
        }
        .onDisappear {
            endsAt = nil
            TimerAlertSession.shared.liveTimerProvidesFeedback = false
            cancelAlert(clearDelivered: true)
        }
    }

    private var presetChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { seconds in
                    let selected = selectedSeconds == seconds && !isRunning
                    Button {
                        selectedSeconds = seconds
                        didComplete = false
                        Haptics.selection()
                    } label: {
                        Text(formatPreset(seconds))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? .black : PourColor.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .frame(minHeight: 44)
                            .background(selected ? PourColor.accentFill : PourColor.surface, in: Capsule())
                    }
                    .disabled(isRunning)
                    .accessibilityLabel("\(formatPreset(seconds)) timer\(selected ? ", selected" : "")")
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
        .frame(minHeight: 40)
    }

    private var ringSide: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 220 : 260
    }

    private var ring: some View {
        Group {
            if isRunning {
                TimelineView(.periodic(from: .now, by: 0.05)) { context in
                    ringContent(at: context.date)
                }
            } else {
                ringContent(at: .now)
            }
        }
        .frame(maxWidth: ringSide)
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private func ringContent(at date: Date) -> some View {
        let remaining = remaining(at: date)
        let progress = didComplete ? 0 : (isRunning ? remaining / selectedSeconds : 1)
        return ZStack {
            Circle()
                .stroke(PourColor.surface, lineWidth: 14)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(
                    PourColor.accent,
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 0.05), value: progress)
            VStack(spacing: 4) {
                Text(formatRemaining(remaining))
                    .font(.largeTitle.weight(.semibold).monospacedDigit())
                    .foregroundStyle(PourColor.textPrimary)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(didComplete ? "Complete" : (isRunning ? "remaining" : "ready"))
                    .font(.subheadline)
                    .foregroundStyle(PourColor.textTertiary)
            }
            .padding(.horizontal, 24)
        }
        .onChange(of: Int(remaining.rounded(.up))) { _, whole in
            fireHaptics(at: whole)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(didComplete ? "Timer complete" : "Timer, \(formatRemaining(remaining)) remaining")
        .accessibilityAddTraits(isRunning ? .updatesFrequently : [])
    }

    private var controls: some View {
        HStack(spacing: 16) {
            if isRunning {
                Button {
                    stopTimer()
                } label: {
                    Text("Stop")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(PourColor.destructive)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(PourColor.destructive.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                }
                .accessibilityLabel("Stop timer")
                .accessibilityAddTraits(.isButton)
            } else {
                Button {
                    startTimer()
                } label: {
                    Text("Start")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(PourColor.accentFill, in: RoundedRectangle(cornerRadius: 14))
                }
                .accessibilityLabel("Start timer")
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private func remaining(at date: Date) -> TimeInterval {
        guard let endsAt else { return didComplete ? 0 : selectedSeconds }
        return max(0, endsAt.timeIntervalSince(date))
    }

    /// Milestone haptics: medium tap at 10s, light ticks at 5s and below, success on completion.
    private func fireHaptics(at wholeSeconds: Int) {
        guard isRunning else { return }
        defer { lastWholeSecond = wholeSeconds }
        guard lastWholeSecond != wholeSeconds else { return }

        if wholeSeconds == 10 {
            Haptics.mediumTap()
        } else if wholeSeconds <= 5 && wholeSeconds > 0 {
            Haptics.lightTick()
        } else if wholeSeconds <= 0 {
            finishTimer(playHaptic: true)
        }
    }

    private func startTimer() {
        let ends = Date().addingTimeInterval(selectedSeconds)
        endsAt = ends
        lastWholeSecond = Int(selectedSeconds)
        didComplete = false
        Haptics.mediumTap()
        updateLiveFeedback()
        Task {
            await alerts.prepareForStart()
            guard endsAt == ends else { return }
            await alerts.arm(endsAt: ends, recipeName: recipeName)
        }
    }

    private func stopTimer() {
        endsAt = nil
        lastWholeSecond = nil
        updateLiveFeedback()
        cancelAlert(clearDelivered: true)
        Haptics.warning()
    }

    private func completeIfNeeded(at date: Date) {
        guard isRunning, remaining(at: date) <= 0 else { return }
        finishTimer(playHaptic: true)
    }

    private func finishTimer(playHaptic: Bool) {
        guard !didComplete else {
            endsAt = nil
            return
        }
        didComplete = true
        if playHaptic {
            Haptics.success()
        }
        endsAt = nil
        // Keep live feedback until the pending alert is removed so a late willPresent
        // cannot banner a completion the timer sheet already signaled.
        Task {
            await alerts.cancel(clearDelivered: scenePhase == .active)
            updateLiveFeedback()
        }
    }

    private func dismissTimer() {
        endsAt = nil
        cancelAlert(clearDelivered: true)
        dismiss()
    }

    private func cancelAlert(clearDelivered: Bool) {
        Task { await alerts.cancel(clearDelivered: clearDelivered) }
    }

    private func refreshAlertsAfterBecomingActive() async {
        let runningEndsAt = endsAt
        await alerts.refreshAfterSettingsChange(runningEndsAt: runningEndsAt, recipeName: recipeName)
        guard endsAt == runningEndsAt else { return }
    }

    private func updateLiveFeedback() {
        TimerAlertSession.shared.liveTimerProvidesFeedback = TimerAlertPolicy.timerIsLive(
            isRunning: isRunning,
            didComplete: didComplete,
            sceneIsActive: scenePhase == .active
        )
    }

    private func formatPreset(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        if total < 60 { return "\(total)s" }
        let remainder = total % 60
        return remainder == 0 ? "\(total / 60)m" : "\(total / 60)m \(remainder)s"
    }

    private func formatRemaining(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
