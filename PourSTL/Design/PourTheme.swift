import SwiftUI
import UIKit

// MARK: - Palette

private extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

enum PourColor {
    private static func adaptive(dark: UInt32, light: UInt32, darkAlpha: CGFloat = 1, lightAlpha: CGFloat = 1) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }

    static let background = adaptive(dark: 0x0A0A0C, light: 0xF4F4F6)
    static let elevated = adaptive(dark: 0x121214, light: 0xFFFFFF)
    static let card = adaptive(dark: 0x1A1A1D, light: 0xFFFFFF)
    static let surface = adaptive(dark: 0x222226, light: 0xEAEAEC)
    static let border = adaptive(dark: 0xFFFFFF, light: 0x000000, darkAlpha: 0.10, lightAlpha: 0.08)

    /// Warm copper — primary accent.
    static let accent = adaptive(dark: 0xE8A87C, light: 0x8A4820)
    /// Copper for fills (paired with dark text).
    static let accentFill = adaptive(dark: 0xE8A87C, light: 0xD98A5A)
    /// Soft gold, used sparingly.
    static let gold = adaptive(dark: 0xD4AF37, light: 0x806418)

    static let textPrimary = adaptive(dark: 0xF7F7F8, light: 0x1A1A1D)
    static let textSecondary = adaptive(dark: 0xAEAEB2, light: 0x54545A)
    static let textTertiary = adaptive(dark: 0x8E8E93, light: 0x626268)

    static let canMake = adaptive(dark: 0x32D74B, light: 0x17652A)
    static let almost = adaptive(dark: 0xFF9F0A, light: 0x914008)
    static let destructive = adaptive(dark: 0xFF453A, light: 0xD70015)
}

// MARK: - Typography

extension Font {
    static let pourTitle = Font.title.weight(.semibold)
    static let pourTitle2 = Font.title2.weight(.semibold)
    /// Ingredient measures: medium weight, tabular figures, right-aligned by callers.
    static let pourMeasure = Font.body.weight(.medium).monospacedDigit()
}

// MARK: - Glass → SF Symbol mapping (per spec)

enum GlassIcon {
    /// Coupe, Martini, Nick & Nora, Wine, Flute → wineglass; Rocks, Old Fashioned,
    /// Highball, Collins, Pint, mugs → mug; Shot, Cordial → flask; Irish Coffee → cup.
    static func symbol(for glassType: String) -> String {
        switch IngredientNormalizer.normalize(glassType) {
        case "coupe", "martini", "nick nora", "nick and nora", "wine", "flute",
             "cocktail", "cocktail glass", "champagne coupe", "sour glass", "margarita glass":
            return "wineglass"
        case "rocks", "old fashioned", "double rocks", "highball", "collins", "pint",
             "mug", "copper mug", "mule mug", "julep cup", "beer mug", "tiki mug":
            return "mug"
        case "shot", "cordial", "shot glass", "pony glass":
            return "flask"
        case "irish coffee", "coffee mug", "toddy":
            return "cup.and.saucer"
        default:
            return "wineglass"
        }
    }

    static func fillSymbol(for glassType: String) -> String {
        let base = symbol(for: glassType)
        switch base {
        case "wineglass": return "wineglass.fill"
        case "mug": return "mug.fill"
        case "flask": return "flask.fill"
        case "cup.and.saucer": return "cup.and.saucer.fill"
        default: return base
        }
    }

    /// Glass names offered by the custom recipe editor, in display order.
    static let pickerGlasses: [String] = [
        "Coupe", "Martini", "Nick & Nora", "Wine", "Flute",
        "Rocks", "Old Fashioned", "Double Rocks", "Highball", "Collins", "Pint",
        "Copper Mug", "Julep Cup",
        "Shot", "Cordial", "Irish Coffee",
    ]
}

// MARK: - Shared components

struct PourSectionHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    var trailing: String? = nil

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(title)
                .font(.pourTitle2)
                .foregroundStyle(PourColor.textPrimary)
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            if let trailing {
                Text(trailing)
                    .font(.subheadline)
                    .foregroundStyle(PourColor.textTertiary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct AdaptiveSegmentedPicker<Selection: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    @Binding var selection: Selection
    let options: [Selection]
    let optionTitle: (Selection) -> String

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(options, id: \.self) { option in
                        Button {
                            selection = option
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(optionTitle(option))
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                if selection == option {
                                    Image(systemName: "checkmark")
                                        .accessibilityHidden(true)
                                }
                            }
                            .font(.body)
                            .foregroundStyle(PourColor.textPrimary)
                            .padding(10)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .background(PourColor.surface, in: RoundedRectangle(cornerRadius: 12))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(optionTitle(option))
                        .accessibilityAddTraits(selection == option ? [.isSelected] : [])
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(title)
            } else {
                Picker(title, selection: $selection) {
                    ForEach(options, id: \.self) { option in
                        Text(optionTitle(option)).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel(title)
            }
        }
    }
}

struct StatusPill: View {
    enum Kind { case canMake, almost, missing, lowStock, custom }
    let kind: Kind

    var body: some View {
        let config: (String, String, Color) = {
            switch kind {
            case .canMake: return ("Can make", "checkmark.circle.fill", PourColor.canMake)
            case .almost: return ("Almost", "exclamationmark.triangle", PourColor.almost)
            case .missing: return ("Missing", "exclamationmark.triangle", PourColor.almost)
            case .lowStock: return ("Low stock", "exclamationmark.triangle.fill", PourColor.almost)
            case .custom: return ("Custom", "pencil", PourColor.accent)
            }
        }()
        Label(config.0, systemImage: config.1)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(config.2)
            .background(config.2.opacity(0.14), in: Capsule())
            .accessibilityElement(children: .combine)
    }
}

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .regular))
                .foregroundStyle(PourColor.textTertiary)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(PourColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.body)
                    .foregroundStyle(PourColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.black)
                        .frame(minHeight: 52)
                        .padding(.horizontal, 28)
                        .background(PourColor.accentFill, in: RoundedRectangle(cornerRadius: 14))
                }
                .accessibilityLabel(actionTitle)
                .accessibilityAddTraits(.isButton)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

struct PourPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(PourColor.accentFill.opacity(configuration.isPressed ? 0.85 : 1), in: RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Reviewed recipe photography
enum RecipePhotography {
    // BEGIN GENERATED APPROVED RECIPE PHOTOS
    static let approvedNames: [String: String] = [
        "100 Year Old Cigar": "RecipePhotography/recipe-100-year-old-cigar",
        "1934 Cosmo": "RecipePhotography/recipe-1934-cosmo",
        "2 to 2": "RecipePhotography/recipe-2-to-2",
        "20th Century": "RecipePhotography/recipe-20th-century",
        "212": "RecipePhotography/recipe-212",
        "21st and 1/4 Century": "RecipePhotography/recipe-21st-and-1-4-century",
        "7 Long Years": "RecipePhotography/recipe-7-long-years",
        "8 Amaro Sazerac": "RecipePhotography/recipe-8-amaro-sazerac",
        "A Serious Man": "RecipePhotography/recipe-a-serious-man",
        "APB Melrose Gin & Tonic": "RecipePhotography/recipe-apb-melrose-gin-tonic",
        "Absent Stars": "RecipePhotography/recipe-absent-stars",
        "Absinthe Colada": "RecipePhotography/recipe-absinthe-colada",
        "Absinthe Frappé": "RecipePhotography/recipe-absinthe-frappe",
        "Absinthe Old Fashioned": "RecipePhotography/recipe-absinthe-old-fashioned",
        "Adonis": "RecipePhotography/recipe-adonis",
        "Affinity": "RecipePhotography/recipe-affinity",
        "After All Imperial": "RecipePhotography/recipe-after-all-imperial",
        "Airbag Cocktail": "RecipePhotography/recipe-airbag-cocktail",
        "Airmail": "RecipePhotography/recipe-airmail",
        "Alabama Slammer": "RecipePhotography/recipe-alabama-slammer",
        "Alabazam": "RecipePhotography/recipe-alabazam",
        "Alaska": "RecipePhotography/recipe-alaska",
        "Alchemystique": "RecipePhotography/recipe-alchemystique",
        "Alexander": "RecipePhotography/recipe-alexander",
        "Algonquin": "RecipePhotography/recipe-algonquin",
        "Amalfi Frappe": "RecipePhotography/recipe-amalfi-frappe",
        "Amaretto Sour": "RecipePhotography/recipe-amaretto-sour",
        "Amaretto Sour (Jeffrey Morgenthaler)": "RecipePhotography/recipe-amaretto-sour-jeffrey-morgenthaler",
        "Amari Palmer": "RecipePhotography/recipe-amari-palmer",
        "Amaro Highball": "RecipePhotography/recipe-amaro-highball",
        "Americano": "RecipePhotography/recipe-americano",
        "Amoxicillin": "RecipePhotography/recipe-amoxicillin",
        "Ancho Problem": "RecipePhotography/recipe-ancho-problem",
        "Andalusian Buck": "RecipePhotography/recipe-andalusian-buck",
        "Angel Face": "RecipePhotography/recipe-angel-face",
        "Angie": "RecipePhotography/recipe-angie",
        "Anna’s Revenge": "RecipePhotography/recipe-annas-revenge",
        "Apapacho Café": "RecipePhotography/recipe-apapacho-cafe",
        "Aperol Spritz": "RecipePhotography/recipe-aperol-spritz",
        "Appetizer à l’Italienne": "RecipePhotography/recipe-appetizer-a-litalienne",
        "Apple Amaretto Sour": "RecipePhotography/recipe-apple-amaretto-sour",
        "Apple Kickin'": "RecipePhotography/recipe-apple-kickin",
        "Apple Pop": "RecipePhotography/recipe-apple-pop",
        "Apples All the Way Down": "RecipePhotography/recipe-apples-all-the-way-down",
        "Apricot and Coffee Highball": "RecipePhotography/recipe-apricot-and-coffee-highball",
        "Apèro Spritz": "RecipePhotography/recipe-apero-spritz",
        "Archangel": "RecipePhotography/recipe-archangel",
        "Army & Navy": "RecipePhotography/recipe-army-navy",
        "Arsenic and Old Lace": "RecipePhotography/recipe-arsenic-and-old-lace",
        "Art of Choke": "RecipePhotography/recipe-art-of-choke",
        "Artichoke Hold": "RecipePhotography/recipe-artichoke-hold",
        "Aspen Crud": "RecipePhotography/recipe-aspen-crud",
        "Assunta": "RecipePhotography/recipe-assunta",
        "Augie March": "RecipePhotography/recipe-augie-march",
        "Autoretrato": "RecipePhotography/recipe-autoretrato",
        "Autumn Leaves": "RecipePhotography/recipe-autumn-leaves",
        "Aviation": "RecipePhotography/recipe-aviation",
        "Banana Cocoa Shake": "RecipePhotography/recipe-banana-cocoa-shake",
        "Bee's Knees": "RecipePhotography/recipe-bees-knees",
        "Bellini": "RecipePhotography/recipe-bellini",
        "Berry Oat Smoothie": "RecipePhotography/recipe-berry-oat-smoothie",
        "Black Russian": "RecipePhotography/recipe-black-russian",
        "Boulevardier": "RecipePhotography/recipe-boulevardier",
        "Cape Codder": "RecipePhotography/recipe-cape-codder",
        "Cinnamon Hot Cocoa": "RecipePhotography/recipe-cinnamon-hot-cocoa",
        "Clover Club": "RecipePhotography/recipe-clover-club",
        "Corpse Reviver #2": "RecipePhotography/recipe-corpse-reviver-2",
        "Cosmopolitan": "RecipePhotography/recipe-cosmopolitan",
        "Cranberry Orange Sparkler": "RecipePhotography/recipe-cranberry-orange-sparkler",
        "Cuba Libre": "RecipePhotography/recipe-cuba-libre",
        "Cucumber Lime Cooler": "RecipePhotography/recipe-cucumber-lime-cooler",
        "Daiquiri": "RecipePhotography/recipe-daiquiri",
        "Dark 'n' Stormy": "RecipePhotography/recipe-dark-n-stormy",
        "Espresso Martini": "RecipePhotography/recipe-espresso-martini",
        "French 75": "RecipePhotography/recipe-french-75",
        "French Connection": "RecipePhotography/recipe-french-connection",
        "Gimlet": "RecipePhotography/recipe-gimlet",
        "Gin and Tonic": "RecipePhotography/recipe-gin-and-tonic",
        "Godfather": "RecipePhotography/recipe-godfather",
        "Grapefruit Rosemary Fizz": "RecipePhotography/recipe-grapefruit-rosemary-fizz",
        "Greyhound": "RecipePhotography/recipe-greyhound",
        "Hemingway Daiquiri": "RecipePhotography/recipe-hemingway-daiquiri",
        "Hibiscus Berry Punch": "RecipePhotography/recipe-hibiscus-berry-punch",
        "Honey Lemon Iced Tea": "RecipePhotography/recipe-honey-lemon-iced-tea",
        "Irish Coffee": "RecipePhotography/recipe-irish-coffee",
        "Kir Royale": "RecipePhotography/recipe-kir-royale",
        "Last Word": "RecipePhotography/recipe-last-word",
        "Mai Tai": "RecipePhotography/recipe-mai-tai",
        "Mango Yogurt Smoothie": "RecipePhotography/recipe-mango-yogurt-smoothie",
        "Manhattan": "RecipePhotography/recipe-manhattan",
        "Maple Iced Latte": "RecipePhotography/recipe-maple-iced-latte",
        "Margarita": "RecipePhotography/recipe-margarita",
        "Martini": "RecipePhotography/recipe-martini",
        "Mimosa": "RecipePhotography/recipe-mimosa",
        "Mint Apple Fizz": "RecipePhotography/recipe-mint-apple-fizz",
        "Mint Julep": "RecipePhotography/recipe-mint-julep",
        "Mojito": "RecipePhotography/recipe-mojito",
        "Moscow Mule": "RecipePhotography/recipe-moscow-mule",
        "Negroni": "RecipePhotography/recipe-negroni",
        "Old Fashioned": "RecipePhotography/recipe-old-fashioned",
        "Orange Cold Brew Tonic": "RecipePhotography/recipe-orange-cold-brew-tonic",
        "Paloma": "RecipePhotography/recipe-paloma",
        "Paper Plane": "RecipePhotography/recipe-paper-plane",
        "Peach Iced Tea": "RecipePhotography/recipe-peach-iced-tea",
        "Pineapple Coconut Cooler": "RecipePhotography/recipe-pineapple-coconut-cooler",
        "Roy Rogers": "RecipePhotography/recipe-roy-rogers",
        "Rusty Nail": "RecipePhotography/recipe-rusty-nail",
        "Sazerac": "RecipePhotography/recipe-sazerac",
        "Screwdriver": "RecipePhotography/recipe-screwdriver",
        "Sea Breeze": "RecipePhotography/recipe-sea-breeze",
        "Shirley Temple": "RecipePhotography/recipe-shirley-temple",
        "Sidecar": "RecipePhotography/recipe-sidecar",
        "Tequila Sunrise": "RecipePhotography/recipe-tequila-sunrise",
        "Tom Collins": "RecipePhotography/recipe-tom-collins",
        "Whiskey Sour": "RecipePhotography/recipe-whiskey-sour",
        "White Russian": "RecipePhotography/recipe-white-russian",
    ]
    // END GENERATED APPROVED RECIPE PHOTOS

    static func assetName(recipeName: String, isCustom: Bool) -> String? {
        guard !isCustom else { return nil }
        return approvedNames[recipeName]
    }
}

struct RecipePhotoArtwork: View {
    let recipe: Recipe
    var symbolSize: CGFloat
    var symbolOpacity: Double

    var body: some View {
        if let asset = RecipePhotography.assetName(recipeName: recipe.name, isCustom: recipe.isCustom),
           let image = UIImage(named: asset) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        } else {
            Image(systemName: GlassIcon.fillSymbol(for: recipe.glassType))
                .font(.system(size: symbolSize, weight: .regular))
                .foregroundStyle(PourColor.accent.opacity(symbolOpacity))
                .accessibilityHidden(true)
        }
    }
}
