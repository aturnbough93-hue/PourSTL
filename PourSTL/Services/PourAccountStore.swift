import AuthenticationServices
import Foundation
import Observation
import Security

struct PourAccountConfiguration: Sendable {
    let baseURL: URL
    let publishableKey: String

    init(baseURL: URL, publishableKey: String) {
        self.baseURL = baseURL
        self.publishableKey = publishableKey
    }

    init?(bundle: Bundle = .main) {
        guard let rawURL = bundle.object(forInfoDictionaryKey: "POURSTL_SUPABASE_URL") as? String,
              let url = URL(string: rawURL),
              url.scheme == "https", url.host != nil, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, url.path.isEmpty || url.path == "/",
              let key = bundle.object(forInfoDictionaryKey: "POURSTL_SUPABASE_PUBLISHABLE_KEY") as? String,
              key.hasPrefix("sb_publishable_"), key.count > "sb_publishable_".count else { return nil }
        self.baseURL = url
        self.publishableKey = key
    }
}

struct AccountIdentity: Equatable, Sendable {
    let id: UUID
    let email: String?
    let hasAppleIdentity: Bool
}

struct AccountAuthorization: Sendable {
    let accountID: UUID
    let accessToken: String
}

enum PourAccountError: LocalizedError {
    case unavailable
    case signedOut
    case emailVerificationUnavailable
    case invalidResponse
    case credentialsStorage
    case appleAuthorizationRequired
    case appleRevocationUnavailable
    case deletionUnconfirmed
    case requestFailed(status: Int, code: String?)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "PourSTL accounts are unavailable in this build."
        case .signedOut:
            return "Sign in to your PourSTL account and try again."
        case .emailVerificationUnavailable:
            return "Email verification is unavailable. Try again later or use Sign in with Apple."
        case .invalidResponse:
            return "PourSTL couldn’t confirm the account change. Please try again."
        case .credentialsStorage:
            return "PourSTL couldn’t update the credentials stored on this iPhone."
        case .appleAuthorizationRequired:
            return "Confirm this account with Sign in with Apple to continue."
        case .appleRevocationUnavailable:
            return "PourSTL couldn’t revoke Sign in with Apple access right now."
        case .deletionUnconfirmed:
            return "PourSTL lost its connection before it could confirm that your account was deleted. It will check again when you’re online, or you can try again now."
        case let .requestFailed(status, code):
            switch (status, code) {
            case (_, "invalid_credentials"):
                return "That email or password didn’t match. Check them or reset your password."
            case (_, "email_not_confirmed"):
                return "Confirm the code sent to your email before signing in."
            case (_, "otp_expired"):
                return "This code is invalid or expired. Request a new code and try again."
            case (_, "same_password"):
                return "Choose a password you haven’t already used for this account."
            case (_, "weak_password"):
                return "Choose a stronger password and try again."
            case (429, _):
                return "Too many attempts. Wait a moment and try again."
            default:
                return "PourSTL couldn’t complete the account request. Please try again."
            }
        }
    }

    /// The server answered and did not delete the account.
    fileprivate var refusesDeletion: Bool {
        switch self {
        case .appleAuthorizationRequired, .appleRevocationUnavailable:
            return true
        case .requestFailed(400..<500, _):
            return true
        default:
            return false
        }
    }

    fileprivate var invalidatesRefreshToken: Bool {
        switch self {
        case .requestFailed(401, _),
             .requestFailed(_, "refresh_token_not_found"),
             .requestFailed(_, "refresh_token_already_used"),
             .requestFailed(_, "session_not_found"),
             .requestFailed(_, "user_not_found"),
             .requestFailed(_, "invalid_grant"):
            return true
        default:
            return false
        }
    }
}

@MainActor
@Observable
final class PourAccountStore {
    private(set) var account: AccountIdentity?
    private(set) var isRestoringSession: Bool
    private(set) var deletedAccountID: UUID?
    /// False when the session ended before the server could confirm the deletion.
    private(set) var deletionWasConfirmed = true
    var needsManualAppleRevocation = false
    /// Set when the session ended because PourSTL can no longer use Sign in with Apple.
    var appleAccessEnded = false

    let configuration: PourAccountConfiguration?
    var isConfigured: Bool { configuration != nil }

    @ObservationIgnored private let api: AccountAPI?
    @ObservationIgnored private let storage: (any AccountSessionStorage)?
    @ObservationIgnored private var session: AccountSession?
    @ObservationIgnored private var refreshTask: Task<AccountSession, Error>?
    @ObservationIgnored private var sessionRevision = UUID()
    @ObservationIgnored private var isDeletingAccount = false
    @ObservationIgnored private let localDeletions: PendingAccountDeletions
    @ObservationIgnored private let unconfirmedDeletions: UnconfirmedAccountDeletions

    var pendingLocalDeletionIDs: Set<UUID> { localDeletions.ids }

    convenience init() {
        let configuration = LaunchConfiguration.testsAccountStoreRecovery ? nil : PourAccountConfiguration()
        self.init(configuration: configuration, storage: configuration.map(AccountKeychain.init))
    }

    init(
        configuration: PourAccountConfiguration?, storage: (any AccountSessionStorage)?,
        defaults: UserDefaults = .standard, urlSession: URLSession = URLSession(configuration: .ephemeral)
    ) {
        self.configuration = configuration
        self.api = configuration.map { AccountAPI($0, session: urlSession) }
        self.storage = storage
        self.localDeletions = PendingAccountDeletions(defaults: defaults)
        self.unconfirmedDeletions = UnconfirmedAccountDeletions(defaults: defaults)
        self.isRestoringSession = configuration != nil
        if LaunchConfiguration.testsAccountStoreRecovery {
            account = AccountIdentity(id: UUID(), email: nil, hasAppleIdentity: false)
        }
    }

    func restoreSession() async {
        guard isRestoringSession else { return }
        defer { isRestoringSession = false }

        do {
            guard let stored = try storage?.load() else { return }
            if localDeletions.ids.contains(stored.identity.id) {
                try storage?.remove()
                return
            }
            session = stored
            account = stored.identity
            if stored.expiration.timeIntervalSinceNow <= 60 {
                _ = try await authorizedAccount()
            }
        } catch {
            // A transient network error should leave this session available for a retry.
            // authorizedAccount() clears a session after a definitive invalid-token response.
        }
    }

    func authorizedAccount() async throws -> AccountAuthorization {
        guard let session, let api else { throw PourAccountError.signedOut }
        guard session.expiration.timeIntervalSinceNow <= 60 else { return session.authorization }

        let revision = sessionRevision
        let task: Task<AccountSession, Error>
        if let refreshTask {
            task = refreshTask
        } else {
            task = Task { try await refreshSession(api: api, previous: session, revision: revision) }
            refreshTask = task
        }
        let refreshed = try await task.value
        guard revision == sessionRevision else { throw PourAccountError.signedOut }
        return refreshed.authorization
    }

    private func refreshSession(api: AccountAPI, previous: AccountSession, revision: UUID) async throws -> AccountSession {
        defer {
            if revision == sessionRevision { refreshTask = nil }
        }
        do {
            let refreshed = try await api.refresh(token: previous.refreshToken)
                .signedInWithApple(as: previous.appleUserID)
            guard revision == sessionRevision, refreshed.identity.id == previous.identity.id else {
                throw PourAccountError.signedOut
            }
            try persist(refreshed)
            return refreshed
        } catch {
            if revision == sessionRevision,
               let accountError = error as? PourAccountError, accountError.invalidatesRefreshToken {
                try? storage?.remove()
                clearSession()
            }
            throw error
        }
    }

    func signInWithApple(identityToken: String, nonce: String, appleUserID: String) async throws {
        try await signIn {
            try await $0.signInWithApple(identityToken: identityToken, nonce: nonce)
                .signedInWithApple(as: appleUserID)
        }
    }

    /// Checks what may have changed on the server or with Apple while PourSTL wasn’t in use.
    func checkAccountStatus() async {
        await settleUnconfirmedDeletion()
        await endSessionIfAppleAccessEnded()
    }

    /// Ends a Sign in with Apple session once Apple reports that this iPhone can no longer use it.
    /// Email sessions are never checked, and a failed check leaves the session alone.
    func endSessionIfAppleAccessEnded(
        credentialState: (String) async throws -> ASAuthorizationAppleIDProvider.CredentialState = {
            try await ASAuthorizationAppleIDProvider().credentialState(forUserID: $0)
        }
    ) async {
        // Deleting an account revokes Apple access itself and reports its own result.
        guard !isDeletingAccount, let session, let appleUserID = session.appleUserID,
              unconfirmedDeletions[session.identity.id] == nil else { return }
        let revision = sessionRevision
        guard let state = try? await credentialState(appleUserID),
              state == .revoked || state == .notFound,
              revision == sessionRevision, !isDeletingAccount else { return }
        // If the Keychain refuses, the next launch restores the session and checks it again.
        try? storage?.remove()
        clearSession()
        appleAccessEnded = true
        try? await api?.signOut(token: session.accessToken)
    }

    func signInWithEmail(_ email: String, password: String) async throws {
        try await signIn { try await $0.signInWithEmail(email, password: password) }
    }

    func createEmailAccount(_ email: String, password: String) async throws {
        guard let api else { throw PourAccountError.unavailable }
        try await api.createEmailAccount(email, password: password)
    }

    func resendEmailVerification(_ email: String) async throws {
        guard let api else { throw PourAccountError.unavailable }
        try await api.resendEmailVerification(email)
    }

    func confirmEmailAccount(_ email: String, code: String) async throws {
        try await signIn { try await $0.verifyEmail(email, code: code, type: "signup") }
    }

    func requestEmailRecovery(_ email: String) async throws {
        guard let api else { throw PourAccountError.unavailable }
        try await api.requestEmailRecovery(email)
    }

    func recoverEmailAccount(_ email: String, code: String, newPassword: String) async throws {
        try await signIn { api in
            let recoverySession = try await api.verifyEmail(email, code: code, type: "recovery")
            do {
                try await api.setPassword(newPassword, token: recoverySession.accessToken)
                return recoverySession
            } catch {
                try? await api.signOut(token: recoverySession.accessToken)
                throw error
            }
        }
    }

    func signOut() async throws {
        await settleUnconfirmedDeletion()
        let currentSession = session
        try storage?.remove()
        clearSession()
        // A person can sign out locally even on a dropped connection.
        if let currentSession {
            try? await api?.signOut(token: currentSession.accessToken)
        }
    }

    func deleteAccount(
        appleAuthorizationCode: String? = nil,
        confirmAppleRevocationUnavailable: Bool = false
    ) async throws {
        guard let api else { throw PourAccountError.unavailable }
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        let authorization = try await authorizedAccount()
        let id = authorization.accountID
        // Saved before sending, because the server can finish a deletion whose reply never arrives.
        let earlierRequest = unconfirmedDeletions[id]
        unconfirmedDeletions[id] = .init(date: Date(), needsManualAppleRevocation: confirmAppleRevocationUnavailable)
        do {
            let response = try await api.deleteAccount(
                token: authorization.accessToken,
                appleCode: appleAuthorizationCode,
                confirmAppleRevocationUnavailable: confirmAppleRevocationUnavailable
            )
            guard response.deleted else { throw PourAccountError.invalidResponse }
            recordDeletion(of: id, needsManualAppleRevocation: response.appleRevocation == "manual_required")
        } catch {
            if (try? await api.accountExists(token: authorization.accessToken)) == false {
                recordDeletion(of: id, needsManualAppleRevocation: confirmAppleRevocationUnavailable)
                return
            }
            if (error as? PourAccountError)?.refusesDeletion == true {
                unconfirmedDeletions[id] = earlierRequest
                throw error
            }
            throw PourAccountError.deletionUnconfirmed
        }
    }

    /// Finishes a deletion whose reply was lost, once the server says that the account is gone.
    func settleUnconfirmedDeletion(now: Date = Date()) async {
        guard !isDeletingAccount, let api, let session,
              let request = unconfirmedDeletions[session.identity.id] else { return }
        let revision = sessionRevision
        guard let exists = try? await api.accountExists(token: session.accessToken),
              revision == sessionRevision, !isDeletingAccount else { return }
        if !exists {
            recordDeletion(of: session.identity.id, needsManualAppleRevocation: request.needsManualAppleRevocation)
        } else if now.timeIntervalSince(request.date) > 120 {
            // Every step on the server has timed out by now, so the deletion did not happen.
            unconfirmedDeletions[session.identity.id] = nil
        }
    }

    private func recordDeletion(of id: UUID, confirmed: Bool = true, needsManualAppleRevocation: Bool = false) {
        // Recorded first, so the data is still removed if Keychain cleanup fails.
        localDeletions.enqueue(id)
        unconfirmedDeletions[id] = nil
        deletionWasConfirmed = confirmed
        deletedAccountID = id
        self.needsManualAppleRevocation = needsManualAppleRevocation
        if account?.id == id { clearSession() }
    }

    func finishLocalDeletion(for id: UUID) throws {
        if try storage?.load()?.identity.id == id {
            try storage?.remove()
        }
        localDeletions.remove(id)
    }

    private func signIn(_ operation: (AccountAPI) async throws -> AccountSession) async throws {
        guard let api else { throw PourAccountError.unavailable }
        let revision = sessionRevision
        let newSession = try await operation(api)
        guard revision == sessionRevision, account == nil else {
            try? await api.signOut(token: newSession.accessToken)
            throw PourAccountError.signedOut
        }
        try persist(newSession)
        sessionRevision = UUID()
    }

    private func persist(_ session: AccountSession) throws {
        guard let storage else { throw PourAccountError.unavailable }
        guard !localDeletions.ids.contains(session.identity.id) else { throw PourAccountError.signedOut }
        try storage.save(session)
        self.session = session
        account = session.identity
    }

    private func clearSession() {
        let endedAccountID = account?.id
        refreshTask?.cancel()
        refreshTask = nil
        sessionRevision = UUID()
        session = nil
        account = nil
        // The person asked to delete this account, and it can no longer be checked. Remove its data anyway.
        if let endedAccountID, unconfirmedDeletions[endedAccountID] != nil {
            recordDeletion(of: endedAccountID, confirmed: false)
        }
    }
}

struct PendingAccountDeletions {
    let defaults: UserDefaults
    private static let key = "pourstl.pendingLocalAccountDeletions"
    private static let legacyKey = "pourstl.pendingLocalAccountDeletion"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var ids: Set<UUID> {
        var ids = Set((defaults.stringArray(forKey: Self.key) ?? []).compactMap(UUID.init(uuidString:)))
        if let legacy = defaults.string(forKey: Self.legacyKey), let id = UUID(uuidString: legacy) {
            ids.insert(id)
        }
        return ids
    }

    func enqueue(_ id: UUID) {
        save(ids.union([id]))
    }

    func remove(_ id: UUID) {
        save(ids.subtracting([id]))
    }

    private func save(_ ids: Set<UUID>) {
        defaults.set(ids.map(\.uuidString).sorted(), forKey: Self.key)
        defaults.removeObject(forKey: Self.legacyKey)
    }
}

/// Deletions this iPhone asked for but has not seen confirmed.
struct UnconfirmedAccountDeletions {
    struct Request: Codable {
        let date: Date
        let needsManualAppleRevocation: Bool
    }

    let defaults: UserDefaults
    private static let key = "pourstl.unconfirmedAccountDeletions"

    subscript(id: UUID) -> Request? {
        get { requests[id.uuidString] }
        nonmutating set {
            var requests = requests
            requests[id.uuidString] = newValue
            defaults.set(try? JSONEncoder().encode(requests), forKey: Self.key)
        }
    }

    private var requests: [String: Request] {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Request].self, from: $0) } ?? [:]
    }
}

protocol AccountSessionStorage {
    func load() throws -> AccountSession?
    func save(_ session: AccountSession) throws
    func remove() throws
}

struct AccountSession: Codable, Sendable {
    struct User: Codable, Sendable {
        struct Identity: Codable, Sendable {
            let provider: String
        }

        let id: UUID
        let email: String?
        let identities: [Identity]?
    }

    let accessToken: String
    let refreshToken: String
    let expiration: Date
    let user: User
    /// Apple's identifier for the person. Only set when this session came from Sign in with Apple.
    var appleUserID: String?

    func signedInWithApple(as appleUserID: String?) -> AccountSession {
        var session = self
        session.appleUserID = appleUserID
        return session
    }

    var identity: AccountIdentity {
        AccountIdentity(id: user.id, email: user.email, hasAppleIdentity: user.identities?.contains {
            $0.provider == "apple"
        } ?? false)
    }

    var authorization: AccountAuthorization {
        AccountAuthorization(accountID: user.id, accessToken: accessToken)
    }
}

private struct AccountKeychain: AccountSessionStorage {
    private let query: [String: Any]

    init(_ configuration: PourAccountConfiguration) {
        // Keep beta and production credentials isolated if the configured backend changes.
        let backend = configuration.baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        query = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "bar.pourstl.app.account-session",
            kSecAttrAccount as String: backend,
        ]
    }

    func load() throws -> AccountSession? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data else {
            throw PourAccountError.credentialsStorage
        }
        return try JSONDecoder().decode(AccountSession.self, from: data)
    }

    func save(_ session: AccountSession) throws {
        let data = try JSONEncoder().encode(session)
        let changes = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw PourAccountError.credentialsStorage }

        var request = query
        request[kSecValueData as String] = data
        request[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(request as CFDictionary, nil) == errSecSuccess else {
            throw PourAccountError.credentialsStorage
        }
    }

    func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw PourAccountError.credentialsStorage
        }
    }
}

private struct AccountAPI: Sendable {
    struct DeletionResponse: Decodable {
        let deleted: Bool
        let appleRevocation: String
    }

    private struct SessionResponse: Decodable {
        let accessToken: String
        let refreshToken: String
        let expiresAt: TimeInterval?
        let expiresIn: TimeInterval
        let user: AccountSession.User

        var session: AccountSession {
            AccountSession(
                accessToken: accessToken, refreshToken: refreshToken,
                expiration: expiresAt.map { Date(timeIntervalSince1970: $0) } ?? Date().addingTimeInterval(expiresIn),
                user: user
            )
        }
    }

    private struct SignupResponse: Decodable {
        let accessToken: String?
    }

    /// Supabase Auth sends the HTTP status as `code` and the reason as `error_code`.
    /// PourSTL’s deletion function sends its reason as `code`.
    private struct ErrorResponse: Decodable {
        let reason: String?

        private enum CodingKeys: String, CodingKey {
            case errorCode, code, error
        }

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            reason = [CodingKeys.errorCode, .code, .error].lazy
                .compactMap { try? fields.decode(String.self, forKey: $0) }.first
        }
    }

    private let configuration: PourAccountConfiguration
    private let session: URLSession

    init(_ configuration: PourAccountConfiguration, session: URLSession) {
        self.configuration = configuration
        self.session = session
    }

    func signInWithApple(identityToken: String, nonce: String) async throws -> AccountSession {
        try await exchange("id_token", body: ["provider": "apple", "id_token": identityToken, "nonce": nonce])
    }

    func signInWithEmail(_ email: String, password: String) async throws -> AccountSession {
        try await exchange("password", body: ["email": email, "password": password])
    }

    func createEmailAccount(_ email: String, password: String) async throws {
        let data = try await request("auth/v1/signup", body: ["email": email, "password": password])
        let response = try decode(SignupResponse.self, from: data)
        if let token = response.accessToken {
            try? await signOut(token: token)
            throw PourAccountError.emailVerificationUnavailable
        }
    }

    func resendEmailVerification(_ email: String) async throws {
        _ = try await request("auth/v1/resend", body: ["email": email, "type": "signup"])
    }

    func verifyEmail(_ email: String, code: String, type: String) async throws -> AccountSession {
        let data = try await request("auth/v1/verify", body: ["email": email, "token": code, "type": type])
        return try decode(SessionResponse.self, from: data).session
    }

    func requestEmailRecovery(_ email: String) async throws {
        _ = try await request("auth/v1/recover", body: ["email": email])
    }

    func setPassword(_ password: String, token: String) async throws {
        _ = try await request("auth/v1/user", method: "PUT", token: token, body: ["password": password])
    }

    func refresh(token: String) async throws -> AccountSession {
        try await exchange("refresh_token", body: ["refresh_token": token])
    }

    func signOut(token: String) async throws {
        _ = try await request("auth/v1/logout", token: token, query: [URLQueryItem(name: "scope", value: "local")])
    }

    /// Supabase Auth checks the token first, then the user, then the session.
    func accountExists(token: String) async throws -> Bool {
        do {
            _ = try await request("auth/v1/user", method: "GET", token: token)
            return true
        } catch PourAccountError.requestFailed(_, "user_not_found") {
            return false
        } catch PourAccountError.requestFailed(_, "session_not_found") {
            return true
        }
    }

    func deleteAccount(
        token: String, appleCode: String?, confirmAppleRevocationUnavailable: Bool
    ) async throws -> DeletionResponse {
        var body: [String: String] = [:]
        if let appleCode { body["appleAuthorizationCode"] = appleCode }
        let bypass = confirmAppleRevocationUnavailable ? ["confirmAppleRevocationUnavailable": true] : [:]
        let data = try await request("functions/v1/delete-account", token: token, body: body, switches: bypass)
        return try decode(DeletionResponse.self, from: data)
    }

    private func exchange(_ grant: String, body: [String: String]) async throws -> AccountSession {
        let data = try await request(
            "auth/v1/token", body: body, query: [URLQueryItem(name: "grant_type", value: grant)]
        )
        return try decode(SessionResponse.self, from: data).session
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw PourAccountError.invalidResponse
        }
    }

    private func request(
        _ path: String, method: String = "POST", token: String? = nil,
        body: [String: String] = [:], query: [URLQueryItem] = [], switches: [String: Bool] = [:]
    ) async throws -> Data {
        let endpoint = configuration.baseURL.appending(path: path)
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw PourAccountError.unavailable
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw PourAccountError.unavailable }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue(configuration.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if method != "GET" {
            var json: [String: Any] = body
            for (key, value) in switches { json[key] = value }
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw PourAccountError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let code = (try? decode(ErrorResponse.self, from: data))?.reason
            if path == "functions/v1/delete-account" {
                switch code {
                case "apple_code_required": throw PourAccountError.appleAuthorizationRequired
                case "apple_authorization_invalid", "apple_identity_mismatch", "apple_revocation_failed":
                    throw PourAccountError.appleRevocationUnavailable
                default: break
                }
            }
            throw PourAccountError.requestFailed(status: http.statusCode, code: code)
        }
        return data
    }
}
