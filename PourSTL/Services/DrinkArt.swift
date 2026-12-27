import SwiftUI
import UIKit

/// Maps the 31 seeded classics to bundled studio photographs.
/// Custom recipes keep the glass SF Symbol fallback.
enum DrinkArt {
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
}

struct DrinkArtwork: View {
    let recipe: Recipe
    var symbolSize: CGFloat = 44
    var symbolOpacity: Double = 0.30

    var body: some View {
        if let asset = DrinkArt.assetName(for: recipe) {
            Image(asset)
                .resizable()
                .scaledToFill()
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
}
