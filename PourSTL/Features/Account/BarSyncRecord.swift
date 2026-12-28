import Foundation
import SwiftData

enum BarSyncCollection: String, Codable, CaseIterable {
    case recipes, favorites, inventory, shopping
}

struct BarSyncKey: Hashable, Comparable {
    let collection: BarSyncCollection
    let id: String

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.collection.rawValue, lhs.id) < (rhs.collection.rawValue, rhs.id)
    }
}

/// Tracks the last known server value in the same store as the user-visible
/// records. Applying a download and updating its checkpoint are one save.
@Model
final class BarSyncCheckpoint {
    var collection: String
    var recordID: String
    var revision: Int64
    var payload: Data?
    var pendingUpload: Data?

    init(key: BarSyncKey, revision: Int64, payload: Data?) {
        collection = key.collection.rawValue
        recordID = key.id
        self.revision = revision
        self.payload = payload
    }
}

struct BarSyncRecord: Decodable {
    let key: BarSyncKey
    let ownerID: UUID
    let revision: Int64
    /// The server numbers an account’s changes in order. A record moves to a new number each time it changes.
    let change: Int64
    let payload: BarSyncPayload?

    private enum CodingKeys: String, CodingKey {
        case ownerID = "user_id"
        case collection
        case recordID = "record_id"
        case revision, change, payload
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let collection = try fields.decode(BarSyncCollection.self, forKey: .collection)
        key = BarSyncKey(collection: collection, id: try fields.decode(String.self, forKey: .recordID))
        ownerID = try fields.decode(UUID.self, forKey: .ownerID)
        revision = try fields.decode(Int64.self, forKey: .revision)
        change = try fields.decode(Int64.self, forKey: .change)
        payload = try fields.decodeNil(forKey: .payload) ? nil : BarSyncPayload(
            from: fields.superDecoder(forKey: .payload), collection: collection
        )
    }
}

enum BarSyncPayload: Encodable, Equatable {
    case recipe(BarSyncRecipe)
    case favorite(BarSyncFavorite)
    case inventory(BarSyncInventory)
    case shopping(BarSyncShopping)

    init(from decoder: Decoder, collection: BarSyncCollection) throws {
        let value = try decoder.singleValueContainer()
        switch collection {
        case .recipes: self = .recipe(try value.decode(BarSyncRecipe.self))
        case .favorites: self = .favorite(try value.decode(BarSyncFavorite.self))
        case .inventory: self = .inventory(try value.decode(BarSyncInventory.self))
        case .shopping: self = .shopping(try value.decode(BarSyncShopping.self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .recipe(let recipe): try value.encode(recipe)
        case .favorite(let favorite): try value.encode(favorite)
        case .inventory(let inventory): try value.encode(inventory)
        case .shopping(let shopping): try value.encode(shopping)
        }
    }

    func checkpointData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    static func uploadData(for checkpointData: Data?) -> Data {
        checkpointData ?? Data("null".utf8)
    }

    /// Reads a version saved by `checkpointData` or `uploadData`. A deleted record is `nil`.
    static func saved(_ data: Data?, in collection: BarSyncCollection) throws -> BarSyncPayload? {
        guard let data, data != uploadData(for: nil) else { return nil }
        let decoder = JSONDecoder()
        switch collection {
        case .recipes: return .recipe(try decoder.decode(BarSyncRecipe.self, from: data))
        case .favorites: return .favorite(try decoder.decode(BarSyncFavorite.self, from: data))
        case .inventory: return .inventory(try decoder.decode(BarSyncInventory.self, from: data))
        case .shopping: return .shopping(try decoder.decode(BarSyncShopping.self, from: data))
        }
    }
}

/// One detail of a record that a merge can compare and copy.
struct BarSyncDetail<Record> {
    let matches: (Record, Record) -> Bool
    let copy: (Record, inout Record) -> Void

    init<Value: Equatable>(_ path: WritableKeyPath<Record, Value>) {
        matches = { $0[keyPath: path] == $1[keyPath: path] }
        copy = { $1[keyPath: path] = $0[keyPath: path] }
    }
}

protocol BarSyncMergeable {
    /// Every synced detail. Details in one group only make sense together, so they are never mixed.
    static var details: [[BarSyncDetail<Self>]] { get }
}

/// Combines a newer server version of a record with edits that this iPhone hasn’t synced.
///
/// If the server still has a version of a detail that this iPhone knows, nobody else changed that
/// detail, so the local edit is kept. Any other server value came from another device and wins.
struct BarSyncMerge {
    /// The last version that the server confirmed.
    private var confirmed: BarSyncPayload?
    /// The confirmed version, and one sent since whose reply never arrived.
    private var known: [BarSyncPayload?] = []

    init(checkpoint: BarSyncCheckpoint?, collection: BarSyncCollection) throws {
        guard let checkpoint else { return }
        confirmed = try .saved(checkpoint.payload, in: collection)
        if checkpoint.revision > 0 { known.append(confirmed) }
        if let pending = checkpoint.pendingUpload { known.append(try .saved(pending, in: collection)) }
    }

    /// `replacedEdit` is true if an unsynced edit gave way to another device’s change.
    func combine(
        local: BarSyncPayload?, server: BarSyncPayload?
    ) -> (value: BarSyncPayload?, replacedEdit: Bool) {
        switch (local, server) {
        case let (.recipe(local)?, .recipe(server)?):
            let result = merge(local, server)
            return (.recipe(result.record), result.replacedEdit)
        case let (.inventory(local)?, .inventory(server)?):
            let result = merge(local, server)
            return (.inventory(result.record), result.replacedEdit)
        case let (.shopping(local)?, .shopping(server)?):
            let result = merge(local, server)
            return (.shopping(result.record), result.replacedEdit)
        default:
            // A favorite has no separate details, and a deletion can’t be combined with an edit.
            if local == server || !known.contains(server) {
                return (server, local != server && local != confirmed)
            }
            return (local, false)
        }
    }

    private func merge<Record: BarSyncMergeable>(
        _ local: Record, _ server: Record
    ) -> (record: Record, replacedEdit: Bool) {
        let confirmed = confirmed?.record as? Record
        let known = known.compactMap { $0?.record as? Record }
        var merged = server
        var replacedEdit = false
        for group in Record.details {
            func matches(_ first: Record, _ second: Record) -> Bool { group.allSatisfy { $0.matches(first, second) } }
            if matches(local, server) { continue }
            if known.contains(where: { matches($0, server) }) {
                group.forEach { $0.copy(local, &merged) }
            } else if confirmed.map({ !matches($0, local) }) ?? true {
                replacedEdit = true
            }
        }
        return (merged, replacedEdit)
    }
}

private extension BarSyncPayload {
    var record: Any {
        switch self {
        case .recipe(let recipe): return recipe
        case .favorite(let favorite): return favorite
        case .inventory(let inventory): return inventory
        case .shopping(let shopping): return shopping
        }
    }
}

struct BarSyncRecipe: Codable, Equatable {
    var name: String
    var glassType: String
    var method: String
    var instructions: String
    var garnish: String?
    var tags: [String]
    var isFavorite: Bool
    var notes: String?
    var menuPrice: Double?
    var createdAt: Date
    var ingredients: [Ingredient]

    struct Ingredient: Codable, Equatable {
        let name: String
        let amount: Double
        let unit: String
        let note: String?
        let isOptional: Bool
        let position: Int

        init(_ line: IngredientLine) {
            name = line.name
            amount = line.amount
            unit = line.unit
            note = line.note
            isOptional = line.isOptional
            position = line.position
        }

        func makeIngredient() -> IngredientLine {
            IngredientLine(name: name, amount: amount, unit: unit, note: note, isOptional: isOptional, position: position)
        }
    }

    init(_ recipe: Recipe) {
        name = recipe.name
        glassType = recipe.glassType
        method = recipe.method
        instructions = recipe.instructions
        garnish = recipe.garnish
        tags = recipe.tags
        isFavorite = recipe.isFavorite
        notes = recipe.notes
        menuPrice = recipe.menuPrice
        createdAt = recipe.createdAt
        ingredients = recipe.sortedIngredients.map(Ingredient.init)
    }

    func apply(to recipe: Recipe, context: ModelContext) {
        recipe.name = name
        recipe.glassType = glassType
        recipe.method = method
        recipe.instructions = instructions
        recipe.garnish = garnish
        recipe.tags = tags
        recipe.isCustom = true
        recipe.isFavorite = isFavorite
        recipe.notes = notes
        recipe.menuPrice = menuPrice
        recipe.createdAt = createdAt
        if recipe.sortedIngredients.map(Ingredient.init) != ingredients {
            let oldIngredients = recipe.ingredients
            recipe.ingredients = ingredients.map { $0.makeIngredient() }
            oldIngredients.forEach { context.delete($0) }
        }
    }
}

extension BarSyncRecipe: BarSyncMergeable {
    static var details: [[BarSyncDetail<Self>]] {
        [
            [.init(\.name)], [.init(\.glassType)], [.init(\.method)], [.init(\.instructions)], [.init(\.garnish)],
            [.init(\.tags)], [.init(\.isFavorite)], [.init(\.notes)], [.init(\.menuPrice)], [.init(\.createdAt)],
            [.init(\.ingredients)],
        ]
    }
}

struct BarSyncFavorite: Codable, Equatable {
    let name: String
}

struct BarSyncInventory: Codable, Equatable {
    var name: String
    var category: String
    var isInStock: Bool
    var isLowStock: Bool
    var barcode: String?
    var quantity: Double?
    var bottleCost: Double?
    var lowStockThreshold: Double?
    var reorderPackageUnit: String?
    var canonicalOverride: String?
    var createdAt: Date

    init(_ item: InventoryItem) {
        name = item.name
        category = item.category
        isInStock = item.isInStock
        isLowStock = item.isLowStock
        barcode = item.barcode
        quantity = item.quantity
        bottleCost = item.bottleCost
        lowStockThreshold = item.lowStockThreshold
        reorderPackageUnit = item.reorderPackageUnit
        canonicalOverride = item.canonicalOverride
        createdAt = item.createdAt
    }

    func apply(to item: InventoryItem) {
        item.name = name
        item.category = category
        item.isInStock = isInStock
        item.isLowStock = isLowStock
        item.barcode = barcode
        item.quantity = quantity
        item.bottleCost = bottleCost
        item.lowStockThreshold = lowStockThreshold
        item.reorderPackageUnit = reorderPackageUnit
        item.canonicalOverride = canonicalOverride
        item.createdAt = createdAt
    }
}

extension BarSyncInventory: BarSyncMergeable {
    static var details: [[BarSyncDetail<Self>]] {
        [
            // What the product is.
            [.init(\.name), .init(\.category), .init(\.barcode), .init(\.canonicalOverride)],
            // How much of it is left.
            [.init(\.isInStock), .init(\.isLowStock), .init(\.quantity)],
            [.init(\.lowStockThreshold)], [.init(\.reorderPackageUnit)], [.init(\.bottleCost)], [.init(\.createdAt)],
        ]
    }
}

struct BarSyncShopping: Codable, Equatable {
    var name: String
    var canonicalName: String
    var isPurchased: Bool
    var sourceRecipeName: String?
    var additionalSourceRecipeNames: [String]?
    var createdAt: Date

    init(_ item: ShoppingListItem) {
        name = item.name
        canonicalName = item.canonicalName
        isPurchased = item.isPurchased
        sourceRecipeName = item.sourceRecipeName
        additionalSourceRecipeNames = item.additionalSourceRecipeNames
        createdAt = item.createdAt
    }

    func apply(to item: ShoppingListItem) {
        item.name = name
        item.canonicalName = canonicalName
        item.isPurchased = isPurchased
        item.sourceRecipeName = sourceRecipeName
        item.additionalSourceRecipeNames = additionalSourceRecipeNames
        item.createdAt = createdAt
    }
}

extension BarSyncShopping: BarSyncMergeable {
    static var details: [[BarSyncDetail<Self>]] {
        [
            [.init(\.name), .init(\.canonicalName)], [.init(\.isPurchased)],
            [.init(\.sourceRecipeName), .init(\.additionalSourceRecipeNames)], [.init(\.createdAt)],
        ]
    }
}
