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
}
