import Foundation
import SwiftData

/// Matching-relevant recipe fields. Equality is the cache key: if any of these
/// change, derived matches, search results, and tag chips must be rebuilt.
struct RecipeMatchSnapshot: Equatable {
    struct Line: Equatable {
        let id: PersistentIdentifier
        let name: String
        let amount: Double
        let unit: String
        let isOptional: Bool
        let position: Int
    }

    struct Item: Equatable {
        let id: PersistentIdentifier
        let name: String
        let tags: [String]
        let lines: [Line]
    }

    let recipes: [Item]

    init(_ recipes: [Recipe]) {
        self.recipes = recipes.map { recipe in
            Item(
                id: recipe.persistentModelID,
                name: recipe.name,
                tags: recipe.tags,
                lines: recipe.ingredients
                    .map {
                        Line(
                            id: $0.persistentModelID,
                            name: $0.name,
                            amount: $0.amount,
                            unit: $0.unit,
                            isOptional: $0.isOptional,
                            position: $0.position
                        )
                    }
                    .sorted { lhs, rhs in
                        if lhs.position != rhs.position { return lhs.position < rhs.position }
                        return String(describing: lhs.id) < String(describing: rhs.id)
                    }
            )
        }
        .sorted { lhs, rhs in
            if lhs.name != rhs.name { return lhs.name < rhs.name }
            return String(describing: lhs.id) < String(describing: rhs.id)
        }
    }
}

/// Favorites also depend on the favorite flag and display name order.
struct FavoriteLibrarySnapshot: Equatable {
    struct Item: Equatable {
        let match: RecipeMatchSnapshot.Item
        let isFavorite: Bool
    }

    let recipes: [Item]

    init(_ recipes: [Recipe]) {
        let match = RecipeMatchSnapshot(recipes)
        let favorites = Dictionary(uniqueKeysWithValues: recipes.map { ($0.persistentModelID, $0.isFavorite) })
        self.recipes = match.recipes.map { Item(match: $0, isFavorite: favorites[$0.id] ?? false) }
    }
}

/// Inventory fields that affect recipe matching and citrus swap eligibility.
struct InventoryMatchSnapshot: Equatable {
    struct Item: Equatable {
        let id: PersistentIdentifier
        let name: String
        let canonicalOverride: String?
        let isInStock: Bool
        let quantity: Double?
    }

    let items: [Item]

    init(_ inventory: [InventoryItem]) {
        self.items = inventory.map { item in
            Item(
                id: item.persistentModelID,
                name: item.name,
                canonicalOverride: item.canonicalOverride,
                isInStock: item.isInStock,
                quantity: item.quantity
            )
        }
        .sorted { String(describing: $0.id) < String(describing: $1.id) }
    }
}

/// Inventory fields that affect My Bar search, grouping, filters, and operations.
struct InventoryListSnapshot: Equatable {
    struct Item: Equatable {
        let match: InventoryMatchSnapshot.Item
        let category: String
        let isLowStock: Bool
        let bottleCost: Double?
        let lowStockThreshold: Double?
    }

    let items: [Item]

    init(_ inventory: [InventoryItem]) {
        let match = InventoryMatchSnapshot(inventory)
        let extras = Dictionary(uniqueKeysWithValues: inventory.map { item in
            (item.persistentModelID, (item.category, item.isLowStock, item.bottleCost, item.lowStockThreshold))
        })
        self.items = match.items.map { stamp in
            let extra = extras[stamp.id]
            return Item(
                match: stamp,
                category: extra?.0 ?? InventoryCategory.other.rawValue,
                isLowStock: extra?.1 ?? false,
                bottleCost: extra?.2,
                lowStockThreshold: extra?.3
            )
        }
    }
}

/// Level-1 Home key: ranked matches depend only on recipe and inventory matching fields.
struct HomeMatchSnapshotKey: Equatable {
    var recipes: RecipeMatchSnapshot
    var inventory: InventoryMatchSnapshot
}

/// Level-2 Home key: search, tag, and availability reuse the level-1 matches.
struct HomeFilterSnapshotKey: Equatable {
    var matches: HomeMatchSnapshotKey
    var searchText: String
    var selectedTag: String?
    var availability: String
}
