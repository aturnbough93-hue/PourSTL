import AuthenticationServices
import Foundation
import XCTest
@testable import PourSTL

/// What the app does with the account server's answers, including the ones that never arrive.
@MainActor
final class AccountServerTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite = ""

    override func setUp() async throws {
        suite = "PourSTLTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        StubServer.reply = nil
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        StubServer.reply = nil
    }

    func testConfirmedDeletionRemovesTheAccount() async throws {
        let session = makeSession()
        let store = await openStore(session)
        StubServer.reply = { _ in (200, #"{"deleted":true,"appleRevocation":"not_applicable"}"#) }

        try await store.deleteAccount()

        XCTAssertNil(store.account)
        XCTAssertEqual(store.pendingLocalDeletionIDs, [session.identity.id])
        XCTAssertTrue(store.deletionWasConfirmed)
    }

    func testLostReplyIsConfirmedWithTheServer() async throws {
        let session = makeSession()
        let store = await openStore(session)
        StubServer.reply = { request in
            if request.isDeletion { throw URLError(.networkConnectionLost) }
            return Self.accountIsGone
        }

        try await store.deleteAccount()

        XCTAssertNil(store.account)
        XCTAssertEqual(store.deletedAccountID, session.identity.id)
        XCTAssertEqual(store.pendingLocalDeletionIDs, [session.identity.id])
        XCTAssertTrue(store.deletionWasConfirmed)
    }

    func testLostReplyIsSettledOnceTheConnectionReturns() async throws {
        let session = makeSession()
        let storage = MemorySessionStorage(session)
        let store = await openStore(session, storage: storage)
        StubServer.reply = { _ in throw URLError(.notConnectedToInternet) }
        await assertUnconfirmed(store)
        XCTAssertNotNil(store.account, "Nothing is known yet, so the account stays")
        XCTAssertTrue(store.pendingLocalDeletionIDs.isEmpty)

        // The app is reopened later, now online.
        StubServer.reply = { _ in Self.accountIsGone }
        let reopened = await openStore(session, storage: storage)
        await reopened.settleUnconfirmedDeletion()

        XCTAssertNil(reopened.account)
        XCTAssertEqual(reopened.pendingLocalDeletionIDs, [session.identity.id])
        XCTAssertTrue(reopened.deletionWasConfirmed)
    }

    func testAccountThatStillExistsIsKept() async throws {
        let session = makeSession()
        let store = await openStore(session)
        StubServer.reply = { request in
            if request.isDeletion { throw URLError(.timedOut) }
            return (200, "{}")
        }
        await assertUnconfirmed(store)

        // The server may still be working on it, so an early answer settles nothing.
        await store.settleUnconfirmedDeletion()
        XCTAssertNotNil(store.account)
        await store.settleUnconfirmedDeletion(now: Date().addingTimeInterval(600))
        XCTAssertNotNil(store.account)

        // The deletion did not happen, so signing out keeps this iPhone's copy as usual.
        try await store.signOut()
        XCTAssertTrue(store.pendingLocalDeletionIDs.isEmpty)
    }

    func testRefusedDeletionLeavesNothingToSettle() async throws {
        let store = await openStore(makeSession())
        StubServer.reply = { request in
            request.isDeletion ? (400, #"{"code":"apple_code_required"}"#) : (200, "{}")
        }
        do {
            try await store.deleteAccount()
            XCTFail("Expected the server to ask for Apple authorization")
        } catch PourAccountError.appleAuthorizationRequired {}

        try await store.signOut()
        XCTAssertTrue(store.pendingLocalDeletionIDs.isEmpty)
    }

    func testDataIsRemovedWhenTheSessionEndsBeforeAnAnswer() async throws {
        let session = makeSession()
        let store = await openStore(session)
        StubServer.reply = { _ in throw URLError(.notConnectedToInternet) }
        await assertUnconfirmed(store)

        // A day later the saved sign-in has expired and the server no longer accepts it.
        StubServer.reply = { _ in Self.authError(400, "refresh_token_not_found") }
        let expired = makeSession(id: session.identity.id, expiresIn: -86_400)
        let reopened = await openStore(expired)

        XCTAssertNil(reopened.account)
        XCTAssertEqual(reopened.pendingLocalDeletionIDs, [session.identity.id])
        XCTAssertFalse(reopened.deletionWasConfirmed, "Nobody confirmed this deletion")
    }

    func testAppleRevocationByTheDeletionIsNotReportedAsASignOut() async throws {
        let store = await openStore(makeSession(appleUserID: "apple-user"))
        StubServer.reply = { _ in throw URLError(.notConnectedToInternet) }
        await assertUnconfirmed(store)

        // The deletion revoked Apple access before the connection dropped.
        await store.endSessionIfAppleAccessEnded { _ in .revoked }
        XCTAssertFalse(store.appleAccessEnded, "Signing in again would create a new account")
    }

    func testManualAppleRevocationIsStillExplainedAfterALostReply() async throws {
        let store = await openStore(makeSession(appleUserID: "apple-user"))
        StubServer.reply = { _ in throw URLError(.notConnectedToInternet) }
        await assertUnconfirmed(store, confirmAppleRevocationUnavailable: true)

        StubServer.reply = { _ in Self.accountIsGone }
        await store.settleUnconfirmedDeletion()
        XCTAssertNil(store.account)
        XCTAssertTrue(store.needsManualAppleRevocation)
    }

    func testSignInProblemsKeepTheirReason() async throws {
        for (status, reason, advice) in [
            (400, "invalid_credentials", "password didn’t match"),
            (400, "email_not_confirmed", "Confirm the code"),
            (403, "otp_expired", "expired"),
            (422, "weak_password", "stronger password"),
        ] {
            let store = PourAccountStore(
                configuration: StubServer.configuration, storage: MemorySessionStorage(nil),
                defaults: defaults, urlSession: StubServer.session
            )
            StubServer.reply = { _ in Self.authError(status, reason) }
            do {
                try await store.signInWithEmail("person@example.com", password: "password")
                XCTFail("Expected \(reason)")
            } catch let error as PourAccountError {
                XCTAssertTrue(error.localizedDescription.contains(advice), "\(reason): \(error.localizedDescription)")
            }
        }
    }

    func testARefusedRefreshTokenEndsTheSession() async throws {
        StubServer.reply = { _ in Self.authError(400, "refresh_token_not_found") }
        let storage = MemorySessionStorage(makeSession(expiresIn: -60))
        let store = await openStore(try XCTUnwrap(storage.session), storage: storage)
        XCTAssertNil(store.account)
        XCTAssertNil(storage.session)
        XCTAssertTrue(store.pendingLocalDeletionIDs.isEmpty, "Only a requested deletion removes this iPhone's data")
    }

    /// Supabase Auth's error format: `code` is the HTTP status and `error_code` is the reason.
    nonisolated private static func authError(_ status: Int, _ reason: String) -> (Int, String) {
        (status, #"{"code":\#(status),"error_code":"\#(reason)","msg":"Details for developers"}"#)
    }

    nonisolated private static let accountIsGone = authError(403, "user_not_found")

    private func assertUnconfirmed(_ store: PourAccountStore, confirmAppleRevocationUnavailable: Bool = false) async {
        do {
            try await store.deleteAccount(confirmAppleRevocationUnavailable: confirmAppleRevocationUnavailable)
            XCTFail("Expected an unconfirmed deletion")
        } catch PourAccountError.deletionUnconfirmed {
        } catch {
            XCTFail("Expected an unconfirmed deletion, got \(error)")
        }
    }

    private func openStore(_ session: AccountSession, storage: MemorySessionStorage? = nil) async -> PourAccountStore {
        let store = PourAccountStore(
            configuration: StubServer.configuration, storage: storage ?? MemorySessionStorage(session),
            defaults: defaults, urlSession: StubServer.session
        )
        await store.restoreSession()
        return store
    }

    private func makeSession(
        id: UUID = UUID(), expiresIn: TimeInterval = 3600, appleUserID: String? = nil
    ) -> AccountSession {
        AccountSession(
            accessToken: "access", refreshToken: "refresh", expiration: Date().addingTimeInterval(expiresIn),
            user: .init(id: id, email: nil, identities: nil), appleUserID: appleUserID
        )
    }
}

private extension URLRequest {
    var isDeletion: Bool { url?.path.hasSuffix("/delete-account") == true }
}

/// Answers the app's requests inside the test, so nothing reaches a real server.
final class StubServer: URLProtocol {
    nonisolated(unsafe) static var reply: ((URLRequest) throws -> (Int, String))?

    static let configuration = PourAccountConfiguration(
        baseURL: URL(string: "https://accounts.invalid")!, publishableKey: "sb_publishable_test"
    )
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        return URLSession(configuration: configuration)
    }()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        do {
            guard let reply = Self.reply, let url = request.url else { throw URLError(.unsupportedURL) }
            // iOS refuses to send a GET request that has a body.
            if request.httpMethod == "GET", request.httpBody != nil || request.httpBodyStream != nil {
                throw URLError(.dataLengthExceedsMaximum)
            }
            let (status, body) = try reply(request)
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
}
