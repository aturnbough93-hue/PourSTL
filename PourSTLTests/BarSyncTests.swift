import AuthenticationServices
import Foundation
import SwiftData
import XCTest
@testable import PourSTL

@MainActor
final class BarSyncTests: XCTestCase {
    func testImportKeysStayStableForSeparateRowsAndDoNotChangeLegacyStore() throws {
        let legacy = try makeStore()
        let first = InventoryItem(name: "London Dry Gin")
        let second = InventoryItem(name: "London Dry Gin")
        legacy.mainContext.insert(first)
        legacy.mainContext.insert(second)
        try legacy.mainContext.save()

        let store = BarSyncLocalStore(legacy)
        let initial = try store.legacyValues()
        let retry = try store.legacyValues()

        XCTAssertTrue(try store.hasLegacyValues())
        XCTAssertEqual(initial, retry)
        XCTAssertEqual(initial.count, 2)
        XCTAssertTrue(initial.keys.allSatisfy { $0.id.hasPrefix("legacy-") })
        XCTAssertNil(first.syncID)
        XCTAssertNil(second.syncID)
        XCTAssertFalse(legacy.mainContext.hasChanges)
    }

    func testRemoteTombstoneRemovesLocalRecordAndPersistsRevision() throws {
        let container = try makeStore()
        let store = BarSyncLocalStore(container)
        let key = BarSyncKey(collection: .shopping, id: "shopping-record")
        let item = ShoppingListItem(name: "Lime")
        item.syncID = key.id
        container.mainContext.insert(item)
        try container.mainContext.save()
        let remote = try decodeShoppingRecord(id: key.id, revision: 2, payload: nil)

        XCTAssertTrue(try store.planUploads(against: [key: remote]).uploads.isEmpty)
        let snapshot = try store.snapshot()

        XCTAssertNil(snapshot.values[key])
        XCTAssertEqual(snapshot.checkpoints[key]?.revision, 2)
        XCTAssertFalse(try snapshot.hasLocalChanges(for: key))
    }

    func testAcknowledgingOlderUploadPreservesLocalEdit() throws {
        let container = try makeStore()
        let store = BarSyncLocalStore(container)
        let key = BarSyncKey(collection: .shopping, id: "shopping-record")
        let item = ShoppingListItem(name: "Lime")
        item.syncID = key.id
        container.mainContext.insert(item)
        try container.mainContext.save()
        let sent = BarSyncShopping(item)
        let response = try decodeShoppingRecord(id: key.id, revision: 1, payload: sent)
        item.isPurchased = true

        try store.acknowledge(response, checkpoint: nil)
        let snapshot = try store.snapshot()
        guard let value = snapshot.values[key], case .shopping(let current) = value else {
            return XCTFail("Expected the local shopping item")
        }

        XCTAssertTrue(current.isPurchased)
        XCTAssertEqual(snapshot.checkpoints[key]?.revision, 1)
        XCTAssertTrue(try snapshot.hasLocalChanges(for: key))
    }

    func testNewerServerTombstoneWinsOverAnOfflineEdit() throws {
        let container = try makeStore()
        let store = BarSyncLocalStore(container)
        let key = BarSyncKey(collection: .shopping, id: "shopping-record")
        let item = ShoppingListItem(name: "Lime")
        item.syncID = key.id
        container.mainContext.insert(item)
        let original = try decodeShoppingRecord(id: key.id, revision: 1, payload: BarSyncShopping(item))
        try store.acknowledge(original, checkpoint: nil)
        item.isPurchased = true

        let deletion = try decodeShoppingRecord(id: key.id, revision: 2, payload: nil)
        let plan = try store.planUploads(against: [key: deletion])
        XCTAssertTrue(plan.uploads.isEmpty)
        XCTAssertTrue(plan.resolvedConflict)
        let snapshot = try store.snapshot()
        XCTAssertNil(snapshot.values[key])
        XCTAssertEqual(snapshot.checkpoints[key]?.revision, 2)
    }

    func testDeletionAfterUnacknowledgedInsertSurvivesReopen() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Bar.store")
        let key = BarSyncKey(collection: .shopping, id: "shopping-record")
        let uploaded: BarSyncShopping
        do {
            let container = try makeStore(url: url)
            let store = BarSyncLocalStore(container)
            let item = ShoppingListItem(name: "Lime")
            item.syncID = key.id
            container.mainContext.insert(item)
            uploaded = BarSyncShopping(item)
            let creation = try XCTUnwrap(store.planUploads(against: [:]).uploads.first)
            _ = try store.stage(creation)
            container.mainContext.delete(item)
            try container.mainContext.save()
        }

        let reopened = BarSyncLocalStore(try makeStore(url: url))
        let receipt = try decodeShoppingRecord(id: key.id, revision: 1, payload: uploaded)
        let plan = try reopened.planUploads(against: [key: receipt])
        let deletion = try XCTUnwrap(plan.uploads.first)
        XCTAssertEqual(deletion.key, key)
        XCTAssertEqual(deletion.expectedRevision, 1)
        XCTAssertEqual(deletion.data, Data("null".utf8))
        XCTAssertNil(try reopened.snapshot().values[key])
    }

    func testAMergeCoversEveryDetailOfARecord() {
        XCTAssertEqual(BarSyncRecipe.details.joined().count, Mirror(reflecting: BarSyncRecipe(Recipe())).children.count)
        XCTAssertEqual(BarSyncInventory.details.joined().count, Mirror(reflecting: BarSyncInventory(InventoryItem())).children.count)
        XCTAssertEqual(BarSyncShopping.details.joined().count, Mirror(reflecting: BarSyncShopping(ShoppingListItem())).children.count)
    }

    func testLegacyCostingPreservesAccountOverridesAndImportsSavedTarget() throws {
        let legacySuite = "PourSTLTests.\(UUID().uuidString)"
        let accountSuite = "PourSTLTests.\(UUID().uuidString)"
        let legacyDefaults = try XCTUnwrap(UserDefaults(suiteName: legacySuite))
        let accountDefaults = try XCTUnwrap(UserDefaults(suiteName: accountSuite))
        defer {
            legacyDefaults.removePersistentDomain(forName: legacySuite)
            accountDefaults.removePersistentDomain(forName: accountSuite)
        }
        let legacy = AppSettings(defaults: legacyDefaults)
        legacy.ingredientPrices = [
            "gin": IngredientPackagePrice(price: 18, yield: 750),
            "vermouth": IngredientPackagePrice(price: 14, yield: 750),
        ]
        legacy.targetPourCostPercent = 32
        let account = AppSettings(defaults: accountDefaults)
        account.ingredientPrices = ["gin": IngredientPackagePrice(price: 20, yield: 750)]

        XCTAssertTrue(legacy.hasSavedCosting)
        account.importLegacyCosting(from: legacy)
        let restored = AppSettings(defaults: accountDefaults)
        XCTAssertEqual(restored.ingredientPrices["gin"]?.price, 20)
        XCTAssertEqual(restored.ingredientPrices["vermouth"]?.price, 14)
        XCTAssertEqual(restored.targetPourCostPercent, 32)
        restored.targetPourCostPercent = 27
        restored.importLegacyCosting(from: legacy)
        XCTAssertEqual(restored.targetPourCostPercent, 27)
    }

    func testLocalDeletionQueueKeepsEarlierAccountsAndMigratesSinglePendingID() throws {
        let suite = "PourSTLTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = UUID()
        let second = UUID()
        defaults.set(first.uuidString, forKey: "pourstl.pendingLocalAccountDeletion")
        let queue = PendingAccountDeletions(defaults: defaults)
        queue.enqueue(second)
        XCTAssertEqual(queue.ids, [first, second])

        queue.remove(second)
        XCTAssertEqual(PendingAccountDeletions(defaults: defaults).ids, [first])
        queue.remove(first)
        XCTAssertTrue(queue.ids.isEmpty)
    }

    func testWithdrawnAppleAccessEndsTheSession() async throws {
        for state in [ASAuthorizationAppleIDProvider.CredentialState.revoked, .notFound] {
            let storage = MemorySessionStorage(makeSession(appleUserID: "apple-user"))
            let store = try await restoredStore(storage)
            var checked: [String] = []
            await store.endSessionIfAppleAccessEnded { checked.append($0); return state }
            XCTAssertEqual(checked, ["apple-user"])
            XCTAssertNil(store.account)
            XCTAssertNil(storage.session, "A relaunch must not restore the ended session")
            XCTAssertTrue(store.appleAccessEnded)
        }
    }

    func testCurrentAppleAccessKeepsTheSession() async throws {
        for state in [ASAuthorizationAppleIDProvider.CredentialState.authorized, .transferred] {
            let store = try await restoredStore(MemorySessionStorage(makeSession(appleUserID: "apple-user")))
            await store.endSessionIfAppleAccessEnded { _ in state }
            XCTAssertNotNil(store.account)
            XCTAssertFalse(store.appleAccessEnded)
        }
    }

    func testFailedAppleAccessCheckKeepsTheSession() async throws {
        let store = try await restoredStore(MemorySessionStorage(makeSession(appleUserID: "apple-user")))
        await store.endSessionIfAppleAccessEnded { _ in throw URLError(.notConnectedToInternet) }
        XCTAssertNotNil(store.account)
        XCTAssertFalse(store.appleAccessEnded)
    }

    func testEmailSessionsAreNotCheckedWithApple() async throws {
        let store = try await restoredStore(MemorySessionStorage(makeSession(appleUserID: nil)))
        await store.endSessionIfAppleAccessEnded { _ in
            XCTFail("An email session has no Apple user to check")
            return .revoked
        }
        XCTAssertNotNil(store.account)
    }

    func testLateAppleAccessResultDoesNotAffectANewerSession() async throws {
        let store = try await restoredStore(MemorySessionStorage(makeSession(appleUserID: "apple-user")))
        await store.endSessionIfAppleAccessEnded { _ in
            try await store.signOut()
            return .revoked
        }
        XCTAssertNil(store.account)
        XCTAssertFalse(store.appleAccessEnded, "The person already signed out themselves")
    }

    func testFailedCredentialRemovalStillEndsTheSession() async throws {
        let storage = MemorySessionStorage(makeSession(appleUserID: "apple-user"))
        storage.failsToRemove = true
        let store = try await restoredStore(storage)
        await store.endSessionIfAppleAccessEnded { _ in .revoked }
        XCTAssertNil(store.account)
        XCTAssertTrue(store.appleAccessEnded)
    }

    func testRefreshedSessionKeepsItsAppleUser() {
        let previous = makeSession(appleUserID: "apple-user")
        XCTAssertEqual(makeSession(appleUserID: nil).signedInWithApple(as: previous.appleUserID).appleUserID, "apple-user")
    }

    func testSessionsSavedBeforeAppleChecksStillOpen() throws {
        var saved = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(makeSession(appleUserID: "apple-user"))) as? [String: Any]
        )
        saved["appleUserID"] = nil
        let decoded = try JSONDecoder().decode(AccountSession.self, from: JSONSerialization.data(withJSONObject: saved))
        XCTAssertEqual(decoded.accessToken, "access")
        XCTAssertNil(decoded.appleUserID)
    }

    private func makeSession(appleUserID: String?) -> AccountSession {
        AccountSession(
            accessToken: "access", refreshToken: "refresh", expiration: Date().addingTimeInterval(3600),
            user: .init(id: UUID(), email: nil, identities: nil), appleUserID: appleUserID
        )
    }

    private func restoredStore(_ storage: MemorySessionStorage) async throws -> PourAccountStore {
        // The reserved .invalid domain never resolves, so these tests cannot reach a server.
        let configuration = PourAccountConfiguration(
            baseURL: try XCTUnwrap(URL(string: "https://accounts.invalid")), publishableKey: "sb_publishable_test"
        )
        let store = PourAccountStore(configuration: configuration, storage: storage)
        await store.restoreSession()
        XCTAssertNotNil(store.account)
        return store
    }

    private func makeStore(url: URL? = nil) throws -> ModelContainer {
        let schema = Schema([
            Recipe.self, IngredientLine.self, InventoryItem.self,
            ShoppingListItem.self, Venue.self, BarSyncCheckpoint.self,
        ])
        let configuration: ModelConfiguration
        if let url {
            configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func decodeShoppingRecord(id: String, revision: Int64, payload: BarSyncShopping?) throws -> BarSyncRecord {
        let payloadObject: Any
        if let payload {
            payloadObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(payload))
        } else {
            payloadObject = NSNull()
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "collection": "shopping",
            "record_id": id,
            "revision": revision,
            "change": revision,
            "user_id": UUID().uuidString,
            "payload": payloadObject,
        ])
        return try JSONDecoder().decode(BarSyncRecord.self, from: data)
    }
}

final class MemorySessionStorage: AccountSessionStorage {
    var session: AccountSession?
    var failsToRemove = false

    init(_ session: AccountSession?) { self.session = session }

    func load() throws -> AccountSession? { session }
    func save(_ session: AccountSession) throws { self.session = session }
    func remove() throws {
        if failsToRemove { throw PourAccountError.credentialsStorage }
        session = nil
    }
}
