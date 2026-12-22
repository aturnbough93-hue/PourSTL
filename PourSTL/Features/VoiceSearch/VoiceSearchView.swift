import SwiftUI
import UIKit

struct VoiceSearchView: View {
    var onApply: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var controller = VoiceSearchController()
    @State private var didPrepare = false

    var body: some View {
        NavigationStack {
            Group {
                switch controller.readiness {
                case .ready:
                    listeningScreen
                case .denied, .restricted, .unavailable:
                    fallbackScreen
                case nil, .needsPermission:
                    ProgressView(controller.readiness == .needsPermission ? "Waiting for microphone and speech access…" : "Checking voice search…")
                        .font(.body)
                        .foregroundStyle(PourColor.textSecondary)
                        .tint(PourColor.accent)
                        .accessibilityLabel(controller.readiness == .needsPermission ? "Waiting for microphone and speech access" : "Checking voice search")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PourColor.background)
            .navigationTitle("Voice Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        controller.cancel()
                        dismiss()
                    }
                    .accessibilityLabel("Cancel voice search")
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
        .task { await prepare() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await prepare(startListeningIfNeeded: false) }
            } else if phase != .active, controller.phase == .listening {
                controller.stopListening()
            }
        }
        .onDisappear { controller.stopListening() }
    }

    private var listeningScreen: some View {
        VStack(spacing: 24) {
            Image(systemName: controller.phase == .listening ? "mic.fill" : "mic")
                .font(.system(size: 56, weight: .regular))
                .foregroundStyle(PourColor.accent)
                .accessibilityHidden(true)
            Text(statusTitle)
                .font(.pourTitle2)
                .foregroundStyle(PourColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(transcriptText)
                .font(.title3)
                .foregroundStyle(PourColor.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 72)
                .accessibilityLabel(transcriptText)
            if case .failed(let message) = controller.phase {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(PourColor.destructive)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel(message)
            }
            VStack(spacing: 12) {
                if controller.phase == .listening {
                    Button("Stop") { controller.stopListening() }
                        .buttonStyle(PourPrimaryButtonStyle())
                        .accessibilityLabel("Stop listening")
                        .accessibilityAddTraits(.isButton)
                } else {
                    Button("Listen again") { startIfPossible() }
                        .buttonStyle(PourPrimaryButtonStyle())
                        .accessibilityLabel("Listen again")
                        .accessibilityAddTraits(.isButton)
                }
                Button("Search") { applyAndDismiss() }
                    .buttonStyle(PourSecondaryButtonStyle())
                    .disabled(!controller.canApply)
                    .opacity(controller.canApply ? 1 : 0.45)
                    .accessibilityLabel("Search recipes")
                    .accessibilityHint(controller.canApply ? "Uses the spoken words to search recipes" : "Speak or type a search first")
                    .accessibilityAddTraits(.isButton)
            }
            typedSearchFields
        }
        .padding(32)
    }

    private var fallbackScreen: some View {
        let title = controller.readiness?.fallbackTitle ?? "Voice search"
        let message = controller.readiness?.fallbackMessage ?? "Type a drink, ingredient, or brand instead."
        return ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "mic.slash")
                    .font(.system(size: 52, weight: .regular))
                    .foregroundStyle(PourColor.accent)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.pourTitle2)
                    .foregroundStyle(PourColor.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.body)
                    .foregroundStyle(PourColor.textSecondary)
                    .multilineTextAlignment(.center)
                if controller.readiness?.offersSettings == true {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .buttonStyle(PourPrimaryButtonStyle())
                    .accessibilityLabel("Open Settings")
                    .accessibilityAddTraits(.isButton)
                }
                typedSearchFields
            }
            .padding(24)
        }
    }

    private var typedSearchFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Drink, ingredient, or brand", text: typedQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(controller.phase == .listening)
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(PourColor.surface, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("Spoken search")
                .accessibilityHint(controller.phase == .listening ? "Stop listening before editing the search" : "Edit the search query")
                .onSubmit { applyAndDismiss() }
            Button("Search recipes") { applyAndDismiss() }
                .buttonStyle(PourPrimaryButtonStyle())
                .disabled(!controller.canApply)
                .opacity(controller.canApply ? 1 : 0.45)
                .accessibilityLabel("Search recipes")
                .accessibilityAddTraits(.isButton)
        }
    }

    private var statusTitle: String {
        switch controller.phase {
        case .listening: return "Listening"
        case .stopped: return controller.canApply ? "Search this?" : "Didn’t catch that"
        case .failed: return "Couldn’t hear that"
        case .requestingPermission: return "Waiting for access"
        case .idle: return "Voice search"
        }
    }

    private var transcriptText: String {
        let spoken = VoiceSearchQuery.cleaned(controller.transcript)
        if !spoken.isEmpty { return spoken }
        if controller.phase == .listening { return "Say a drink, ingredient, or brand." }
        return "Tap Listen again, or type a search below."
    }

    private func prepare(startListeningIfNeeded: Bool = true) async {
        if let simulated = LaunchConfiguration.simulatedVoiceReadiness() {
            await controller.prepare(simulated: simulated, requestPermissions: false)
            if let transcript = LaunchConfiguration.simulatedVoiceTranscript() {
                controller.applyTranscript(transcript)
            }
            didPrepare = true
            return
        }
        await controller.prepare()
        guard startListeningIfNeeded, !didPrepare else { return }
        didPrepare = true
        startIfPossible()
    }

    private func startIfPossible() {
        guard !LaunchConfiguration.isUITesting else { return }
        controller.startListening()
    }

    private func applyAndDismiss() {
        guard let query = controller.commitQuery() else { return }
        onApply(query)
        dismiss()
    }

    private var typedQuery: Binding<String> {
        Binding(
            get: { controller.typedFallback },
            set: { controller.updateTypedQuery($0) }
        )
    }
}

private struct PourSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(PourColor.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(PourColor.surface.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(PourColor.border, lineWidth: 1))
    }
}
