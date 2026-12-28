import XCTest
import SwiftData
@testable import PourSTL

final class LibrarySnapshotTests: XCTestCase {

    func testRecipeSnapshotChangesWhenIngredientOrTagChanges() {
        let recipe = Recipe(name: "Negroni", glassType: "Rocks", method: "Stirred", tags: ["bitter"])
        recipe.ingredients.append(IngredientLine(name: "Gin", amount: 1, unit: "oz", position: 0))
        let original = RecipeMatchSnapshot([recipe])

        recipe.ingredients[0].name = "London Dry Gin"
        XCTAssertNotEqual(original, RecipeMatchSnapshot([recipe]))

        recipe.ingredients[0].name = "Gin"
        recipe.tags = ["bitter", "stirred"]
        XCTAssertNotEqual(original, RecipeMatchSnapshot([recipe]))
    }

    func testRecipeSnapshotChangesWhenIngredientAmountOrUnitChanges() {
        let recipe = Recipe(name: "Negroni", glassType: "Rocks", method: "Stirred")
        recipe.ingredients.append(IngredientLine(name: "Gin", amount: 1, unit: "oz", position: 0))
        let original = RecipeMatchSnapshot([recipe])

        recipe.ingredients[0].amount = 1.5
        XCTAssertNotEqual(original, RecipeMatchSnapshot([recipe]))

        recipe.ingredients[0].amount = 1
        recipe.ingredients[0].unit = "ml"
        XCTAssertNotEqual(original, RecipeMatchSnapshot([recipe]))
    }

    func testTwoStageHomeKeysSeparateMatchInputsFromSearchFilters() {
        let recipe = Recipe(name: "Negroni", glassType: "Rocks", method: "Stirred", tags: ["bitter"])
        recipe.ingredients.append(IngredientLine(name: "Gin", amount: 1, unit: "oz", position: 0))
        let inventory = [InventoryItem(name: "Gin", category: .spirits, isInStock: true)]
        let matchKey = HomeMatchSnapshotKey(
            recipes: RecipeMatchSnapshot([recipe]),
            inventory: InventoryMatchSnapshot(inventory)
        )
        let unfiltered = HomeFilterSnapshotKey(
            matches: matchKey,
            searchText: "",
            selectedTag: nil,
            availability: "All drinks"
        )
        let searched = HomeFilterSnapshotKey(
            matches: matchKey,
            searchText: "gin",
            selectedTag: "bitter",
            availability: "Can make"
        )

        XCTAssertEqual(unfiltered.matches, searched.matches)
        XCTAssertNotEqual(unfiltered, searched)

        recipe.ingredients[0].amount = 2
        let rematchKey = HomeMatchSnapshotKey(
            recipes: RecipeMatchSnapshot([recipe]),
            inventory: InventoryMatchSnapshot(inventory)
        )
        XCTAssertNotEqual(matchKey, rematchKey)
    }

    func testInventoryMatchSnapshotChangesWhenStockOrOverrideChanges() {
        let item = InventoryItem(name: "Beefeater", category: .spirits, isInStock: true)
        let original = InventoryMatchSnapshot([item])

        item.isInStock = false
        XCTAssertNotEqual(original, InventoryMatchSnapshot([item]))

        item.isInStock = true
        item.quantity = 0
        XCTAssertNotEqual(original, InventoryMatchSnapshot([item]))

        item.quantity = nil
        item.canonicalOverride = "gin"
        XCTAssertNotEqual(original, InventoryMatchSnapshot([item]))
    }

    func testInventoryListSnapshotChangesWhenCategoryOrLowStockChanges() {
        let item = InventoryItem(name: "Campari", category: .liqueurs, isInStock: true)
        let original = InventoryListSnapshot([item])

        item.category = InventoryCategory.other.rawValue
        XCTAssertNotEqual(original, InventoryListSnapshot([item]))

        item.category = InventoryCategory.liqueurs.rawValue
        item.isLowStock = true
        XCTAssertNotEqual(original, InventoryListSnapshot([item]))
    }

    func testFavoriteSnapshotChangesWhenFavoriteFlagChanges() {
        let recipe = Recipe(name: "Martini", glassType: "Martini", method: "Stirred")
        let original = FavoriteLibrarySnapshot([recipe])
        recipe.isFavorite = true
        XCTAssertNotEqual(original, FavoriteLibrarySnapshot([recipe]))
    }
}
