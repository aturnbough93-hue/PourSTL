import Foundation
import SwiftData
import XCTest
@testable import PourSTL

/// Two iPhones signed in to one account, with a stand-in for the sync server.
@MainActor
final class BarCloudSyncTests: XCTestCase {
    private var server: FakeSyncServer!

    override func setUp() async throws {
        let server = FakeSyncServer()
        self.server = server
        StubServer.reply = { try server.reply(to: $0) }
    }

    override func tearDown() async throws { StubServer.reply = nil }

    func testLaterSyncsDownloadOnlyWhatChanged() async throws {
        let first = try Phone(server.account)
        let second = try Phone(server.account)
        for number in 1...10 { first.context.insert(InventoryItem(name: "Bottle \(number)")) }
        await first.sync()
        await second.sync()
        XCTAssertEqual(try second.bottles().count, 10)

        // The newest record is always sent again, to show that the server still has it.
        server.rowsSent = 0
        await second.sync()
        XCTAssertEqual(server.rowsSent, 1)

        try first.bottle("Bottle 4").quantity = 2
        await first.sync()
        server.rowsSent = 0
        await second.sync()
        XCTAssertLessThanOrEqual(server.rowsSent, 2)
        XCTAssertEqual(try second.bottle("Bottle 4").quantity, 2)
        XCTAssertEqual(second.cloud.status, .synced)
    }

    func testAChangeMadeDuringAnUploadIsNotMissed() async throws {
        let (first, second) = try await phonesSharingGin()
        first.context.insert(InventoryItem(name: "Rum"))
        // Another phone saves its record after this one looked for changes and before it uploads.
        server.beforeNextWrite = { server in
            try server.save("inventory/rye", payload: ["name": "Rye", "category": "Whiskey", "isInStock": true, "isLowStock": false, "createdAt": 0])
        }
        await first.sync()
        await first.sync()
        await second.sync()
        for phone in [first, second] {
            XCTAssertEqual(try phone.bottles().map(\.name).sorted(), ["Gin", "Rum", "Rye"])
        }
    }

    func testDeletionsArriveInALaterSync() async throws {
        let (first, second) = try await phonesSharingGin()
        first.context.delete(try first.bottle("Gin"))
        await first.sync()
        await second.sync()
        XCTAssertTrue(try second.bottles().isEmpty)
        XCTAssertEqual(second.cloud.status, .synced)
    }

    func testManyRecordsArriveAcrossPages() async throws {
        let first = try Phone(server.account)
        for number in 0..<450 { first.context.insert(ShoppingListItem(name: "Item \(number)")) }
        await first.sync()
        let second = try Phone(server.account)
        await second.sync()
        XCTAssertEqual(try second.context.fetchCount(FetchDescriptor<ShoppingListItem>()), 450)
    }

    func testEditsToDifferentDetailsAreBothKept() async throws {
        let (first, second) = try await phonesSharingGin()
        try second.bottle("Gin").bottleCost = 24
        await second.sync()
        // Made while the first iPhone was offline.
        try first.bottle("Gin").isLowStock = true
        await first.sync()

        XCTAssertEqual(try first.bottle("Gin").bottleCost, 24)
        XCTAssertTrue(try first.bottle("Gin").isLowStock)
        XCTAssertEqual(first.cloud.status, .synced, "Nothing was lost, so there is no conflict to report")
        await second.sync()
        XCTAssertEqual(try second.bottle("Gin").bottleCost, 24)
        XCTAssertTrue(try second.bottle("Gin").isLowStock)
    }

    func testEditsToTheSameDetailKeepTheEarlierSync() async throws {
        let (first, second) = try await phonesSharingGin()
        try second.bottle("Gin").bottleCost = 24
        await second.sync()
        try first.bottle("Gin").bottleCost = 30
        await first.sync()

        XCTAssertEqual(try first.bottle("Gin").bottleCost, 24)
        XCTAssertEqual(first.cloud.status, .syncedWithConflict)
    }

    func testStockDetailsAreNotMixedFromTwoPhones() async throws {
        let (first, second) = try await phonesSharingGin()
        try second.bottle("Gin").quantity = 3
        await second.sync()
        try first.bottle("Gin").isInStock = false
        try first.bottle("Gin").bottleCost = 30
        await first.sync()

        let gin = try first.bottle("Gin")
        XCTAssertTrue(gin.isInStock, "Out of stock with three bottles makes no sense")
        XCTAssertEqual(gin.quantity, 3)
        XCTAssertEqual(gin.bottleCost, 30)
        XCTAssertEqual(first.cloud.status, .syncedWithConflict)
    }

    func testRecipeEditsFromTwoPhonesAreCombined() async throws {
        let first = try Phone(server.account)
        let second = try Phone(server.account)
        let recipe = Recipe(name: "House Sour", instructions: "Shake.", isCustom: true)
        recipe.ingredients = [IngredientLine(name: "Gin", amount: 2, unit: "oz")]
        first.context.insert(recipe)
        await first.sync()
        await second.sync()

        try second.houseSour().instructions = "Shake hard with ice."
        await second.sync()
        try first.houseSour().ingredients.append(IngredientLine(name: "Lemon", amount: 0.75, unit: "oz", position: 1))
        await first.sync()
        await second.sync()

        for phone in [first, second] {
            XCTAssertEqual(try phone.houseSour().instructions, "Shake hard with ice.")
            XCTAssertEqual(try phone.houseSour().sortedIngredients.map(\.name), ["Gin", "Lemon"])
        }
    }

    func testALaterEditSurvivesALostReply() async throws {
        let (first, second) = try await phonesSharingGin()
        try first.bottle("Gin").bottleCost = 24
        server.losesNextReply = true
        await first.sync()
        XCTAssertEqual(first.cloud.status, .failed)

        // The other phone builds on the saved edit before this one learns that it was saved.
        await second.sync()
        try second.bottle("Gin").isLowStock = true
        await second.sync()
        try first.bottle("Gin").bottleCost = 26
        await first.sync()

        XCTAssertEqual(try first.bottle("Gin").bottleCost, 26)
        XCTAssertTrue(try first.bottle("Gin").isLowStock)
        XCTAssertEqual(first.cloud.status, .synced)
    }

    func testANewerEditBringsBackADeletedRecord() async throws {
        let (first, second) = try await phonesSharingGin()
        try second.bottle("Gin").bottleCost = 24
        await second.sync()
        first.context.delete(try first.bottle("Gin"))
        await first.sync()
        XCTAssertEqual(try first.bottle("Gin").bottleCost, 24)
        XCTAssertEqual(first.cloud.status, .syncedWithConflict)
    }

    func testAFullAccountStillAcceptsDeletions() async throws {
        let (phone, _) = try await phonesSharingGin()
        server.isFull = true
        server.writes = 0
        for name in ["Rum", "Rye", "Vodka"] { phone.context.insert(InventoryItem(name: name)) }
        phone.context.delete(try phone.bottle("Gin"))
        await phone.sync()

        XCTAssertEqual(phone.cloud.status, .recordsRejected)
        XCTAssertEqual(try phone.bottles().map(\.name).sorted(), ["Rum", "Rye", "Vodka"], "New records stay on this iPhone")
        XCTAssertTrue(server.rows.values.allSatisfy { $0.payload is NSNull }, "The deletion was saved")
        XCTAssertEqual(server.writes, 2, "One new record is enough to learn that the account is full")
    }

    func testARestoredServerIsNotReportedAsUpToDate() async throws {
        let (first, _) = try await phonesSharingGin()
        let backup = server.rows
        try first.bottle("Gin").quantity = 5
        await first.sync()
        await first.sync()
        XCTAssertEqual(first.cloud.status, .synced)

        server.rows = backup
        await first.sync()
        XCTAssertEqual(first.cloud.status, .failed)
        XCTAssertEqual(try first.bottle("Gin").quantity, 5)
    }

    private func phonesSharingGin() async throws -> (Phone, Phone) {
        let first = try Phone(server.account)
        let second = try Phone(server.account)
        first.context.insert(InventoryItem(name: "Gin"))
        await first.sync()
        await second.sync()
        XCTAssertEqual(try second.bottles().count, 1)
        return (first, second)
    }
}

@MainActor
private final class Phone {
    let cloud = BarCloudSync(
        configuration: StubServer.configuration, defaults: UserDefaults(suiteName: "PourSTLTests.sync")!,
        urlSession: StubServer.session
    )
    let container: ModelContainer
    let account: AccountAuthorization
    var context: ModelContext { container.mainContext }

    init(_ account: AccountAuthorization) throws {
        self.account = account
        let schema = Schema([
            Recipe.self, IngredientLine.self, InventoryItem.self,
            ShoppingListItem.self, Venue.self, BarSyncCheckpoint.self,
        ])
        container = try ModelContainer(
            for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
        )
        cloud.activate(accountID: account.accountID)
    }

    func sync() async { await cloud.synchronize(account: account, container: container, force: true) }
    func bottles() throws -> [InventoryItem] { try context.fetch(FetchDescriptor<InventoryItem>()) }
    func bottle(_ name: String) throws -> InventoryItem { try XCTUnwrap(bottles().first { $0.name == name }) }
    func houseSour() throws -> Recipe {
        try XCTUnwrap(context.fetch(FetchDescriptor<Recipe>()).first { $0.name == "House Sour" })
    }
}

/// Follows supabase/migrations: one change number per account, and a revision check on every write.
private final class FakeSyncServer {
    struct Row {
        var payload: Any
        var revision: Int64
        var change: Int64
    }

    let account = AccountAuthorization(accountID: UUID(), accessToken: "access")
    var rows: [String: Row] = [:]
    var rowsSent = 0
    var writes = 0
    var isFull = false
    var losesNextReply = false
    var beforeNextWrite: ((FakeSyncServer) throws -> Void)?
    private var lastChange: Int64 = 0

    func reply(to request: URLRequest) throws -> (Int, String) {
        let url = try XCTUnwrap(request.url)
        if url.path.hasSuffix("/rpc/pourstl_write_sync_record") { return try write(request) }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { query.first { $0.name == name }?.value }
        let filter = value("change")?.split(separator: ".") ?? []
        let number = filter.last.flatMap { Int64($0) } ?? 0
        let first = filter.first == "gt" ? number + 1 : number
        let limit = value("limit").flatMap(Int.init) ?? .max
        let page = rows.filter { $0.value.change >= first }.sorted { $0.value.change < $1.value.change }.prefix(limit)
        rowsSent += page.count
        return (200, try json(page.map { object($0.key, $0.value) }))
    }

    private func write(_ request: URLRequest) throws -> (Int, String) {
        writes += 1
        let interruption = beforeNextWrite
        beforeNextWrite = nil
        try interruption?(self)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.bodyData) as? [String: Any])
        let collection = try XCTUnwrap(body["p_collection"] as? String)
        let id = try XCTUnwrap(body["p_record_id"] as? String)
        let expected = try XCTUnwrap(body["p_expected_revision"] as? NSNumber).int64Value
        let key = collection + "/" + id
        guard rows[key]?.revision ?? 0 == expected else { return (409, #"{"code":"PT409"}"#) }
        if isFull, expected == 0 { return (413, #"{"code":"PT413"}"#) }
        let row = try save(key, payload: body["p_payload"] ?? NSNull())
        if losesNextReply {
            losesNextReply = false
            throw URLError(.networkConnectionLost)
        }
        return (200, try json(object(key, row)))
    }

    @discardableResult
    func save(_ key: String, payload: Any) throws -> Row {
        lastChange += 1
        let row = Row(payload: payload, revision: (rows[key]?.revision ?? 0) + 1, change: lastChange)
        rows[key] = row
        return row
    }

    private func object(_ key: String, _ row: Row) -> [String: Any] {
        let parts = key.split(separator: "/").map(String.init)
        return [
            "user_id": account.accountID.uuidString.lowercased(), "collection": parts[0], "record_id": parts[1],
            "payload": row.payload, "revision": row.revision, "change": row.change,
        ]
    }

    private func json(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
    }
}

private extension URLRequest {
    /// URLSession hands a request body to a URLProtocol as a stream on iOS.
    var bodyData: Data {
        if let httpBody { return httpBody }
        guard let stream = httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(contentsOf: buffer[..<count])
        }
        return data
    }
}
