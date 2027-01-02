import SwiftUI
import SwiftData
import UserNotifications

enum AppTab: String {
    case home, bar, shopping, favorites
}

/// Routes `pourstl://` deep links, with existing `pour://` links supported:
/// - pourstl://tab/bar, pourstl://tab/shopping, pourstl://tab/favorites
/// - pourstl://recipe?name=Negroni
@Observable
final class DeepLinkRouter {
    var pendingTab: AppTab? = nil
    var pendingRecipeName: String? = nil

    func handle(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(), ["pourstl", "pour"].contains(scheme) else { return }
        switch url.host?.lowercased() {
        case "tab":
            if let raw = Self.firstPathSegment(in: url),
               let tab = AppTab(rawValue: raw.lowercased()) {
                pendingTab = tab
            }
        case "recipe":
            if let name = Self.recipeName(in: url) {
                pendingTab = .home
                pendingRecipeName = name
            }
        default:
            break
        }
    }

    private static func recipeName(in url: URL) -> String? {
        if let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name.caseInsensitiveCompare("name") == .orderedSame })?.value {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        guard let raw = firstPathSegment(in: url) else { return nil }
        let decoded = (raw.removingPercentEncoding ?? raw)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return decoded.isEmpty || decoded == "/" ? nil : decoded
    }

    /// Drops the leading slash component and ignores empty or `"/"` segments.
    private static func firstPathSegment(in url: URL) -> String? {
        url.pathComponents
            .dropFirst()
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty && $0 != "/" }
    }
}

/// Opens the same persistent store on every attempt. A failed open never creates
/// a replacement store, clears data, or mounts views that could seed new data.
@Observable
final class PersistentStoreController {
    private(set) var container: ModelContainer?
    private(set) var hasAttemptedOpen = false
    private let openContainer: () throws -> ModelContainer

    init(openContainer: @escaping () throws -> ModelContainer) {
        self.openContainer = openContainer
    }

    convenience init() {
        self.init(openContainer: PersistentStoreController.openDefaultContainer)
    }

    func openIfNeeded() {
        guard !hasAttemptedOpen else { return }
        retry()
    }

    func retry() {
        // Keep a successfully loaded store and its active contexts intact.
        guard container == nil else { return }
        do {
            container = try openContainer()
        } catch {
            // Leave the original store untouched so a later attempt can recover.
        }
        hasAttemptedOpen = true
    }

    private static func openDefaultContainer() throws -> ModelContainer {
        let schema = Schema([
            Recipe.self,
            IngredientLine.self,
            InventoryItem.self,
            ShoppingListItem.self,
            Venue.self,
        ])
        let inMemory = LaunchConfiguration.usesEphemeralStore
        if !inMemory {
            // A fresh install has no Application Support folder; SwiftData's default
            // store lives there and Core Data otherwise logs a failed open first.
            try FileManager.default.createDirectory(
                at: .applicationSupportDirectory,
                withIntermediateDirectories: true
            )
        }
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}

@main
struct PourSTLApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: PersistentStoreController
    @State private var settings: AppSettings
    @State private var router: DeepLinkRouter

    @State private var pro: ProEntitlementStore

    init() {
        let settings = AppSettings(defaults: LaunchConfiguration.settingsDefaults)
        if LaunchConfiguration.isUITesting {
            settings.hasCompletedOnboarding = true
        }
        _store = State(initialValue: PersistentStoreController())
        _settings = State(initialValue: settings)
        _router = State(initialValue: DeepLinkRouter())
        _pro = State(initialValue: ProEntitlementStore.forAppLaunch(
            uiTesting: LaunchConfiguration.isUITesting, testsWithPro: LaunchConfiguration.testsWithPro
        ))
        UNUserNotificationCenter.current().delegate = TimerNotificationPresenter.shared
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let container = store.container {
                    ContentView()
                        .modelContainer(container)
                } else if store.hasAttemptedOpen {
                    StoreRecoveryView { store.retry() }
                } else {
                    ProgressView("Opening your bar…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(PourColor.background)
                }
            }
            .environment(settings)
            .environment(router)
            .environment(pro)
            .preferredColorScheme(settings.appearance.colorScheme)
            .tint(PourColor.accent)
            .task { store.openIfNeeded() }
            .task {
                // XCTest hosts this app. Tests open the StoreKit session themselves.
                guard !ProRuntime.isUnitTestHost else { return }
                await pro.start()
            }
            .onOpenURL { router.handle($0) }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active,
                      !ProRuntime.isUnitTestHost,
                      !LaunchConfiguration.isUITesting else { return }
                Task { await pro.refreshEntitlements() }
            }
        }
    }
}

private struct StoreRecoveryView: View {
    let retry: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 48))
                    .foregroundStyle(PourColor.accent)
                    .accessibilityHidden(true)
                Text("Your bar needs a moment")
                    .font(.pourTitle)
                    .foregroundStyle(PourColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("PourSTL couldn’t open your saved recipes and inventory. Your data has not been erased. Try again, or close and reopen PourSTL.")
                    .font(.body)
                    .foregroundStyle(PourColor.textSecondary)
                Button("Retry", action: retry)
                    .buttonStyle(PourPrimaryButtonStyle())
                Link("Get help", destination: SiteLinks.support)
                    .font(.body.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .multilineTextAlignment(.center)
            .padding(28)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
            .padding(.top, 72)
        }
        .background(PourColor.background)
    }
}
