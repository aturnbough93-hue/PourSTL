import CryptoKit
import Foundation
import SwiftData

@MainActor
struct BarSyncLocalStore {
    struct Upload {
        let key: BarSyncKey
        let data: Data
        let expectedRevision: Int64
        let checkpoint: BarSyncCheckpoint?
    }

    struct Snapshot {
        let values: [BarSyncKey: BarSyncPayload]
        let checkpoints: [BarSyncKey: BarSyncCheckpoint]
        let favoriteKeys: Set<BarSyncKey>

        func hasLocalChanges(for key: BarSyncKey) throws -> Bool {
            if checkpoints[key]?.pendingUpload != nil { return true }
            let current = try values[key]?.checkpointData()
            return current != checkpoints[key]?.payload
        }

        var hasLocalChanges: Bool {
            get throws {
                let keys = Set(values.keys).union(checkpoints.keys)
                return try keys.contains { key in
                    if key.collection == .favorites, !favoriteKeys.contains(key) { return false }
                    return try hasLocalChanges(for: key)
                }
            }
        }
    }

    let context: ModelContext

    init(_ container: ModelContainer) {
        context = container.mainContext
    }

    func snapshot() throws -> Snapshot {
        try SeedData.seedIfNeeded(in: context)
        let (values, favoriteKeys) = try readValues(inLegacyStore: false)
        let saved = try context.fetch(FetchDescriptor<BarSyncCheckpoint>())
        var checkpoints: [BarSyncKey: BarSyncCheckpoint] = [:]
        for record in saved {
            guard let collection = BarSyncCollection(rawValue: record.collection) else { continue }
            let key = BarSyncKey(collection: collection, id: record.recordID)
            checkpoints[key] = record
        }
        if context.hasChanges { try context.save() }
        return Snapshot(values: values, checkpoints: checkpoints, favoriteKeys: favoriteKeys)
    }

    func hasLegacyValues() throws -> Bool {
        let recipes = FetchDescriptor<Recipe>(predicate: #Predicate { $0.isCustom || $0.isFavorite })
        return try context.fetchCount(recipes) > 0
            || context.fetchCount(FetchDescriptor<InventoryItem>()) > 0
            || context.fetchCount(FetchDescriptor<ShoppingListItem>()) > 0
    }

    func legacyValues() throws -> [BarSyncKey: BarSyncPayload] {
        try readValues(inLegacyStore: true).values
    }

    /// Saves the downloaded changes and lists what to upload. A download is complete when it has every record.
    func planUploads(
        against remote: [BarSyncKey: BarSyncRecord], isComplete: Bool = true
    ) throws -> (uploads: [Upload], resolvedConflict: Bool) {
        let local = try snapshot()
        let keys = Set(local.values.keys).union(local.checkpoints.keys).union(remote.keys)
        var uploads: [Upload] = []
        var resolvedConflict = false

        for key in keys.sorted() {
            // Older catalogs may not know a favorite created by a newer app.
            if key.collection == .favorites, !local.favoriteKeys.contains(key) { continue }
            var checkpoint = local.checkpoints[key]
            var value = local.values[key]
            let revision = checkpoint?.revision ?? 0
            // A record that a partial download leaves out hasn’t changed.
            let serverRevision = remote[key]?.revision ?? (isComplete ? 0 : revision)
            guard serverRevision >= revision else { throw BarSyncError.invalidResponse }

            if let server = remote[key], serverRevision > revision {
                let merged = try BarSyncMerge(checkpoint: checkpoint, collection: key.collection)
                    .combine(local: value, server: server.payload)
                if merged.replacedEdit { resolvedConflict = true }
                checkpoint = try save(server, checkpoint: checkpoint) {
                    if merged.value != value { try apply(merged.value, to: key) }
                }
                value = merged.value
            }

            // Replay the same write after a lost response. The server revision
            // check makes a replay safe even if the first request is still in flight.
            let data = try value?.checkpointData()
            if let pending = checkpoint?.pendingUpload {
                uploads.append(Upload(key: key, data: pending, expectedRevision: revision, checkpoint: checkpoint))
            } else if data != checkpoint?.payload {
                uploads.append(Upload(
                    key: key, data: BarSyncPayload.uploadData(for: data),
                    expectedRevision: checkpoint?.revision ?? 0, checkpoint: checkpoint
                ))
            }
        }
        return (uploads, resolvedConflict)
    }

    func stage(_ upload: Upload) throws -> BarSyncCheckpoint {
        if let checkpoint = upload.checkpoint, checkpoint.pendingUpload == upload.data { return checkpoint }
        let checkpoint = upload.checkpoint ?? BarSyncCheckpoint(key: upload.key, revision: 0, payload: nil)
        // Commit the pending write before sending it so a restart can distinguish
        // a missing local value from a deletion made during the request.
        if context.hasChanges { try context.save() }
        do {
            if upload.checkpoint == nil { context.insert(checkpoint) }
            checkpoint.pendingUpload = upload.data
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return checkpoint
    }

    func discardRejectedUpload(_ checkpoint: BarSyncCheckpoint) throws {
        if context.hasChanges { try context.save() }
        checkpoint.pendingUpload = nil
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Records an accepted upload. The local value stays as it is, so an edit made
    /// while the request was in flight is uploaded in the next synchronization pass.
    func acknowledge(_ record: BarSyncRecord, checkpoint: BarSyncCheckpoint?) throws {
        try save(record, checkpoint: checkpoint) {}
    }

    /// Saves a server revision together with the change that it makes to this iPhone’s records.
    @discardableResult
    private func save(
        _ record: BarSyncRecord, checkpoint: BarSyncCheckpoint?, change: () throws -> Void
    ) throws -> BarSyncCheckpoint {
        let data = try record.payload?.checkpointData()
        let saved = checkpoint ?? BarSyncCheckpoint(key: record.key, revision: 0, payload: nil)
        if context.hasChanges { try context.save() }
        do {
            try change()
            if checkpoint == nil { context.insert(saved) }
            saved.revision = record.revision
            saved.payload = data
            saved.pendingUpload = nil
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return saved
    }

    private func readValues(inLegacyStore: Bool) throws -> (
        values: [BarSyncKey: BarSyncPayload], favoriteKeys: Set<BarSyncKey>
    ) {
        var values: [BarSyncKey: BarSyncPayload] = [:]
        var favoriteKeys: Set<BarSyncKey> = []
        for recipe in try context.fetch(FetchDescriptor<Recipe>()) {
            if recipe.isCustom {
                let id = try syncID(recipe, existing: recipe.remoteID, legacy: inLegacyStore)
                if !inLegacyStore, recipe.remoteID != id { recipe.remoteID = id }
                values[BarSyncKey(collection: .recipes, id: id)] = .recipe(BarSyncRecipe(recipe))
            } else {
                let key = Self.favoriteKey(recipe.name)
                favoriteKeys.insert(key)
                if recipe.isFavorite {
                    values[key] = .favorite(BarSyncFavorite(name: recipe.name))
                }
            }
        }
        for item in try context.fetch(FetchDescriptor<InventoryItem>()) {
            let id = try syncID(item, existing: item.syncID, legacy: inLegacyStore)
            if !inLegacyStore, item.syncID != id { item.syncID = id }
            values[BarSyncKey(collection: .inventory, id: id)] = .inventory(BarSyncInventory(item))
        }
        for item in try context.fetch(FetchDescriptor<ShoppingListItem>()) {
            let id = try syncID(item, existing: item.syncID, legacy: inLegacyStore)
            if !inLegacyStore, item.syncID != id { item.syncID = id }
            values[BarSyncKey(collection: .shopping, id: id)] = .shopping(BarSyncShopping(item))
        }
        return (values, favoriteKeys)
    }

    private func syncID(
        _ model: any PersistentModel,
        existing: String?,
        legacy: Bool
    ) throws -> String {
        if let existing, !existing.isEmpty { return existing }
        if !legacy { return UUID().uuidString.lowercased() }

        // Based on the persisted row identity rather than item contents:
        // identical bottles stay separate and retries upload the same keys.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(model.persistentModelID)
        return "legacy-" + Self.digest(data)
    }

    private static func favoriteKey(_ name: String) -> BarSyncKey {
        let normalized = name.precomposedStringWithCanonicalMapping.lowercased()
        return BarSyncKey(collection: .favorites, id: digest(Data(normalized.utf8)))
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func apply(_ payload: BarSyncPayload?, to key: BarSyncKey) throws {
        let id: String? = key.id
        switch (key.collection, payload) {
        case (.recipes, .recipe(let value)):
            let items = try context.fetch(FetchDescriptor<Recipe>(
                predicate: #Predicate { $0.remoteID == id && $0.isCustom }
            ))
            let recipe = items.first ?? Recipe(isCustom: true)
            if items.isEmpty {
                recipe.remoteID = id
                context.insert(recipe)
            }
            value.apply(to: recipe, context: context)
        case (.recipes, nil):
            let items = try context.fetch(FetchDescriptor<Recipe>(
                predicate: #Predicate { $0.remoteID == id && $0.isCustom }
            ))
            items.forEach { context.delete($0) }
        case (.favorites, let value):
            let classics = try context.fetch(FetchDescriptor<Recipe>(predicate: #Predicate { !$0.isCustom }))
            for recipe in classics where Self.favoriteKey(recipe.name) == key {
                recipe.isFavorite = value != nil
            }
        case (.inventory, .inventory(let value)):
            let items = try context.fetch(FetchDescriptor<InventoryItem>(predicate: #Predicate { $0.syncID == id }))
            let item = items.first ?? InventoryItem()
            if items.isEmpty {
                item.syncID = id
                context.insert(item)
            }
            value.apply(to: item)
        case (.inventory, nil):
            let items = try context.fetch(FetchDescriptor<InventoryItem>(predicate: #Predicate { $0.syncID == id }))
            items.forEach { context.delete($0) }
        case (.shopping, .shopping(let value)):
            let items = try context.fetch(FetchDescriptor<ShoppingListItem>(predicate: #Predicate { $0.syncID == id }))
            let item = items.first ?? ShoppingListItem()
            if items.isEmpty {
                item.syncID = id
                context.insert(item)
            }
            value.apply(to: item)
        case (.shopping, nil):
            let items = try context.fetch(FetchDescriptor<ShoppingListItem>(predicate: #Predicate { $0.syncID == id }))
            items.forEach { context.delete($0) }
        default:
            throw BarSyncError.invalidResponse
        }
    }
}
