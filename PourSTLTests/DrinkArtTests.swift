import SwiftData
import XCTest
@testable import PourSTL

final class DrinkArtTests: XCTestCase {
    func testCatalogCoversEverySeededClassic() {
        XCTAssertEqual(DrinkArt.catalog.count, 31)
        XCTAssertEqual(Set(DrinkArt.catalog.keys).count, 31)
        XCTAssertEqual(Set(DrinkArt.catalog.values).count, 31)
    }

    func testSlugMatchesManifestFilenames() {
        XCTAssertEqual(DrinkArt.slug(for: "Dark 'n' Stormy"), "dark-n-stormy")
        XCTAssertEqual(DrinkArt.slug(for: "Bee's Knees"), "bees-knees")
        XCTAssertEqual(DrinkArt.slug(for: "Corpse Reviver #2"), "corpse-reviver-2")
        XCTAssertEqual(DrinkArt.slug(for: "Old Fashioned"), "old-fashioned")
        for (name, asset) in DrinkArt.catalog {
            XCTAssertEqual(asset, "DrinkArt/\(DrinkArt.slug(for: name))", name)
        }
    }

    func testCustomRecipesKeepTheSymbolFallback() {
        XCTAssertNil(DrinkArt.assetName(recipeName: "Negroni", isCustom: true))
        XCTAssertNil(DrinkArt.assetName(recipeName: "House sour", isCustom: true))
        XCTAssertEqual(DrinkArt.assetName(recipeName: "Negroni", isCustom: false), "DrinkArt/negroni")
        XCTAssertNil(DrinkArt.assetName(recipeName: "House sour", isCustom: false))
    }

    func testBundledImagesExistForEveryClassic() {
        for (name, asset) in DrinkArt.catalog {
            XCTAssertTrue(DrinkArt.hasBundledImage(named: asset), "Missing drink art for \(name) (\(asset))")
        }
    }

    func testCardThumbnailsStayNearSixHundredPixels() {
        XCTAssertEqual(DrinkArt.thumbnailMaxPixelSize, 600)
        for (name, asset) in DrinkArt.catalog {
            guard let thumbnail = DrinkArt.makeThumbnail(named: asset) else {
                XCTFail("Missing thumbnail for \(name) (\(asset))")
                continue
            }
            let longest = max(thumbnail.size.width * thumbnail.scale, thumbnail.size.height * thumbnail.scale)
            XCTAssertLessThanOrEqual(longest, DrinkArt.thumbnailMaxPixelSize + 1, name)
            XCTAssertGreaterThan(longest, 0, name)
        }
    }

    func testThumbnailCacheReturnsTheSameImage() async {
        let asset = DrinkArt.catalog["Negroni"]!
        let first = await DrinkArt.thumbnail(named: asset)
        let second = await DrinkArt.thumbnail(named: asset)
        XCTAssertNotNil(first)
        XCTAssertTrue(first === second)
    }

    func testScreenshotFlagIsOffWithoutTheLaunchArgument() {
        XCTAssertFalse(LaunchConfiguration.appStoreScreenshots(arguments: ["-uiTesting", "-demoInventory"]))
        XCTAssertTrue(LaunchConfiguration.appStoreScreenshots(arguments: ["-appStoreScreenshots"]))
        XCTAssertEqual(AppStoreScreenshotOrder.barcodeDisplayName("Tanqueray", enabled: false), "Tanqueray")
        XCTAssertEqual(AppStoreScreenshotOrder.barcodeDisplayName("Tanqueray", enabled: true), "London Dry Gin")
        XCTAssertEqual(AppStoreScreenshotOrder.barcodeDisplayName("Campari", enabled: true), "Campari")
    }

    func testScreenshotOrderPutsDrinkArtAheadOfGlassIcons() {
        let cosmo = Recipe(name: "1934 Cosmo")
        let negroni = Recipe(name: "Negroni")
        let photo = Recipe(name: "Bellini")
        let custom = Recipe(name: "Negroni", isCustom: true)
        let ordered = AppStoreScreenshotOrder.recipes([cosmo, photo, custom, negroni], enabled: true)
        XCTAssertEqual(ordered.map(\.name), ["Negroni", "Bellini", "1934 Cosmo", "Negroni"])
        XCTAssertEqual(AppStoreScreenshotOrder.artRank(recipeName: "Negroni", isCustom: false), 0)
        XCTAssertEqual(AppStoreScreenshotOrder.artRank(recipeName: "Bellini", isCustom: false), 1)
        XCTAssertEqual(AppStoreScreenshotOrder.artRank(recipeName: "1934 Cosmo", isCustom: false), 2)
        XCTAssertEqual(
            AppStoreScreenshotOrder.recipes([cosmo, negroni], enabled: false).map(\.name),
            ["1934 Cosmo", "Negroni"]
        )
    }

    @MainActor
    func testScreenshotBarMakesEveryDrinkArtClassic() throws {
        let schema = Schema([Recipe.self, IngredientLine.self, InventoryItem.self, ShoppingListItem.self, Venue.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = ModelContext(container)
        try SeedData.seedIfNeeded(in: context)

        let plain = SeedData.demoInventoryRows(arguments: ["-demoInventory"])
        XCTAssertEqual(plain.map(\.0), SeedData.demoInventory.map(\.0))
        XCTAssertTrue(plain.contains { $0.0 == "London Dry Gin" && $0.2 })

        let rows = SeedData.demoInventoryRows(arguments: ["-demoInventory", "-appStoreScreenshots"])
        XCTAssertFalse(rows.contains { $0.0 == "London Dry Gin" })
        XCTAssertFalse(rows.contains { $0.0 == "Tanqueray" })
        let inventory = rows.map { InventoryItem(name: $0.0, category: $0.1, isInStock: $0.2) }
        let recipes = try context.fetch(FetchDescriptor<Recipe>())
        for name in DrinkArt.catalog.keys.sorted() {
            guard let recipe = recipes.first(where: { $0.name == name && !$0.isCustom }) else {
                XCTFail("Missing DrinkArt recipe \(name)")
                continue
            }
            XCTAssertTrue(RecipeEngine.match(recipe, inventory: inventory).canMake, name)
        }

        let alphabetical = recipes.filter { !$0.isCustom }.sorted { $0.name < $1.name }
        let ordered = AppStoreScreenshotOrder.recipes(alphabetical, enabled: true)
        let firstGlass = ordered.firstIndex { AppStoreScreenshotOrder.artRank(recipeName: $0.name, isCustom: $0.isCustom) == 2 }
        let lastArt = ordered.lastIndex { AppStoreScreenshotOrder.artRank(recipeName: $0.name, isCustom: $0.isCustom) < 2 }
        XCTAssertNotNil(firstGlass)
        XCTAssertNotNil(lastArt)
        XCTAssertLessThan(lastArt ?? 0, firstGlass ?? 0)
        XCTAssertEqual(ordered.first?.name, DrinkArt.catalog.keys.sorted().first)
    }
}
