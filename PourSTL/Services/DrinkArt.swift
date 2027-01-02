import ImageIO
import SwiftUI
import UIKit

/// Maps the 31 seeded classics to bundled studio photographs.
/// Custom recipes keep the glass SF Symbol fallback.
enum DrinkArt {
    /// Grid and card photos decode to about this many pixels on the long edge.
    static let thumbnailMaxPixelSize: CGFloat = 600

    static let catalog: [String: String] = [
        "Martini": "DrinkArt/martini",
        "Negroni": "DrinkArt/negroni",
        "Old Fashioned": "DrinkArt/old-fashioned",
        "Manhattan": "DrinkArt/manhattan",
        "Margarita": "DrinkArt/margarita",
        "Daiquiri": "DrinkArt/daiquiri",
        "Mojito": "DrinkArt/mojito",
        "Whiskey Sour": "DrinkArt/whiskey-sour",
        "Cosmopolitan": "DrinkArt/cosmopolitan",
        "Moscow Mule": "DrinkArt/moscow-mule",
        "Aperol Spritz": "DrinkArt/aperol-spritz",
        "Espresso Martini": "DrinkArt/espresso-martini",
        "Sidecar": "DrinkArt/sidecar",
        "Boulevardier": "DrinkArt/boulevardier",
        "Sazerac": "DrinkArt/sazerac",
        "French 75": "DrinkArt/french-75",
        "Mai Tai": "DrinkArt/mai-tai",
        "Tom Collins": "DrinkArt/tom-collins",
        "Gimlet": "DrinkArt/gimlet",
        "Aviation": "DrinkArt/aviation",
        "Paper Plane": "DrinkArt/paper-plane",
        "Clover Club": "DrinkArt/clover-club",
        "Dark 'n' Stormy": "DrinkArt/dark-n-stormy",
        "Paloma": "DrinkArt/paloma",
        "Bee's Knees": "DrinkArt/bees-knees",
        "Corpse Reviver #2": "DrinkArt/corpse-reviver-2",
        "Last Word": "DrinkArt/last-word",
        "Mint Julep": "DrinkArt/mint-julep",
        "Amaretto Sour": "DrinkArt/amaretto-sour",
        "Hemingway Daiquiri": "DrinkArt/hemingway-daiquiri",
        "Irish Coffee": "DrinkArt/irish-coffee",
    ]

    private static let thumbnailCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 64
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    private static let decodeQueue = DispatchQueue(
        label: "bar.pourstl.app.drink-art-thumbnails",
        qos: .userInitiated,
        attributes: .concurrent
    )

    static func slug(for name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "’", with: "")
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: " ", with: "-")
    }

    static func assetName(for recipe: Recipe) -> String? {
        assetName(recipeName: recipe.name, isCustom: recipe.isCustom)
    }

    static func assetName(recipeName: String, isCustom: Bool) -> String? {
        guard !isCustom else { return nil }
        if let named = catalog[recipeName] { return named }
        let generated = "DrinkArt/\(slug(for: recipeName))"
        return catalog.values.contains(generated) ? generated : nil
    }

    static func hasBundledImage(named assetName: String) -> Bool {
        UIImage(named: assetName) != nil
    }

    /// Cached ~600 px thumbnail for drink cards. Decoding stays off the main thread.
    static func thumbnail(named assetName: String, maxPixelSize: CGFloat = thumbnailMaxPixelSize) async -> UIImage? {
        let key = cacheKey(assetName, maxPixelSize: maxPixelSize)
        if let cached = thumbnailCache.object(forKey: key) { return cached }
        return await withCheckedContinuation { continuation in
            decodeQueue.async {
                if let cached = thumbnailCache.object(forKey: key) {
                    continuation.resume(returning: cached)
                    return
                }
                let image = makeThumbnail(named: assetName, maxPixelSize: maxPixelSize)
                if let image {
                    thumbnailCache.setObject(image, forKey: key, cost: thumbnailCost(image))
                }
                continuation.resume(returning: image)
            }
        }
    }

    /// Synchronous thumbnail used by tests and by views that already left the main thread.
    static func makeThumbnail(named assetName: String, maxPixelSize: CGFloat = thumbnailMaxPixelSize) -> UIImage? {
        guard let data = imageData(named: assetName),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return UIImage(named: assetName)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int(maxPixelSize.rounded(.up))),
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return UIImage(named: assetName)
        }
        return UIImage(cgImage: cgImage)
    }

    private static func cacheKey(_ assetName: String, maxPixelSize: CGFloat) -> NSString {
        "\(assetName)#\(Int(maxPixelSize.rounded(.up)))" as NSString
    }

    private static func thumbnailCost(_ image: UIImage) -> Int {
        let width = Int(image.size.width * image.scale)
        let height = Int(image.size.height * image.scale)
        return max(1, width * height * 4)
    }

    /// Original encoded bytes when the catalog or bundle still exposes them.
    /// Asset catalogs usually compile into Assets.car, so a PNG re-encode of the
    /// named image is the last resort that still lets ImageIO downsample.
    private static func imageData(named assetName: String) -> Data? {
        if let data = NSDataAsset(name: assetName)?.data { return data }
        let fileName = assetName.split(separator: "/").last.map(String.init) ?? assetName
        if let url = Bundle.main.url(forResource: fileName, withExtension: "png"),
           let data = try? Data(contentsOf: url) {
            return data
        }
        if let url = Bundle.main.url(forResource: fileName, withExtension: "jpg"),
           let data = try? Data(contentsOf: url) {
            return data
        }
        return UIImage(named: assetName)?.pngData()
    }
}

/// DEBUG screenshot ordering. A normal launch, and every Release build, keeps
/// the existing name and match order.
enum AppStoreScreenshotOrder {
    /// 0 for a DrinkArt classic, 1 for a kept recipe photo, 2 for the glass icon.
    static func artRank(recipeName: String, isCustom: Bool) -> Int {
        if DrinkArt.assetName(recipeName: recipeName, isCustom: isCustom) != nil { return 0 }
        if RecipePhotography.assetName(recipeName: recipeName, isCustom: isCustom) != nil { return 1 }
        return 2
    }

    static func recipes(_ recipes: [Recipe], enabled: Bool = LaunchConfiguration.appStoreScreenshots) -> [Recipe] {
        guard enabled else { return recipes }
        return recipes.enumerated().sorted { lhs, rhs in
            let left = artRank(recipeName: lhs.element.name, isCustom: lhs.element.isCustom)
            let right = artRank(recipeName: rhs.element.name, isCustom: rhs.element.isCustom)
            if left != right { return left < right }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    static func matches(_ matches: [RecipeMatch], enabled: Bool = LaunchConfiguration.appStoreScreenshots) -> [RecipeMatch] {
        guard enabled else { return matches }
        return matches.enumerated().sorted { lhs, rhs in
            let left = artRank(recipeName: lhs.element.recipe.name, isCustom: lhs.element.recipe.isCustom)
            let right = artRank(recipeName: rhs.element.recipe.name, isCustom: rhs.element.recipe.isCustom)
            if left != right { return left < right }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// Keeps the catalog lookup unchanged unless the screenshot flag is set.
    static func barcodeDisplayName(_ catalogName: String, enabled: Bool = LaunchConfiguration.appStoreScreenshots) -> String {
        guard enabled, catalogName == "Tanqueray" else { return catalogName }
        return "London Dry Gin"
    }
}

struct DrinkArtwork: View {
    let recipe: Recipe
    var symbolSize: CGFloat = 44
    var symbolOpacity: Double = 0.30
    /// Cards use the downsampled cache. Recipe heroes keep the full-resolution asset.
    var prefersThumbnail: Bool = true

    @State private var thumbnail: UIImage?

    var body: some View {
        if let asset = DrinkArt.assetName(for: recipe) {
            artwork(asset: asset)
                // Take the card's size, so its clip shape trims the square photo.
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                // Clipping doesn't limit taps, and the photo is larger than the card.
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            Image(systemName: GlassIcon.fillSymbol(for: recipe.glassType))
                .font(.system(size: symbolSize, weight: .regular))
                .foregroundStyle(PourColor.accent.opacity(symbolOpacity))
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func artwork(asset: String) -> some View {
        if prefersThumbnail {
            Group {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    PourColor.surface
                }
            }
            .task(id: asset) {
                thumbnail = await DrinkArt.thumbnail(named: asset)
            }
        } else {
            Image(asset)
                .resizable()
                .scaledToFill()
        }
    }
}
