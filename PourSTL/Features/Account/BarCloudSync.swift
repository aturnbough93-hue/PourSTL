import Foundation
import Observation
import SwiftData

enum BarSyncError: Error, Equatable {
    case invalidResponse
    case conflict
    case recordRejected
    case serviceUnavailable
}

@MainActor
@Observable
final class BarCloudSync {
    enum Status: Equatable {
        case idle
        case syncing
        case synced
        case syncedWithConflict
        case failed
        case recordsRejected
        case importing
    }

    private(set) var status: Status = .idle

    private let transport: BarSyncTransport?
    private let defaults: UserDefaults
    private var activeAccountID: UUID?
    private var epoch = UUID()
    private var lastPoll: Date?
    private var retryAfter: Date?
    private static let importOwner = "pourstl.legacyImport.owner"
    private static let importCompleted = "pourstl.legacyImport.completed"

    init() {
        transport = PourAccountConfiguration(bundle: .main).map { BarSyncTransport(configuration: $0) }
        defaults = .standard
    }

    func activate(accountID: UUID?) {
        guard activeAccountID != accountID else { return }
        activeAccountID = accountID
        epoch = UUID()
        lastPoll = nil
        retryAfter = nil
        status = .idle
    }

    func reportConnectivityIssue(for accountID: UUID) {
        guard !Task.isCancelled, accountID == activeAccountID, !isBusy else { return }
        status = .failed
    }

    func canImportLegacy(for accountID: UUID) -> Bool {
        guard transport != nil, !defaults.bool(forKey: Self.importCompleted) else { return false }
        guard let savedOwner = defaults.string(forKey: Self.importOwner) else { return true }
        return UUID(uuidString: savedOwner) == accountID
    }

    func synchronize(
        account: AccountAuthorization,
        container: ModelContainer,
        force: Bool = false
    ) async {
        guard let transport, account.accountID == activeAccountID, !isBusy, !Task.isCancelled else { return }
        let run = epoch
        let store = BarSyncLocalStore(container)
        do {
            if !force {
                if let retryAfter, retryAfter > Date() { return }
                if let lastPoll, Date().timeIntervalSince(lastPoll) < 20 {
                    let hasChanges = try store.snapshot().hasLocalChanges
                    if !hasChanges { return }
                }
            }
            status = .syncing
            let records = try await transport.fetchRecords(account: account)
            try checkCurrent(account, run: run)
            let resolvedConflict = try await reconcile(
                records, account: account, run: run, store: store, transport: transport
            )
            try checkCurrent(account, run: run)
            status = resolvedConflict ? .syncedWithConflict : .synced
            lastPoll = Date()
            retryAfter = nil
        } catch {
            handle(error, run: run)
        }
    }

    func importLegacy(
        account: AccountAuthorization,
        from source: ModelContainer,
        to container: ModelContainer,
        legacySettings: AppSettings,
        accountSettings: AppSettings
    ) async {
        guard let transport, account.accountID == activeAccountID, !isBusy, !Task.isCancelled,
              canImportLegacy(for: account.accountID) else { return }
        let run = epoch
        status = .importing
        do {
            let values = try BarSyncLocalStore(source).legacyValues()
            guard !values.isEmpty || legacySettings.hasSavedCosting else {
                status = .idle
                return
            }

            var resolvedConflict = false
            if !values.isEmpty {
                var remote = try await transport.fetchRecords(account: account)
                try checkCurrent(account, run: run)

                for (key, value) in values.sorted(by: { $0.key < $1.key }) where remote[key] == nil {
                    let data = try value.checkpointData()
                    // Hold this account's reservation across an ambiguous upload response.
                    defaults.set(account.accountID.uuidString, forKey: Self.importOwner)
                    let uploaded = try await transport.writeRecord(key, data: data, expectedRevision: 0, account: account)
                    try checkCurrent(account, run: run)
                    remote[key] = uploaded
                }

                resolvedConflict = try await reconcile(
                    remote, account: account, run: run,
                    store: BarSyncLocalStore(container), transport: transport
                )
            }

            try checkCurrent(account, run: run)
            defaults.set(account.accountID.uuidString, forKey: Self.importOwner)
            accountSettings.importLegacyCosting(from: legacySettings)
            defaults.set(true, forKey: Self.importCompleted)
            retryAfter = nil
            if values.isEmpty {
                status = .idle
            } else {
                lastPoll = Date()
                status = resolvedConflict ? .syncedWithConflict : .synced
            }
        } catch {
            handle(error, run: run)
        }
    }

    private var isBusy: Bool { status == .syncing || status == .importing }

    private func checkCurrent(_ account: AccountAuthorization, run: UUID) throws {
        try Task.checkCancellation()
        guard run == epoch, account.accountID == activeAccountID else { throw CancellationError() }
    }

    private func handle(_ error: Error, run: UUID) {
        guard run == epoch else { return }
        if Task.isCancelled || error is CancellationError {
            status = .idle
        } else {
            status = (error as? BarSyncError) == .recordRejected ? .recordsRejected : .failed
            retryAfter = Date().addingTimeInterval(15)
        }
    }

    private func reconcile(
        _ remote: [BarSyncKey: BarSyncRecord],
        account: AccountAuthorization,
        run: UUID,
        store: BarSyncLocalStore,
        transport: BarSyncTransport
    ) async throws -> Bool {
        let plan = try store.planUploads(against: remote)
        var hasConflict = false
        var hasRejection = false
        for write in plan.uploads {
            try checkCurrent(account, run: run)
            let checkpoint = try store.stage(write)
            do {
                let uploaded = try await transport.writeRecord(
                    write.key, data: write.data, expectedRevision: write.expectedRevision, account: account
                )
                try checkCurrent(account, run: run)
                try store.acknowledge(uploaded, replacingLocalValue: false, checkpoint: checkpoint)
            } catch BarSyncError.recordRejected {
                try checkCurrent(account, run: run)
                try store.discardRejectedUpload(checkpoint)
                hasRejection = true
            } catch BarSyncError.conflict {
                hasConflict = true
            }
        }
        if hasRejection { throw BarSyncError.recordRejected }
        if hasConflict { throw BarSyncError.conflict }
        return plan.resolvedConflict
    }
}

private struct BarSyncTransport {
    let configuration: PourAccountConfiguration
    private let pageSize = 200

    func fetchRecords(account: AccountAuthorization) async throws -> [BarSyncKey: BarSyncRecord] {
        var records: [BarSyncKey: BarSyncRecord] = [:]
        var cursor: BarSyncKey?
        while true {
            var query = [
                URLQueryItem(name: "select", value: "user_id,collection,record_id,payload,revision"),
                URLQueryItem(name: "user_id", value: "eq." + account.accountID.uuidString.lowercased()),
                URLQueryItem(name: "order", value: "collection.asc,record_id.asc"),
                URLQueryItem(name: "limit", value: String(pageSize)),
            ]
            if let cursor {
                let collection = cursor.collection.rawValue
                query.append(URLQueryItem(
                    name: "or", value: "(collection.gt.\(collection),and(collection.eq.\(collection),record_id.gt.\(cursor.id)))"
                ))
            }
            let url = configuration.baseURL.appendingPathComponent("rest/v1/pourstl_sync_records")
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                throw BarSyncError.invalidResponse
            }
            components.queryItems = query
            guard let pageURL = components.url else { throw BarSyncError.invalidResponse }
            let data = try await send(request(url: pageURL, account: account))
            let page = try JSONDecoder().decode([BarSyncRecord].self, from: data)
            for record in page {
                guard Self.isValid(record, for: account) else { throw BarSyncError.invalidResponse }
                records[record.key] = record
            }
            if page.count < pageSize { return records }
            guard let last = page.last?.key, last != cursor else { throw BarSyncError.invalidResponse }
            cursor = last
        }
    }

    func writeRecord(
        _ key: BarSyncKey, data: Data, expectedRevision: Int64, account: AccountAuthorization
    ) async throws -> BarSyncRecord {
        let url = configuration.baseURL.appendingPathComponent("rest/v1/rpc/pourstl_write_sync_record")
        var request = request(url: url, account: account)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "p_collection": key.collection.rawValue,
            "p_record_id": key.id,
            "p_payload": JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed),
            "p_expected_revision": expectedRevision,
        ])
        let response = try await send(request)
        let record = try JSONDecoder().decode(BarSyncRecord.self, from: response)
        guard record.key == key, record.revision > expectedRevision, Self.isValid(record, for: account) else {
            throw BarSyncError.invalidResponse
        }
        return record
    }

    private static func isValid(_ record: BarSyncRecord, for account: AccountAuthorization) -> Bool {
        record.ownerID == account.accountID && record.revision > 0
            && record.key.id.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil
    }

    private func request(url: URL, account: AccountAuthorization) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.setValue(configuration.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(account.accessToken)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw BarSyncError.invalidResponse }
        if status == 409 { throw BarSyncError.conflict }
        if request.httpMethod == "POST", status == 400 || status == 413 { throw BarSyncError.recordRejected }
        guard (200...299).contains(status) else { throw BarSyncError.serviceUnavailable }
        return data
    }
}
