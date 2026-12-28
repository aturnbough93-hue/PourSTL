import AuthenticationServices
import SwiftUI
import SwiftData
import UserNotifications

enum AppTab: String {
    case home, bar, shopping, favorites
}

/// Website addresses for the built-in recipes. PourSTL Web uses the same IDs, so a
/// shared link opens the app when it is installed and the web page when it is not.
enum RecipeLink {
    static func url(for recipe: Recipe) -> URL? {
        guard !recipe.isCustom else { return nil }
        return SiteLinks.home.appending(path: "try").appending(queryItems: [URLQueryItem(name: "recipe", value: id(for: recipe.name))])
    }

    /// The website's ID for a drink, made the way `slug` in scripts/export_web_catalog.py makes it.
    static func id(for name: String) -> String {
        let letters = name.decomposedStringWithCompatibilityMapping.unicodeScalars.filter(\.isASCII)
        return String(String.UnicodeScalarView(letters)).lowercased()
            .replacingOccurrences(of: "'", with: "")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }

    /// The drink a link asks for. A website ID comes first, because "Corpse Reviver #2"
    /// and "Corpse Reviver №2" are different drinks with the same spoken name.
    static func recipe(for request: String, in recipes: [Recipe]) -> Recipe? {
        let id = request.lowercased(), name = IngredientNormalizer.normalize(request)
        return recipes.first { !$0.isCustom && self.id(for: $0.name) == id }
            ?? recipes.first { IngredientNormalizer.normalize($0.name) == name }
    }

    static func recipeID(in url: URL) -> String? {
        guard url.scheme?.lowercased() == "https", url.host?.lowercased() == SiteLinks.home.host,
              url.path == "/try",
              let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "recipe" })?.value,
              !id.isEmpty else { return nil }
        return id
    }
}

/// Routes `pourstl://` deep links, with existing `pour://` links supported:
/// - pourstl://tab/bar, pourstl://tab/shopping, pourstl://tab/favorites
/// - pourstl://recipe?name=Negroni
/// - https://pourstl.com/try?recipe=negroni
@Observable
final class DeepLinkRouter {
    var pendingTab: AppTab? = nil
    var pendingRecipeName: String? = nil

    func handle(_ url: URL) {
        if let id = RecipeLink.recipeID(in: url) {
            pendingTab = .home
            pendingRecipeName = id
            return
        }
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

    private static var barSchema: Schema {
        Schema([
            Recipe.self,
            IngredientLine.self,
            InventoryItem.self,
            ShoppingListItem.self,
            Venue.self,
        ])
    }

    private static func openDefaultContainer() throws -> ModelContainer {
        if !LaunchConfiguration.usesEphemeralStore {
            try FileManager.default.createDirectory(
                at: .applicationSupportDirectory, withIntermediateDirectories: true
            )
        }
        let schema = barSchema
        let configuration = ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: LaunchConfiguration.usesEphemeralStore
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    static func openGuestContainer() throws -> ModelContainer {
        let schema = barSchema
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    static func openAccountContainer(_ id: UUID) throws -> ModelContainer {
        if LaunchConfiguration.testsAccountStoreRecovery { throw CocoaError(.fileReadNoPermission) }
        let folder = accountFolder(id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let schema = Schema([
            Recipe.self,
            IngredientLine.self,
            InventoryItem.self,
            ShoppingListItem.self,
            Venue.self,
            BarSyncCheckpoint.self,
        ])
        let configuration = ModelConfiguration(
            schema: schema, url: folder.appending(path: "Bar.store"), cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    static func removeAccountData(_ id: UUID) throws {
        let folder = accountFolder(id)
        if FileManager.default.fileExists(atPath: folder.path()) {
            try FileManager.default.removeItem(at: folder)
        }
        UserDefaults.standard.removePersistentDomain(forName: accountPreferencesName(id))
    }

    static func accountPreferencesName(_ id: UUID) -> String {
        "bar.pourstl.app.account.\(id.uuidString.lowercased())"
    }

    private static func accountFolder(_ id: UUID) -> URL {
        URL.applicationSupportDirectory
            .appending(path: "Accounts", directoryHint: .isDirectory)
            .appending(path: id.uuidString.lowercased(), directoryHint: .isDirectory)
    }
}

@main
struct PourSTLApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var legacyStore = PersistentStoreController()
    @State private var guestStore = PersistentStoreController(
        openContainer: PersistentStoreController.openGuestContainer
    )
    @State private var accountStore: PersistentStoreController?
    @State private var selectedAccountID: UUID?
    @State private var settings: AppSettings
    @State private var router = DeepLinkRouter()
    @State private var pro: ProEntitlementStore
    @State private var account = PourAccountStore()
    @State private var sync = BarCloudSync()
    @State private var showSignIn = false
    @State private var finishedSessionRestore = false
    @State private var removalError = false
    @State private var recoverySignOutError = false
    @State private var showDeletionConfirmation = false

    init() {
        let settings = AppSettings(defaults: LaunchConfiguration.settingsDefaults)
        if LaunchConfiguration.isUITesting {
            settings.hasCompletedOnboarding = true
        }
        _settings = State(initialValue: settings)
        _pro = State(initialValue: ProEntitlementStore.forAppLaunch(
            uiTesting: LaunchConfiguration.isUITesting, testsWithPro: LaunchConfiguration.testsWithPro
        ))
        UNUserNotificationCenter.current().delegate = TimerNotificationPresenter.shared
    }

    var body: some Scene {
        @Bindable var account = account
        WindowGroup {
            Group {
                if finishedSessionRestore, let activeStore {
                    if let container = activeStore.container {
                        ContentView()
                            .modelContainer(container)
                            .id(selectedAccountID)
                    } else if activeStore.hasAttemptedOpen {
                        StoreRecoveryView(
                            retry: activeStore.retry,
                            signOut: selectedAccountID == nil ? nil : signOutFromRecovery
                        )
                    } else {
                        openProgress
                    }
                } else {
                    openProgress
                }
            }
            .environment(settings)
            .environment(router)
            .environment(pro)
            .environment(account)
            .environment(sync)
            .environment(\.personalBarAccess, PersonalBarAccess(
                canSave: LaunchConfiguration.usesLocalPersonalBar || selectedAccountID != nil,
                requestSignIn: { showSignIn = true }
            ))
            .environment(\.barSyncActions, BarSyncActions(
                hasLegacyData: hasLegacyData, retryLegacyStore: retryLegacyStore,
                syncNow: syncNow, importLegacy: importLegacy
            ))
            .preferredColorScheme(settings.appearance.colorScheme)
            .tint(PourColor.accent)
            .task {
                if !LaunchConfiguration.isUITesting && !ProRuntime.isUnitTestHost {
                    await account.restoreSession()
                }
                selectStore(for: account.account?.id)
                finishedSessionRestore = true
                removeDeletedAccountData()
                await account.checkAccountStatus()
            }
            .task {
                let changes = NotificationCenter.default.notifications(
                    named: ASAuthorizationAppleIDProvider.credentialRevokedNotification
                )
                for await _ in changes {
                    await account.checkAccountStatus()
                }
            }
            .task {
                // XCTest hosts this app. Tests open the StoreKit session themselves.
                guard !ProRuntime.isUnitTestHost else { return }
                await pro.start()
            }
            .task(id: syncScope) {
                guard syncScope.isActive, syncScope.accountID != nil else { return }
                while !Task.isCancelled {
                    await synchronize(force: false)
                    do { try await Task.sleep(for: .seconds(5)) }
                    catch { return }
                }
            }
            .sheet(isPresented: $showSignIn) {
                NavigationStack {
                    AccountSettingsView(accountStore: account)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { showSignIn = false }
                            }
                        }
                }
            }
            .alert("Remove PourSTL from Sign in with Apple", isPresented: $account.needsManualAppleRevocation) {
                Button("Open Apple Account") {
                    if let url = URL(string: "https://account.apple.com/") { openURL(url) }
                }
                Button("Done", role: .cancel) {}
            } message: {
                Text("Your PourSTL account was deleted. In your Apple Account under Sign-In and Security, open Sign in with Apple and remove PourSTL.")
            }
            .alert(
                account.deletionWasConfirmed ? "PourSTL account deleted" : "Account data removed",
                isPresented: $showDeletionConfirmation
            ) {
                Button("Done", role: .cancel) {}
            } message: {
                Text(account.deletionWasConfirmed
                    ? "Your synced bar data and account have been deleted."
                    : "PourSTL removed this account’s data from this iPhone, but couldn’t confirm that the account was deleted online. If you can still sign in, delete it again.")
            }
            .alert("Local account data couldn’t be removed", isPresented: $removalError) {
                Button("Retry") { removeDeletedAccountData() }
                Button("Close", role: .cancel) {}
            } message: {
                Text("Try again to remove the deleted account’s saved data from this iPhone.")
            }
            .alert("You’ve been signed out", isPresented: $account.appleAccessEnded) {
                Button("Sign In") { showSignIn = true }
                Button("Not Now", role: .cancel) {}
            } message: {
                Text("PourSTL can no longer use Sign in with Apple on this iPhone. Sign in again to open your saved bar.")
            }
            .alert("Couldn’t sign out", isPresented: $recoverySignOutError) {
                Button("Close", role: .cancel) {}
            } message: {
                Text("PourSTL couldn’t clear the sign-in stored on this iPhone. Try signing out again.")
            }
            .onChange(of: account.account?.id) { _, id in
                selectStore(for: id)
                if id != nil { showSignIn = false }
            }
            .onChange(of: account.deletedAccountID) { _, id in
                guard id != nil else { return }
                removeDeletedAccountData()
                if !account.needsManualAppleRevocation && !removalError { showDeletionConfirmation = true }
            }
            .onOpenURL { router.handle($0) }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active,
                      !ProRuntime.isUnitTestHost,
                      !LaunchConfiguration.isUITesting else { return }
                Task { await pro.refreshEntitlements() }
                Task { await account.checkAccountStatus() }
            }
        }
    }

    private var activeStore: PersistentStoreController? {
        if LaunchConfiguration.usesLocalPersonalBar { return legacyStore }
        if account.account?.id != selectedAccountID { return nil }
        return selectedAccountID == nil ? guestStore : accountStore
    }

    private var openProgress: some View {
        ProgressView("Opening your bar…")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PourColor.background)
    }

    private var syncScope: SyncScope {
        SyncScope(accountID: selectedAccountID, isActive: scenePhase == .active)
    }

    private func selectStore(for id: UUID?) {
        guard selectedAccountID != id || activeStore?.hasAttemptedOpen != true else { return }
        sync.activate(accountID: id)
        selectedAccountID = id
        if let id {
            let store = PersistentStoreController {
                try PersistentStoreController.openAccountContainer(id)
            }
            accountStore = store
            settings = AppSettings(
                personalDefaults: UserDefaults(suiteName: PersistentStoreController.accountPreferencesName(id))
            )
            store.openIfNeeded()
            legacyStore.openIfNeeded()
        } else {
            accountStore = nil
            if !LaunchConfiguration.isUITesting {
                settings = AppSettings()
            }
            activeStore?.openIfNeeded()
        }
    }

    private func removeDeletedAccountData() {
        let ids = account.pendingLocalDeletionIDs
        guard !ids.isEmpty else { return }
        selectStore(for: account.account?.id)
        removalError = false
        for id in ids where account.account?.id != id {
            do {
                try PersistentStoreController.removeAccountData(id)
                try account.finishLocalDeletion(for: id)
            } catch {
                removalError = true
            }
        }
    }

    private func signOutFromRecovery() {
        Task {
            do { try await account.signOut() }
            catch { recoverySignOutError = true }
        }
    }

    private func hasLegacyData() -> Bool {
        guard let id = selectedAccountID, sync.canImportLegacy(for: id),
              let container = legacyStore.container else { return false }
        return AppSettings().hasSavedCosting || ((try? BarSyncLocalStore(container).hasLegacyValues()) ?? false)
    }

    private var retryLegacyStore: (() -> Void)? {
        guard let id = selectedAccountID, sync.canImportLegacy(for: id),
              legacyStore.hasAttemptedOpen, legacyStore.container == nil else { return nil }
        return legacyStore.retry
    }

    private func syncNow() async {
        await synchronize(force: true)
    }

    private func synchronize(force: Bool) async {
        await account.settleUnconfirmedDeletion()
        guard let id = selectedAccountID, let container = accountStore?.container,
              account.account?.id == id else { return }
        do {
            let authorization = try await account.authorizedAccount()
            guard authorization.accountID == id, !Task.isCancelled else { return }
            await sync.synchronize(account: authorization, container: container, force: force)
        } catch {
            sync.reportConnectivityIssue(for: id)
        }
    }

    private func importLegacy() async {
        guard let id = selectedAccountID, let source = legacyStore.container,
              let destination = accountStore?.container, account.account?.id == id else { return }
        let destinationSettings = settings
        do {
            let authorization = try await account.authorizedAccount()
            guard authorization.accountID == id, !Task.isCancelled else { return }
            await sync.importLegacy(
                account: authorization, from: source, to: destination,
                legacySettings: AppSettings(), accountSettings: destinationSettings
            )
        } catch {
            sync.reportConnectivityIssue(for: id)
        }
    }
}

private struct SyncScope: Equatable {
    let accountID: UUID?
    let isActive: Bool
}

private struct StoreRecoveryView: View {
    let retry: () -> Void
    let signOut: (() -> Void)?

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
                if let signOut {
                    Button("Sign out and browse as guest", action: signOut)
                        .frame(minHeight: 44)
                }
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
