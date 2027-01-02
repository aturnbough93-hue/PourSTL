import Foundation
import Observation
import SwiftData

enum BarSyncError: Error, Equatable {
    case invalidResponse
    case conflict
    case recordRejected
    case accountFull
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
    /// The newest change this iPhone has read. Later downloads start there.
    private var newestChange: BarSyncRecord?
    private static let importOwner = "pourstl.legacyImport.owner"
    private static let importCompleted = "pourstl.legacyImport.completed"

    convenience init() {
        self.init(configuration: PourAccountConfiguration(bundle: .main), defaults: .standard, urlSession: .shared)
    }

    init(configuration: PourAccountConfiguration?, defaults: UserDefaults, urlSession: URLSession) {
        transport = configuration.map { BarSyncTransport(configuration: $0, session: urlSession) }
        self.defaults = defaults
    }

    func activate(accountID: UUID?) {
        guard activeAccountID != accountID else { return }
        activeAccountID = accountID
        epoch = UUID()
        lastPoll = nil
        retryAfter = nil
        newestChange = nil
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
            let changes = try await downloadChanges(account: account, transport: transport)
            try checkCurrent(account, run: run)
            let resolvedConflict = try await reconcile(
                changes, account: account, run: run, store: store, transport: transport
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
                var remote = try await transport.fetchRecords(from: 0, account: account)
                try checkCurrent(account, run: run)

                for (key, value) in values.sorted(by: { $0.key < $1.key }) where remote.records[key] == nil {
                    let data = try value.checkpointData()
                    // Hold this account's reservation across an ambiguous upload response.
                    defaults.set(account.accountID.uuidString, forKey: Self.importOwner)
                    let uploaded = try await transport.writeRecord(key, data: data, expectedRevision: 0, account: account)
                    try checkCurrent(account, run: run)
                    remote.records[key] = uploaded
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
            let error = error as? BarSyncError
            status = error == .recordRejected || error == .accountFull ? .recordsRejected : .failed
            retryAfter = Date().addingTimeInterval(15)
        }
    }

    /// Reads everything after a launch or an account switch, then only what changed.
    private func downloadChanges(
        account: AccountAuthorization, transport: BarSyncTransport
    ) async throws -> BarSyncDownload {
        if let newestChange {
            let download = try await transport.fetchRecords(from: newestChange.change, account: account)
            // The server never drops a record, even a deleted one. If this one is missing, the
            // server was reset or restored from a backup, so its other records can differ too.
            if let current = download.records[newestChange.key], current.revision >= newestChange.revision {
                return download
            }
        }
        return try await transport.fetchRecords(from: 0, account: account)
    }

    private func reconcile(
        _ remote: BarSyncDownload,
        account: AccountAuthorization,
        run: UUID,
        store: BarSyncLocalStore,
        transport: BarSyncTransport
    ) async throws -> Bool {
        let plan = try store.planUploads(against: remote.records, isComplete: remote.isComplete)
        // Every downloaded change is saved now, whatever happens to the uploads.
        newestChange = remote.newest ?? newestChange
        var hasConflict = false
        var hasRejection = false
        var isFull = false
        for write in plan.uploads {
            // Offering more new records to a full account is no use, but edits and deletions can still fit.
            if isFull, write.expectedRevision == 0 { continue }
            try checkCurrent(account, run: run)
            let checkpoint = try store.stage(write)
            do {
                let uploaded = try await transport.writeRecord(
                    write.key, data: write.data, expectedRevision: write.expectedRevision, account: account
                )
                try checkCurrent(account, run: run)
                try store.acknowledge(uploaded, checkpoint: checkpoint)
            } catch let error as BarSyncError where error == .recordRejected || error == .accountFull {
                try checkCurrent(account, run: run)
                try store.discardRejectedUpload(checkpoint)
                hasRejection = true
                if error == .accountFull { isFull = true }
            } catch BarSyncError.conflict {
                hasConflict = true
            }
        }
        if hasRejection { throw BarSyncError.recordRejected }
        if hasConflict { throw BarSyncError.conflict }
        return plan.resolvedConflict
    }
}

private struct BarSyncDownload {
    var records: [BarSyncKey: BarSyncRecord] = [:]
    /// The last record read. It doesn’t include this iPhone’s own uploads since, because another
    /// device may have saved a change between the two.
    var newest: BarSyncRecord?
    let isComplete: Bool
}

private struct BarSyncTransport {
    let configuration: PourAccountConfiguration
    let session: URLSession
    private let pageSize = 200

    /// Reads an account’s records from one change number on, in the order that they last changed.
    /// A record that changes while the pages are read moves to a later page, so none are missed.
    func fetchRecords(from change: Int64, account: AccountAuthorization) async throws -> BarSyncDownload {
        var download = BarSyncDownload(isComplete: change == 0)
        let url = configuration.baseURL.appendingPathComponent("rest/v1/pourstl_sync_records")
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw BarSyncError.invalidResponse
        }
        while true {
            let start = download.newest.map { "gt.\($0.change)" } ?? "gte.\(change)"
            components.queryItems = [
                URLQueryItem(name: "select", value: "user_id,collection,record_id,payload,revision,change"),
                URLQueryItem(name: "user_id", value: "eq." + account.accountID.uuidString.lowercased()),
                URLQueryItem(name: "change", value: start),
                URLQueryItem(name: "order", value: "change.asc"),
                URLQueryItem(name: "limit", value: String(pageSize)),
            ]
            guard let pageURL = components.url else { throw BarSyncError.invalidResponse }
            let data = try await send(request(url: pageURL, account: account))
            let page = try JSONDecoder().decode([BarSyncRecord].self, from: data)
            for record in page {
                guard Self.isValid(record, for: account),
                      record.change > download.newest?.change ?? (change - 1) else { throw BarSyncError.invalidResponse }
                download.records[record.key] = record
                download.newest = record
            }
            if page.count < pageSize { return download }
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
        let (data, response) = try await session.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw BarSyncError.invalidResponse }
        if status == 409 { throw BarSyncError.conflict }
        if status == 413 { throw BarSyncError.accountFull }
        if request.httpMethod == "POST", status == 400 { throw BarSyncError.recordRejected }
        guard (200...299).contains(status) else { throw BarSyncError.serviceUnavailable }
        return data
    }
}
