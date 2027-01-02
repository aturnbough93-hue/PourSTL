import Foundation
import SwiftData

/// Bundled PourSTL drink catalog, shared with the browser app.
enum SeedData {

    static func seedIfNeeded(in context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<Recipe>())
        let existingNames = Set(existing.filter { !$0.isCustom }.map(\.name))
        let missingSpecs = recipes.filter { !existingNames.contains($0.name) }
        guard !missingSpecs.isEmpty else { return }

        for spec in missingSpecs {
            let recipe = Recipe(
                name: spec.name,
                glassType: spec.glass,
                method: spec.method,
                instructions: spec.instructions,
                garnish: spec.garnish,
                tags: spec.tags,
                isCustom: false
            )
            for (index, line) in spec.lines.enumerated() {
                let ingredient = IngredientLine(
                    name: line.name,
                    amount: line.amount,
                    unit: line.unit,
                    note: line.note,
                    isOptional: line.isOptional,
                    position: index
                )
                recipe.ingredients.append(ingredient)
            }
            context.insert(recipe)
        }

        #if DEBUG
        if existing.isEmpty && ProcessInfo.processInfo.arguments.contains("-demoInventory") {
            seedDemoInventory(in: context, arguments: ProcessInfo.processInfo.arguments)
        }
        #endif

        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    #if DEBUG
    /// Small starter bar used for demos and the existing QA screenshots.
    static let demoInventory: [(String, InventoryCategory, Bool)] = [
        ("London Dry Gin", .spirits, true),
        ("Bourbon", .spirits, true),
        ("Sweet Vermouth", .vermouthWine, true),
        ("Dry Vermouth", .vermouthWine, true),
        ("Campari", .liqueurs, true),
        ("Angostura Bitters", .bitters, true),
        ("Simple Syrup", .syrups, true),
        ("Lime Juice", .juices, true),
        ("Lemon Juice", .juices, true),
        ("Soda Water", .mixers, true),
        ("Mint", .produce, true),
        ("Aperol", .liqueurs, false),
    ]

    /// Bar that makes every DrinkArt classic. Gin is stocked as "Gin" so the
    /// barcode confirm sheet can show the generic name "London Dry Gin".
    static let appStoreScreenshotInventory: [(String, InventoryCategory, Bool)] = [
        ("Gin", .spirits, true),
        ("Bourbon", .spirits, true),
        ("Rye Whiskey", .spirits, true),
        ("Irish Whiskey", .spirits, true),
        ("Vodka", .spirits, true),
        ("Citrus Vodka", .spirits, true),
        ("Tequila", .spirits, true),
        ("White Rum", .spirits, true),
        ("Dark Rum", .spirits, true),
        ("Cognac", .spirits, true),
        ("Sweet Vermouth", .vermouthWine, true),
        ("Dry Vermouth", .vermouthWine, true),
        ("Lillet Blanc", .vermouthWine, true),
        ("Champagne", .vermouthWine, true),
        ("Prosecco", .vermouthWine, true),
        ("Campari", .liqueurs, true),
        ("Aperol", .liqueurs, true),
        ("Orange Liqueur", .liqueurs, true),
        ("Coffee Liqueur", .liqueurs, true),
        ("Amaretto", .liqueurs, true),
        ("Maraschino Liqueur", .liqueurs, true),
        ("Green Chartreuse", .liqueurs, true),
        ("Amaro Nonino", .liqueurs, true),
        ("Absinthe", .liqueurs, true),
        ("Angostura Bitters", .bitters, true),
        ("Peychaud's Bitters", .bitters, true),
        ("Simple Syrup", .syrups, true),
        ("Demerara Syrup", .syrups, true),
        ("Honey Syrup", .syrups, true),
        ("Raspberry Syrup", .syrups, true),
        ("Orgeat", .syrups, true),
        ("Lime Juice", .juices, true),
        ("Lemon Juice", .juices, true),
        ("Cranberry Juice", .juices, true),
        ("Grapefruit Juice", .juices, true),
        ("Soda Water", .mixers, true),
        ("Ginger Beer", .mixers, true),
        ("Grapefruit Soda", .mixers, true),
        ("Espresso", .mixers, true),
        ("Hot Coffee", .mixers, true),
        ("Mint Leaves", .produce, true),
        ("Egg White", .dairy, true),
        ("Sugar Cube", .other, true),
    ]

    static func demoInventoryRows(arguments: [String]) -> [(String, InventoryCategory, Bool)] {
        if LaunchConfiguration.appStoreScreenshots(arguments: arguments) {
            return appStoreScreenshotInventory
        }
        return demoInventory
    }

    /// Small starter bar used for demos and screenshots (debug builds only).
    private static func seedDemoInventory(in context: ModelContext, arguments: [String]) {
        for (name, category, inStock) in demoInventoryRows(arguments: arguments) {
            context.insert(InventoryItem(name: name, category: category, isInStock: inStock))
        }
    }
    #endif

    private struct SeedLine {
        let name: String
        let amount: Double
        let unit: String
        let isOptional: Bool
        let note: String?

        init(_ name: String, _ amount: Double, _ unit: String, optional: Bool = false, note: String? = nil) {
            self.name = name
            self.amount = amount
            self.unit = unit
            self.isOptional = optional
            self.note = note
        }
    }

    private struct SeedRecipe {
        let name: String
        let glass: String
        let method: String
        let instructions: String
        let garnish: String?
        let tags: [String]
        let lines: [SeedLine]
    }

    private static let houseRecipes: [SeedRecipe] = [
        SeedRecipe(
            name: "Martini", glass: "Martini", method: "Stirred",
            instructions: "Add gin and vermouth to a mixing glass filled with ice. Stir until well chilled, about 20 seconds. Strain into a chilled martini glass. Express a lemon twist over the surface, or garnish with olives.",
            garnish: "Lemon twist or olives",
            tags: ["gin", "stirred", "spirit-forward", "classic", "up"],
            lines: [
                SeedLine("London Dry Gin", 2.5, "oz"),
                SeedLine("Dry Vermouth", 0.5, "oz"),
                SeedLine("Orange Bitters", 1, "dashes", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Add gin, Campari and sweet vermouth to a mixing glass with ice. Stir until chilled. Strain over a large ice cube in a rocks glass. Garnish with an orange twist.",
            garnish: "Orange twist",
            tags: ["gin", "bitter", "stirred", "classic", "equal parts"],
            lines: [
                SeedLine("Gin", 1, "oz"),
                SeedLine("Campari", 1, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz"),
                SeedLine("Orange Twist", 1, "twist", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Old Fashioned", glass: "Old Fashioned", method: "Built",
            instructions: "Place the sugar cube in a rocks glass and saturate with bitters. Muddle until dissolved. Add bourbon and a large ice cube, then stir briefly to chill and dilute. Express an orange twist over the top.",
            garnish: "Orange twist",
            tags: ["bourbon", "whiskey", "stirred", "classic", "spirit-forward"],
            lines: [
                SeedLine("Sugar Cube", 1, "cube"),
                SeedLine("Angostura Bitters", 3, "dashes"),
                SeedLine("Bourbon", 2, "oz"),
                SeedLine("Orange Twist", 1, "twist", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Manhattan", glass: "Coupe", method: "Stirred",
            instructions: "Add rye, sweet vermouth and bitters to a mixing glass with ice. Stir until well chilled. Strain into a chilled coupe. Garnish with a cocktail cherry.",
            garnish: "Cocktail cherry",
            tags: ["rye", "whiskey", "stirred", "classic", "up"],
            lines: [
                SeedLine("Rye Whiskey", 2, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz"),
                SeedLine("Angostura Bitters", 2, "dashes"),
                SeedLine("Maraschino Cherry", 1, "each", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Margarita", glass: "Rocks", method: "Shaken",
            instructions: "Shake tequila, lime juice and orange liqueur with ice until chilled. Strain over fresh ice in a salt-rimmed rocks glass (rim optional). Garnish with a lime wedge.",
            garnish: "Lime wedge, salt rim (optional)",
            tags: ["tequila", "shaken", "sour", "classic", "citrus"],
            lines: [
                SeedLine("Tequila", 2, "oz"),
                SeedLine("Lime Juice", 1, "oz"),
                SeedLine("Orange Liqueur", 1, "oz"),
                SeedLine("Salt", 1, "pinch", optional: true),
                SeedLine("Lime Wedge", 1, "wedge", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Daiquiri", glass: "Coupe", method: "Shaken",
            instructions: "Shake rum, lime juice and simple syrup with ice until well chilled. Double-strain into a chilled coupe. No garnish needed.",
            garnish: nil,
            tags: ["rum", "shaken", "sour", "classic", "citrus"],
            lines: [
                SeedLine("White Rum", 2, "oz"),
                SeedLine("Lime Juice", 1, "oz"),
                SeedLine("Simple Syrup", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mojito", glass: "Highball", method: "Built",
            instructions: "Gently muddle mint with lime juice and simple syrup in a highball glass — bruise, don't shred. Add rum and fill with crushed ice. Top with soda and stir briefly. Garnish with a mint sprig.",
            garnish: "Mint sprig",
            tags: ["rum", "built", "refreshing", "classic", "mint"],
            lines: [
                SeedLine("Mint Leaves", 8, "leaf"),
                SeedLine("White Rum", 2, "oz"),
                SeedLine("Lime Juice", 0.75, "oz"),
                SeedLine("Simple Syrup", 0.75, "oz"),
                SeedLine("Soda Water", 2, "oz", note: "to top"),
            ]
        ),
        SeedRecipe(
            name: "Whiskey Sour", glass: "Rocks", method: "Shaken",
            instructions: "Shake bourbon, lemon juice, syrup and egg white (if using) without ice for 10 seconds, then add ice and shake hard. Strain over fresh ice. Garnish with a cherry or lemon wheel.",
            garnish: "Cherry or lemon wheel",
            tags: ["bourbon", "whiskey", "shaken", "sour", "classic"],
            lines: [
                SeedLine("Bourbon", 2, "oz"),
                SeedLine("Lemon Juice", 0.75, "oz"),
                SeedLine("Simple Syrup", 0.75, "oz"),
                SeedLine("Egg White", 1, "each", optional: true),
                SeedLine("Angostura Bitters", 3, "dashes", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Cosmopolitan", glass: "Martini", method: "Shaken",
            instructions: "Shake vodka, orange liqueur, lime and cranberry with ice until well chilled. Double-strain into a chilled martini glass. Garnish with an orange twist.",
            garnish: "Orange twist",
            tags: ["vodka", "shaken", "sour", "modern classic", "citrus"],
            lines: [
                SeedLine("Citrus Vodka", 1.5, "oz"),
                SeedLine("Orange Liqueur", 1, "oz"),
                SeedLine("Lime Juice", 0.5, "oz"),
                SeedLine("Cranberry Juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Moscow Mule", glass: "Copper Mug", method: "Built",
            instructions: "Fill a copper mug with ice. Add vodka and lime juice, then top with ginger beer. Stir gently and garnish with a lime wedge.",
            garnish: "Lime wedge",
            tags: ["vodka", "built", "refreshing", "ginger", "classic"],
            lines: [
                SeedLine("Vodka", 2, "oz"),
                SeedLine("Ginger Beer", 4, "oz", note: "to top"),
                SeedLine("Lime Juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Aperol Spritz", glass: "Wine", method: "Built",
            instructions: "Fill a wine glass with ice. Add prosecco, then Aperol, then a splash of soda. Stir once and garnish with an orange slice.",
            garnish: "Orange slice",
            tags: ["aperitivo", "built", "refreshing", "bubbly", "low abv"],
            lines: [
                SeedLine("Prosecco", 3, "oz"),
                SeedLine("Aperol", 2, "oz"),
                SeedLine("Soda Water", 1, "oz"),
                SeedLine("Orange Slice", 1, "slice", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Espresso Martini", glass: "Coupe", method: "Shaken",
            instructions: "Shake vodka, coffee liqueur, fresh espresso and syrup hard with ice. Double-strain into a chilled coupe. Garnish with three coffee beans.",
            garnish: "Three coffee beans",
            tags: ["vodka", "shaken", "coffee", "modern classic"],
            lines: [
                SeedLine("Vodka", 2, "oz"),
                SeedLine("Coffee Liqueur", 1, "oz"),
                SeedLine("Espresso", 1, "oz"),
                SeedLine("Simple Syrup", 0.25, "oz", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Sidecar", glass: "Coupe", method: "Shaken",
            instructions: "Shake cognac, orange liqueur and lemon juice with ice until chilled. Double-strain into a chilled coupe (sugar rim optional).",
            garnish: "Sugar rim (optional)",
            tags: ["cognac", "brandy", "shaken", "sour", "classic"],
            lines: [
                SeedLine("Cognac", 2, "oz"),
                SeedLine("Orange Liqueur", 1, "oz"),
                SeedLine("Lemon Juice", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Boulevardier", glass: "Rocks", method: "Stirred",
            instructions: "Stir bourbon, Campari and sweet vermouth with ice until chilled. Strain over a large cube in a rocks glass. Garnish with an orange twist.",
            garnish: "Orange twist",
            tags: ["bourbon", "bitter", "stirred", "classic"],
            lines: [
                SeedLine("Bourbon", 1.5, "oz"),
                SeedLine("Campari", 1, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz"),
                SeedLine("Orange Twist", 1, "twist", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Sazerac", glass: "Old Fashioned", method: "Stirred",
            instructions: "Rinse a chilled rocks glass with absinthe and discard the excess. Stir rye, sugar and Peychaud's with ice, then strain into the rinsed glass. Express a lemon peel over the surface.",
            garnish: "Lemon peel",
            tags: ["rye", "whiskey", "stirred", "classic", "spirit-forward"],
            lines: [
                SeedLine("Absinthe", 1, "rinse"),
                SeedLine("Sugar Cube", 1, "cube"),
                SeedLine("Peychaud's Bitters", 3, "dashes"),
                SeedLine("Rye Whiskey", 2, "oz"),
                SeedLine("Lemon Twist", 1, "twist", optional: true),
            ]
        ),
        SeedRecipe(
            name: "French 75", glass: "Flute", method: "Shaken",
            instructions: "Shake gin, lemon juice and simple syrup with ice. Strain into a flute and top with champagne. Garnish with a lemon twist.",
            garnish: "Lemon twist",
            tags: ["gin", "bubbly", "shaken", "classic", "citrus"],
            lines: [
                SeedLine("Gin", 1, "oz"),
                SeedLine("Lemon Juice", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Champagne", 2, "oz", note: "to top"),
            ]
        ),
        SeedRecipe(
            name: "Mai Tai", glass: "Rocks", method: "Shaken",
            instructions: "Shake both rums, lime juice, curaçao and orgeat with ice. Strain over crushed ice in a rocks glass. Garnish with a spent lime half and a mint sprig.",
            garnish: "Lime shell and mint sprig",
            tags: ["rum", "tiki", "shaken", "classic"],
            lines: [
                SeedLine("White Rum", 1, "oz"),
                SeedLine("Dark Rum", 1, "oz"),
                SeedLine("Lime Juice", 0.75, "oz"),
                SeedLine("Orange Liqueur", 0.5, "oz"),
                SeedLine("Orgeat", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Tom Collins", glass: "Collins", method: "Built",
            instructions: "Shake gin, lemon juice and syrup with ice (or build directly). Strain into a Collins glass over fresh ice and top with soda. Garnish with a lemon wheel.",
            garnish: "Lemon wheel",
            tags: ["gin", "built", "refreshing", "classic", "citrus"],
            lines: [
                SeedLine("Gin", 2, "oz"),
                SeedLine("Lemon Juice", 1, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Soda Water", 2, "oz", note: "to top"),
            ]
        ),
        SeedRecipe(
            name: "Gimlet", glass: "Coupe", method: "Shaken",
            instructions: "Shake gin, lime juice and simple syrup with ice until well chilled. Double-strain into a chilled coupe. Garnish with a lime wheel.",
            garnish: "Lime wheel",
            tags: ["gin", "shaken", "sour", "classic", "citrus"],
            lines: [
                SeedLine("Gin", 2, "oz"),
                SeedLine("Lime Juice", 0.75, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Aviation", glass: "Coupe", method: "Shaken",
            instructions: "Shake gin, maraschino, lemon juice and crème de violette with ice. Double-strain into a chilled coupe. Garnish with a cherry.",
            garnish: "Cherry",
            tags: ["gin", "shaken", "sour", "classic"],
            lines: [
                SeedLine("Gin", 1.5, "oz"),
                SeedLine("Maraschino Liqueur", 0.5, "oz"),
                SeedLine("Lemon Juice", 0.5, "oz"),
                SeedLine("Crème de Violette", 0.25, "oz", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Paper Plane", glass: "Coupe", method: "Shaken",
            instructions: "Shake bourbon, Aperol, amaro and lemon juice with ice until chilled. Double-strain into a chilled coupe. No garnish.",
            garnish: nil,
            tags: ["bourbon", "shaken", "modern classic", "equal parts"],
            lines: [
                SeedLine("Bourbon", 0.75, "oz"),
                SeedLine("Aperol", 0.75, "oz"),
                SeedLine("Amaro Nonino", 0.75, "oz"),
                SeedLine("Lemon Juice", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Clover Club", glass: "Coupe", method: "Shaken",
            instructions: "Dry-shake gin, raspberry syrup, lemon juice and egg white, then shake with ice. Double-strain into a chilled coupe.",
            garnish: "Three raspberries",
            tags: ["gin", "shaken", "sour", "classic"],
            lines: [
                SeedLine("Gin", 1.5, "oz"),
                SeedLine("Raspberry Syrup", 0.5, "oz"),
                SeedLine("Lemon Juice", 0.5, "oz"),
                SeedLine("Egg White", 1, "each"),
            ]
        ),
        SeedRecipe(
            name: "Dark 'n' Stormy", glass: "Highball", method: "Built",
            instructions: "Fill a highball with ice. Add ginger beer, then float dark rum on top. Garnish with a lime wedge.",
            garnish: "Lime wedge",
            tags: ["rum", "built", "refreshing", "ginger"],
            lines: [
                SeedLine("Dark Rum", 2, "oz"),
                SeedLine("Ginger Beer", 4, "oz", note: "to top"),
                SeedLine("Lime Wedge", 1, "wedge", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Paloma", glass: "Highball", method: "Built",
            instructions: "Build in a salt-rimmed (optional) highball over ice: tequila, lime juice, then top with grapefruit soda. Garnish with a lime wedge.",
            garnish: "Lime wedge, salt rim (optional)",
            tags: ["tequila", "built", "refreshing", "citrus"],
            lines: [
                SeedLine("Tequila", 2, "oz"),
                SeedLine("Grapefruit Soda", 4, "oz", note: "to top"),
                SeedLine("Lime Juice", 0.5, "oz"),
                SeedLine("Salt", 1, "pinch", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Bee's Knees", glass: "Coupe", method: "Shaken",
            instructions: "Shake gin, honey syrup and lemon juice with ice until chilled. Double-strain into a chilled coupe.",
            garnish: "Lemon twist",
            tags: ["gin", "shaken", "sour", "classic", "honey"],
            lines: [
                SeedLine("Gin", 2, "oz"),
                SeedLine("Honey Syrup", 0.75, "oz"),
                SeedLine("Lemon Juice", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Corpse Reviver #2", glass: "Coupe", method: "Shaken",
            instructions: "Shake gin, orange liqueur, Lillet and lemon juice with ice. Strain into an absinthe-rinsed coupe (dash optional). Garnish with an orange peel.",
            garnish: "Orange peel",
            tags: ["gin", "shaken", "sour", "classic", "equal parts"],
            lines: [
                SeedLine("Gin", 0.75, "oz"),
                SeedLine("Orange Liqueur", 0.75, "oz"),
                SeedLine("Lillet Blanc", 0.75, "oz"),
                SeedLine("Lemon Juice", 0.75, "oz"),
                SeedLine("Absinthe", 1, "dashes", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Last Word", glass: "Coupe", method: "Shaken",
            instructions: "Shake gin, green Chartreuse, maraschino and lime juice with ice. Double-strain into a chilled coupe.",
            garnish: nil,
            tags: ["gin", "shaken", "equal parts", "classic", "herbal"],
            lines: [
                SeedLine("Gin", 0.75, "oz"),
                SeedLine("Green Chartreuse", 0.75, "oz"),
                SeedLine("Maraschino Liqueur", 0.75, "oz"),
                SeedLine("Lime Juice", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mint Julep", glass: "Julep Cup", method: "Built",
            instructions: "Gently muddle mint with simple syrup in a julep cup. Add bourbon and fill with crushed ice, churning until the cup frosts. Top with more crushed ice and a big mint bouquet.",
            garnish: "Mint bouquet",
            tags: ["bourbon", "built", "refreshing", "mint", "classic"],
            lines: [
                SeedLine("Mint Leaves", 8, "leaf"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Bourbon", 2.5, "oz"),
                SeedLine("Crushed Ice", 1, "scoop", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Amaretto Sour", glass: "Rocks", method: "Shaken",
            instructions: "Shake amaretto, lemon juice, syrup and egg white (if using) hard with ice. Strain over fresh ice. Garnish with a cherry and lemon twist.",
            garnish: "Cherry and lemon twist",
            tags: ["amaretto", "shaken", "sour", "sweet"],
            lines: [
                SeedLine("Amaretto", 1.5, "oz"),
                SeedLine("Lemon Juice", 0.75, "oz"),
                SeedLine("Simple Syrup", 0.25, "oz"),
                SeedLine("Egg White", 1, "each", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Hemingway Daiquiri", glass: "Coupe", method: "Shaken",
            instructions: "Shake rum, maraschino, grapefruit and lime juice with ice until chilled. Double-strain into a chilled coupe. Served dry — no sugar, as Papa wanted.",
            garnish: nil,
            tags: ["rum", "shaken", "sour", "classic", "citrus"],
            lines: [
                SeedLine("White Rum", 2, "oz"),
                SeedLine("Maraschino Liqueur", 0.5, "oz"),
                SeedLine("Grapefruit Juice", 0.75, "oz"),
                SeedLine("Lime Juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Irish Coffee", glass: "Irish Coffee", method: "Built",
            instructions: "Warm a glass mug. Add whiskey and syrup, then hot coffee and stir. Float lightly whipped cream over the back of a warm spoon.",
            garnish: "Lightly whipped cream float",
            tags: ["whiskey", "coffee", "hot", "classic"],
            lines: [
                SeedLine("Irish Whiskey", 1.5, "oz"),
                SeedLine("Hot Coffee", 4, "oz", note: "to top"),
                SeedLine("Demerara Syrup", 0.5, "oz"),
                SeedLine("Cream", 1, "oz", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Americano", glass: "Rocks", method: "Built",
            instructions: "Pour Campari and vermouth over ice. Add soda and stir gently.",
            garnish: "Orange slice",
            tags: ["aperitivo", "bitter", "bubbly", "classic"],
            lines: [
                SeedLine("Campari", 1, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz"),
                SeedLine("Soda Water", 2, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Black Russian", glass: "Rocks", method: "Built",
            instructions: "Stir the vodka and coffee liqueur together over fresh ice.",
            garnish: nil,
            tags: ["vodka", "coffee", "classic", "spirit-forward"],
            lines: [
                SeedLine("Vodka", 2, "oz"),
                SeedLine("Coffee Liqueur", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "White Russian", glass: "Rocks", method: "Built",
            instructions: "Combine vodka and coffee liqueur over ice, then add cream and stir to taste.",
            garnish: nil,
            tags: ["vodka", "coffee", "cream", "classic"],
            lines: [
                SeedLine("Vodka", 2, "oz"),
                SeedLine("Coffee Liqueur", 1, "oz"),
                SeedLine("Cream", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Bellini", glass: "Flute", method: "Built",
            instructions: "Pour the peach puree into a chilled flute. Slowly add prosecco and gently combine.",
            garnish: nil,
            tags: ["brunch", "sparkling", "fruit", "classic"],
            lines: [
                SeedLine("Peach Puree", 2, "oz"),
                SeedLine("Prosecco", 4, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mimosa", glass: "Flute", method: "Built",
            instructions: "Combine chilled orange juice and sparkling wine in a flute just before serving.",
            garnish: nil,
            tags: ["brunch", "sparkling", "citrus", "classic"],
            lines: [
                SeedLine("Orange Juice", 2.5, "oz"),
                SeedLine("Champagne", 2.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Cuba Libre", glass: "Highball", method: "Built",
            instructions: "Fill the glass with ice, add rum and lime juice, then pour in cola and stir once.",
            garnish: "Lime wedge",
            tags: ["rum", "refreshing", "highball", "classic"],
            lines: [
                SeedLine("White Rum", 2, "oz"),
                SeedLine("Lime Juice", 0.5, "oz"),
                SeedLine("Cola", 4, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Gin and Tonic", glass: "Highball", method: "Built",
            instructions: "Add gin to a glass of ice and top with cold tonic. Give it a gentle stir.",
            garnish: "Lime wedge",
            tags: ["gin", "highball", "bubbly", "classic"],
            lines: [
                SeedLine("Gin", 2, "oz"),
                SeedLine("Tonic Water", 4, "oz"),
            ]
        ),
        SeedRecipe(
            name: "French Connection", glass: "Rocks", method: "Built",
            instructions: "Pour cognac and amaretto over ice and stir briefly to chill.",
            garnish: nil,
            tags: ["cognac", "amaretto", "classic", "spirit-forward"],
            lines: [
                SeedLine("Cognac", 1.5, "oz"),
                SeedLine("Amaretto", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Godfather", glass: "Rocks", method: "Built",
            instructions: "Stir Scotch and amaretto in a rocks glass with a large cube.",
            garnish: nil,
            tags: ["scotch", "whiskey", "classic", "spirit-forward"],
            lines: [
                SeedLine("Scotch Whisky", 2, "oz"),
                SeedLine("Amaretto", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Rusty Nail", glass: "Rocks", method: "Stirred",
            instructions: "Stir Scotch and Drambuie with ice, then serve over a fresh cube.",
            garnish: "Lemon twist",
            tags: ["scotch", "whiskey", "classic", "spirit-forward"],
            lines: [
                SeedLine("Scotch Whisky", 2, "oz"),
                SeedLine("Drambuie", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Kir Royale", glass: "Flute", method: "Built",
            instructions: "Add the cassis to a chilled flute and gently top with champagne.",
            garnish: nil,
            tags: ["sparkling", "fruit", "aperitivo", "classic"],
            lines: [
                SeedLine("Crème de Cassis", 0.5, "oz"),
                SeedLine("Champagne", 4, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Sea Breeze", glass: "Highball", method: "Built",
            instructions: "Build vodka and both juices in a tall glass over ice and stir.",
            garnish: "Lime wedge",
            tags: ["vodka", "fruit", "refreshing", "classic"],
            lines: [
                SeedLine("Vodka", 1.5, "oz"),
                SeedLine("Cranberry Juice", 3, "oz"),
                SeedLine("Grapefruit Juice", 1.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Cape Codder", glass: "Highball", method: "Built",
            instructions: "Pour vodka and cranberry juice over ice and finish with a squeeze of lime.",
            garnish: "Lime wedge",
            tags: ["vodka", "fruit", "highball", "classic"],
            lines: [
                SeedLine("Vodka", 1.5, "oz"),
                SeedLine("Cranberry Juice", 4, "oz"),
                SeedLine("Lime Juice", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Greyhound", glass: "Highball", method: "Built",
            instructions: "Combine vodka and chilled grapefruit juice over ice and stir.",
            garnish: "Grapefruit slice",
            tags: ["vodka", "citrus", "refreshing", "classic"],
            lines: [
                SeedLine("Vodka", 1.5, "oz"),
                SeedLine("Grapefruit Juice", 4, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Screwdriver", glass: "Highball", method: "Built",
            instructions: "Build vodka and orange juice over ice and stir until cold.",
            garnish: "Orange slice",
            tags: ["vodka", "brunch", "citrus", "classic"],
            lines: [
                SeedLine("Vodka", 1.5, "oz"),
                SeedLine("Orange Juice", 4, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Tequila Sunrise", glass: "Highball", method: "Built",
            instructions: "Pour tequila and orange juice over ice. Add grenadine slowly down the inside of the glass and leave the color layered.",
            garnish: "Orange slice",
            tags: ["tequila", "fruit", "highball", "classic"],
            lines: [
                SeedLine("Tequila", 1.5, "oz"),
                SeedLine("Orange Juice", 4, "oz"),
                SeedLine("Grenadine", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Shirley Temple", glass: "Highball", method: "Built",
            instructions: "Combine ginger ale, grenadine and lime in an ice-filled glass. Stir briefly.",
            garnish: "Cherry",
            tags: ["non-alcoholic", "zero proof", "mocktail", "fruit", "classic"],
            lines: [
                SeedLine("Alcohol-Free Ginger Ale", 5, "oz"),
                SeedLine("Grenadine", 0.5, "oz"),
                SeedLine("Lime Juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Roy Rogers", glass: "Highball", method: "Built",
            instructions: "Pour cola over ice and stir in grenadine.",
            garnish: "Cherry",
            tags: ["non-alcoholic", "zero proof", "mocktail", "classic"],
            lines: [
                SeedLine("Cola", 5, "oz"),
                SeedLine("Grenadine", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Cucumber Lime Cooler", glass: "Highball", method: "Built",
            instructions: "Press the cucumber slices gently in a glass. Add lime juice, syrup and ice, then top with soda.",
            garnish: "Cucumber slice",
            tags: ["non-alcoholic", "zero proof", "mocktail", "refreshing"],
            lines: [
                SeedLine("Cucumber", 4, "slice"),
                SeedLine("Lime Juice", 0.75, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Soda Water", 4, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Pineapple Coconut Cooler", glass: "Highball", method: "Shaken",
            instructions: "Shake pineapple juice, coconut cream and lime with ice, then pour over fresh ice.",
            garnish: "Pineapple wedge",
            tags: ["non-alcoholic", "zero proof", "mocktail", "tropical"],
            lines: [
                SeedLine("Pineapple Juice", 3, "oz"),
                SeedLine("Coconut Cream", 1, "oz"),
                SeedLine("Lime Juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Grapefruit Rosemary Fizz", glass: "Highball", method: "Built",
            instructions: "Gently press rosemary into the syrup. Add grapefruit juice and ice, then finish with soda.",
            garnish: "Rosemary sprig",
            tags: ["non-alcoholic", "zero proof", "mocktail", "citrus"],
            lines: [
                SeedLine("Rosemary", 1, "sprig"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Grapefruit Juice", 3, "oz"),
                SeedLine("Soda Water", 3, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Cranberry Orange Sparkler", glass: "Wine", method: "Built",
            instructions: "Combine both juices over ice and add sparkling water just before serving.",
            garnish: "Orange slice",
            tags: ["non-alcoholic", "zero proof", "mocktail", "fruit"],
            lines: [
                SeedLine("Cranberry Juice", 2, "oz"),
                SeedLine("Orange Juice", 2, "oz"),
                SeedLine("Soda Water", 3, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mint Apple Fizz", glass: "Highball", method: "Built",
            instructions: "Press the mint lightly with lime juice, add apple juice and ice, then top with soda.",
            garnish: "Mint sprig",
            tags: ["non-alcoholic", "zero proof", "mocktail", "refreshing"],
            lines: [
                SeedLine("Mint Leaves", 5, "leaf"),
                SeedLine("Lime Juice", 0.5, "oz"),
                SeedLine("Apple Juice", 3, "oz"),
                SeedLine("Soda Water", 3, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Peach Iced Tea", glass: "Highball", method: "Built",
            instructions: "Stir peach puree into chilled black tea with lemon juice and syrup. Serve over ice.",
            garnish: "Lemon wheel",
            tags: ["non-alcoholic", "zero proof", "tea", "refreshing"],
            lines: [
                SeedLine("Chilled Black Tea", 5, "oz"),
                SeedLine("Peach Puree", 1.5, "oz"),
                SeedLine("Lemon Juice", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Honey Lemon Iced Tea", glass: "Highball", method: "Built",
            instructions: "Dissolve honey in a little warm tea. Add the remaining chilled tea and lemon juice, then pour over ice.",
            garnish: "Lemon wheel",
            tags: ["non-alcoholic", "zero proof", "tea", "citrus"],
            lines: [
                SeedLine("Chilled Black Tea", 5, "oz"),
                SeedLine("Honey", 1, "barspoon"),
                SeedLine("Lemon Juice", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Orange Cold Brew Tonic", glass: "Highball", method: "Built",
            instructions: "Fill the glass with ice, add tonic and orange juice, then slowly pour in cold brew.",
            garnish: nil,
            tags: ["non-alcoholic", "zero proof", "coffee", "bitter"],
            lines: [
                SeedLine("Tonic Water", 3, "oz"),
                SeedLine("Orange Juice", 1, "oz"),
                SeedLine("Cold Brew Coffee", 2, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Maple Iced Latte", glass: "Highball", method: "Built",
            instructions: "Stir maple syrup into espresso and pour over ice. Add milk and mix.",
            garnish: nil,
            tags: ["non-alcoholic", "zero proof", "coffee", "sweet"],
            lines: [
                SeedLine("Espresso", 2, "oz"),
                SeedLine("Maple Syrup", 0.5, "oz"),
                SeedLine("Milk", 5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Cinnamon Hot Cocoa", glass: "Mug", method: "Built",
            instructions: "Whisk cocoa and cinnamon into warm milk. Sweeten with maple syrup and heat until steaming, not boiling.",
            garnish: nil,
            tags: ["non-alcoholic", "zero proof", "cocoa", "hot"],
            lines: [
                SeedLine("Milk", 6, "oz"),
                SeedLine("Cocoa Powder", 2, "barspoon"),
                SeedLine("Ground Cinnamon", 1, "pinch"),
                SeedLine("Maple Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mango Yogurt Smoothie", glass: "Highball", method: "Blended",
            instructions: "Blend the mango, yogurt and milk until smooth. Serve immediately.",
            garnish: nil,
            tags: ["non-alcoholic", "zero proof", "smoothie", "fruit"],
            lines: [
                SeedLine("Mango Chunks", 4, "oz"),
                SeedLine("Plain Yogurt", 3, "oz"),
                SeedLine("Milk", 2, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Banana Cocoa Shake", glass: "Highball", method: "Blended",
            instructions: "Blend banana, milk, cocoa and ice until creamy.",
            garnish: nil,
            tags: ["non-alcoholic", "zero proof", "milkshake", "cocoa"],
            lines: [
                SeedLine("Banana", 1, "each"),
                SeedLine("Milk", 6, "oz"),
                SeedLine("Cocoa Powder", 2, "barspoon"),
                SeedLine("Ice", 1, "scoop"),
            ]
        ),
        SeedRecipe(
            name: "Berry Oat Smoothie", glass: "Highball", method: "Blended",
            instructions: "Blend berries, oat milk, oats and ice until the mixture is smooth.",
            garnish: nil,
            tags: ["non-alcoholic", "zero proof", "smoothie", "fruit"],
            lines: [
                SeedLine("Mixed Berries", 4, "oz"),
                SeedLine("Oat Milk", 5, "oz"),
                SeedLine("Rolled Oats", 2, "barspoon"),
                SeedLine("Ice", 1, "scoop"),
            ]
        ),
        SeedRecipe(
            name: "Hibiscus Berry Punch", glass: "Highball", method: "Built",
            instructions: "Mix chilled hibiscus tea, cranberry juice and syrup in a glass of ice. Top with soda and stir.",
            garnish: "Fresh berries",
            tags: ["non-alcoholic", "zero proof", "punch", "fruit"],
            lines: [
                SeedLine("Chilled Hibiscus Tea", 3, "oz"),
                SeedLine("Cranberry Juice", 2, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Soda Water", 2, "oz"),
            ]
        ),
    ]

    // BEGIN GENERATED BAR ASSISTANT FACTUAL CATALOG
    // Generated by scripts/import_bar_assistant_catalog.py; do not edit.
    static let importedCatalogLicense = """
    MIT License

    Copyright (c) 2026 Bar Assistant

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
    """
    private static let importedRecipes0: [SeedRecipe] = [
        SeedRecipe(
            name: "100 Year Old Cigar", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Absinthe", 2.5, "ml"),
                SeedLine("Brown Rum", 50, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Bénédictine", 15, "ml"),
                SeedLine("Cynar", 15, "ml"),
                SeedLine("Islay Scotch Whiskey", 5, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "1934 Cosmo", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Raspberry Syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "2 to 2", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Aperol", 45, "ml"),
                SeedLine("Absinthe", 30, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "20th Century", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Crème de Cacao (White)", 22.5, "ml"),
                SeedLine("Lillet Blanc", 22.5, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "212", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Reposado", 60, "ml"),
                SeedLine("Aperol", 30, "ml"),
                SeedLine("Grapefruit juice", 60, "ml"),
                SeedLine("Club soda", 0, "topUp", optional: true),
            ]
        ),
        SeedRecipe(
            name: "21st and 1/4 Century", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Coconut Rum", 1.5, "oz"),
                SeedLine("Cocchi Aperitivo Americano", 1, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Gentian Liqueur", 0.5, "oz"),
                SeedLine("Crème de Cacao (White)", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "7 Long Years", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 1, "oz"),
                SeedLine("Ancho Reyes", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pineapple juice", 0.75, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Agave Syrup", 22.5, "ml"),
                SeedLine("Sesame oil", 7, "drop", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "8 Amaro Sazerac", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Amaro Meletti", 7.5, "ml"),
                SeedLine("Aperol", 7.5, "ml"),
                SeedLine("Amaro Lazzaroni", 7.5, "ml"),
                SeedLine("Amaro Ramazzotti", 7.5, "ml"),
                SeedLine("Campari", 7.5, "ml"),
                SeedLine("Amaro CioCiaro", 7.5, "ml"),
                SeedLine("Amaro Montenegro", 7.5, "ml"),
                SeedLine("Amaro Sibilla", 7.5, "ml"),
                SeedLine("Peychauds Bitters", 4, "dash"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "A Serious Man", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 25, "ml"),
                SeedLine("Suze", 25, "ml"),
                SeedLine("Lillet Blanc", 25, "ml"),
                SeedLine("Elixir Végétal de la Grande-Chartreuse", 2.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Absent Stars", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rhum agricole", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
                SeedLine("Apricot Brandy", 15, "ml"),
                SeedLine("Saline solution", 5, "drop"),
                SeedLine("Grapefruit bitters", 10, "drop"),
            ]
        ),
        SeedRecipe(
            name: "Absinthe Colada", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Absinthe", 30, "ml"),
                SeedLine("Rhum agricole", 15, "ml"),
                SeedLine("Coconut Syrup", 22.5, "ml"),
                SeedLine("Crème de menthe", 1, "barspoon"),
                SeedLine("Pineapple juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Absinthe Frappé", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Absinthe", 45, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Club soda", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Absinthe Old Fashioned", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Absinthe", 45, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Peychauds Bitters", 4, "dash"),
                SeedLine("Simple Syrup", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Adonis", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Sherry", 60, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Affinity", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 30, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Dry Vermouth", 30, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "After All Imperial", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Apple Brandy", 45, "ml"),
                SeedLine("Peach liqueur", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Champagne", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Airbag Cocktail", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila Reposado", 1, "oz"),
                SeedLine("Arrack", 0.5, "oz"),
                SeedLine("Mezcal", 0.5, "oz"),
                SeedLine("Sweet Vermouth", 0.75, "oz"),
                SeedLine("Allspice dram", 0.25, "oz"),
                SeedLine("Bénédictine", 0.25, "oz"),
                SeedLine("Angostura cocoa bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Airmail", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 45, "ml"),
                SeedLine("Champagne", 30, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Alabama Slammer", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 1, "part"),
                SeedLine("Sloe Gin", 0.75, "part"),
                SeedLine("Southern Comfort", 1, "part"),
                SeedLine("Orange juice", 4, "part"),
                SeedLine("Grenadine Syrup", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Alabazam", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cognac", 60, "ml"),
                SeedLine("Triple Sec", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Alaska", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Yellow Chartreuse", 15, "ml"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Alchemystique", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Blended Scotch Whisky", 45, "ml"),
                SeedLine("Amaro Lucano", 30, "ml"),
                SeedLine("Coconut water", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Alexander", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cognac", 30, "ml"),
                SeedLine("Crème de Cacao (Dark)", 30, "ml"),
                SeedLine("Cream", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Algonquin", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 45, "ml"),
                SeedLine("Vermouth Bianco", 22.5, "ml"),
                SeedLine("Pineapple Syrup", 22.5, "ml"),
                SeedLine("Peychauds Bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Amalfi Frappe", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Limoncello", 1.5, "oz"),
                SeedLine("Lemon juice", 1, "oz"),
                SeedLine("Strega", 0.75, "oz"),
                SeedLine("Simple Syrup", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Bitters", 3, "dash", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Amaretto Sour (Jeffrey Morgenthaler)", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Amaretto", 45, "ml"),
                SeedLine("Cask-Proof Whiskey", 22.5, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 1, "barspoon"),
                SeedLine("Egg White", 15, "ml", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Amari Palmer", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Cynar", 1, "oz"),
                SeedLine("Amaro Montenegro", 1, "oz"),
                SeedLine("Italicus Rosolio di Bergamotto", 1, "oz"),
                SeedLine("Demerara Syrup", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Amaro Highball", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Amaro Montenegro", 45, "ml"),
                SeedLine("Mezcal", 15, "ml"),
                SeedLine("Cynar", 7.5, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Agave Syrup", 15, "ml"),
                SeedLine("Club soda", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Amoxicillin", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Scotch whiskey", 60, "ml"),
                SeedLine("Yellow Chartreuse", 15, "ml"),
                SeedLine("Ginger syrup", 7.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Ancho Problem", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Ancho Reyes", 30, "ml"),
                SeedLine("Tequila Blanco", 30, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Demerara Syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Andalusian Buck", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Sherry", 30, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Simple Syrup", 1, "barspoon"),
                SeedLine("Ginger beer", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Angel Face", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Apricot Brandy", 30, "ml"),
                SeedLine("Apple Brandy", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Angie", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Passionfruit syrup", 0.75, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("St-Germain", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Anna’s Revenge", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 1.25, "oz"),
                SeedLine("Lemon juice", 1, "oz"),
                SeedLine("Amaro Montenegro", 0.5, "oz"),
                SeedLine("Strega", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Apapacho Café", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 22.5, "ml"),
                SeedLine("Sweet Vermouth", 7.5, "ml"),
                SeedLine("Simple Syrup", 30, "ml"),
                SeedLine("Coffee", 45, "ml"),
                SeedLine("Cream", 45, "ml"),
            ]
        ),
        SeedRecipe(
            name: "APB Melrose Gin & Tonic", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Tonic", 45, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Apèro Spritz", glass: "Wine", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pisco", 15, "ml"),
                SeedLine("Prosecco", 90, "ml"),
                SeedLine("Aperol", 30, "ml"),
                SeedLine("Rose syrup", 7.5, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Appetizer à l’Italienne", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Sweet Vermouth", 60, "ml"),
                SeedLine("Fernet Branca", 30, "ml"),
                SeedLine("Simple Syrup", 1, "barspoon"),
                SeedLine("Absinthe", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Apple Amaretto Sour", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Amaretto", 45, "ml"),
                SeedLine("Apple Brandy", 22.5, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Egg White", 1, "each", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Apple Kickin'", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Whiskey", 45, "ml"),
                SeedLine("Apple Brandy", 22.5, "ml"),
                SeedLine("Demerara Syrup", 7.5, "ml"),
                SeedLine("Amaro Montenegro", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
    ]
    private static let importedRecipes1: [SeedRecipe] = [
        SeedRecipe(
            name: "Apple Pop", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Apple Brandy", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pear Brandy", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Vermouth Bianco", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Apple celery soda", 5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Apples All the Way Down", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Apple Brandy", 30, "ml"),
                SeedLine("Grenadine Syrup", 22.5, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Apple Cider", 120, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Apricot and Coffee Highball", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Blended Scotch Whisky", 1.5, "oz"),
                SeedLine("Islay Scotch Whiskey", 0.5, "oz"),
                SeedLine("Coffee liqueur", 0.25, "oz"),
                SeedLine("Apricot liqueur", 0.25, "oz"),
                SeedLine("Tonic", 3.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Archangel", glass: "Wine", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 67.5, "ml"),
                SeedLine("Aperol", 22.5, "ml"),
                SeedLine("Cucumber", 2, "slice"),
            ]
        ),
        SeedRecipe(
            name: "Army & Navy", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Orgeat Syrup", 22.5, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Arsenic and Old Lace", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dry Vermouth", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Crème de Violette", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Orange bitters", 2, "dash", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Art of Choke", glass: "Rocks", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Light Rum", 30, "ml"),
                SeedLine("Cynar", 30, "ml"),
                SeedLine("Green Chartreuse", 1, "barspoon"),
                SeedLine("Demerara Syrup", 7.5, "ml"),
                SeedLine("Lime juice", 1, "barspoon"),
                SeedLine("Mint", 1, "sprig"),
            ]
        ),
        SeedRecipe(
            name: "Artichoke Hold", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Jamaican Rum", 22.5, "ml"),
                SeedLine("Cynar", 22.5, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Orgeat Syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Aspen Crud", glass: "Rocks", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Ice cream", 3, "scoop", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Assunta", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 60, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Amaretto", 15, "ml"),
                SeedLine("Ginger beer", 0, "topUp", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Augie March", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila Reposado", 2, "oz"),
                SeedLine("Sweet Vermouth", 0.75, "oz"),
                SeedLine("Cynar", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Autoretrato", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pisco", 30, "ml"),
                SeedLine("Amaretto", 30, "ml"),
                SeedLine("Passionfruit syrup", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Agave Syrup", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Egg White", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Autumn Leaves", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 0.75, "oz"),
                SeedLine("Apple Brandy", 0.75, "oz"),
                SeedLine("Sweet Vermouth", 0.75, "oz"),
                SeedLine("Strega", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Avenue Scotch", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Scotch whiskey", 45, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
                SeedLine("Ginger syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "B-52", glass: "Shot", method: "Layered",
            instructions: "Preparation reference: layered. Serving vessel: Shot. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "layered"],
            lines: [
                SeedLine("Coffee liqueur", 15, "ml"),
                SeedLine("Baileys Irish Cream", 15, "ml"),
                SeedLine("Grand Marnier", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Baby Turtle", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Reposado", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Egg White", 22.5, "ml"),
                SeedLine("Grapefruit juice", 15, "ml"),
                SeedLine("Cinnamon syrup", 15, "ml"),
                SeedLine("Campari", 7.5, "ml"),
                SeedLine("Saline solution", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Bacardi Cocktail", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 60, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Grenadine Syrup", 7.5, "ml"),
                SeedLine("Simple Syrup", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Backlash & Tonic", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tonic", 2, "oz"),
                SeedLine("Cocchi Aperitivo Americano", 1, "oz"),
                SeedLine("Fino", 1, "oz"),
                SeedLine("Campari", 1, "oz"),
                SeedLine("Absinthe", 4, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Backsliding Presbyterian", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Ginger syrup", 22.5, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Bahama Mama", glass: "Tiki", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Tiki. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Jamaican Rum", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Overproof Rum", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pineapple juice", 1, "oz"),
                SeedLine("Lemon juice", 1, "oz"),
                SeedLine("Coconut Syrup", 15, "ml"),
                SeedLine("Grenadine Syrup", 15, "ml"),
                SeedLine("Orange Curaçao", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Crème de banane", 7.5, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Bamboo", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Fino", 1.5, "oz"),
                SeedLine("Dry Vermouth", 1.5, "oz"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Barbacoa", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 60, "ml"),
                SeedLine("Agave Syrup", 22.5, "ml"),
                SeedLine("Ginger syrup", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Lime", 3, "wedge"),
                SeedLine("Chilli Pepper", 1, "slice", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Barmuda Triangle", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 45, "ml"),
                SeedLine("Dark Rum", 22.5, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Amaretto", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Barracuda", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Brown Rum", 45, "ml"),
                SeedLine("Galliano", 15, "ml"),
                SeedLine("Lime juice", 1, "dash"),
                SeedLine("Prosecco", 1, "dash"),
                SeedLine("Pineapple juice", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Basil Julep", glass: "Julep", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Julep. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Irish whiskey", 60, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Basil", 1, "sprig"),
            ]
        ),
        SeedRecipe(
            name: "Batanga", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Cola", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Bay Ridge", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Dry Vermouth", 15, "ml"),
                SeedLine("Bénédictine", 15, "ml"),
                SeedLine("Brandy", 7.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Bebbo", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Orange juice", 0.5, "oz"),
                SeedLine("Honey Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Bee Sting", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Honey liqueur", 30, "ml"),
                SeedLine("Islay Scotch Whiskey", 30, "ml"),
                SeedLine("Fernet Branca", 7.5, "ml"),
                SeedLine("Egg White", 1, "ml"),
                SeedLine("Peychauds Bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Beet It", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 60, "ml"),
                SeedLine("Beet juice", 30, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Agave Syrup", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Benton’s Old-Fashioned", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bacon Fat-Infused bourbon", 2, "oz"),
                SeedLine("Maple syrup", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Best Friend", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Campari", 0.5, "oz"),
                SeedLine("Pineapple juice", 2, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Cinnamon syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Beton", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Tonic", 120, "ml"),
                SeedLine("Becherovka", 2, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Betty Carter", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 45, "ml"),
                SeedLine("Pedro Ximénez", 22.5, "ml"),
                SeedLine("Amaro Nonino", 15, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Betty Is Back", glass: "Champagne", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Champagne. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Aperol", 15, "ml"),
                SeedLine("St-Germain", 1, "barspoon"),
                SeedLine("Lemon juice", 1, "barspoon"),
                SeedLine("Champagne", 105, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Between the Sheets", glass: "Fizzio", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Fizzio. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 30, "ml"),
                SeedLine("Cognac", 30, "ml"),
                SeedLine("Triple Sec", 30, "ml"),
                SeedLine("Lemon juice", 20, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Beuser & Angus Special", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Green Chartreuse", 52.5, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Maraschino", 10, "ml"),
                SeedLine("Egg White", 1, "part"),
                SeedLine("Simple Syrup", 2.5, "ml"),
                SeedLine("Orange Flower Water", 5, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Bijou Blanc", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Navy Strength Gin", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Green Chartreuse", 1, "oz"),
                SeedLine("Dry Vermouth", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Vermouth Bianco", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Salers", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Bijou", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Green Chartreuse", 22.5, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Bitter Giuseppe", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Cynar", 60, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Lemon juice", 7.5, "ml"),
                SeedLine("Orange bitters", 6, "dash"),
            ]
        ),
    ]
    private static let importedRecipes2: [SeedRecipe] = [
        SeedRecipe(
            name: "Bitter Mai Tai", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Campari", 1.5, "oz"),
                SeedLine("Jamaican Rum", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cointreau", 0.5, "oz"),
                SeedLine("Orgeat Syrup", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Black Apple Old-Fashioned", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Jägermeister", 1.5, "oz"),
                SeedLine("Apple Brandy", 1, "oz"),
                SeedLine("Apple bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Black Manhattan", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Amaro Averna", 30, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Black Walnut Old Fashioned", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Walnut Liqueur", 22.5, "ml"),
                SeedLine("Orange bitters", 4, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Blackberry Whiskey Smash", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Whiskey", 45, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Blackberries", 4, "each"),
                SeedLine("Mint", 1, "sprig"),
            ]
        ),
        SeedRecipe(
            name: "Blackthorn", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Irish whiskey", 60, "ml"),
                SeedLine("Dry Vermouth", 15, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Absinthe", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Blinker", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 2, "oz"),
                SeedLine("Grapefruit juice", 3, "oz"),
                SeedLine("Grenadine Syrup", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Blood and Sand", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Scotch whiskey", 22.5, "ml"),
                SeedLine("Cherry heering", 22.5, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Orange juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Blood Moon", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Amaro", 2, "oz"),
                SeedLine("Tonic", 3, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Orange bitters", 2, "drop"),
            ]
        ),
        SeedRecipe(
            name: "Bloody Mary", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Vodka", 45, "ml"),
                SeedLine("Tomato juice", 90, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Worcestershire Sauce", 2, "dash"),
                SeedLine("Tabasco", 1, "dash"),
                SeedLine("Pepper", 1, "pinch"),
                SeedLine("Salt", 1, "pinch"),
            ]
        ),
        SeedRecipe(
            name: "Bloom No. 5", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 1.5, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Ginger syrup", 0.5, "oz"),
                SeedLine("Suze", 0.25, "oz"),
                SeedLine("St-Germain", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Bluebird Eggnog", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cream", 1.5, "oz"),
                SeedLine("Light Rum", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Simple Syrup", 0.75, "oz"),
                SeedLine("Apple Brandy", 0.5, "oz"),
                SeedLine("Egg", 1, "each", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Bobby Burns", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Blended Scotch Whisky", 37.5, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Bénédictine", 10, "ml"),
                SeedLine("Peychauds Bitters", 2, "dash"),
                SeedLine("Absinthe", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Bobby Heugel's Tequila Sunrise", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 1.5, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Crème de cassis", 0.5, "oz"),
                SeedLine("Grenadine Syrup", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Bon Soirée", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 1.5, "oz"),
                SeedLine("Lillet Blanc", 0.75, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Saline solution", 0.25, "oz"),
                SeedLine("Tabasco", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Boozy Shakerato", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Espresso", 36, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Limoncello", 1.25, "oz"),
                SeedLine("Simple Syrup", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Bourbon Lift", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 1.5, "oz"),
                SeedLine("Coffee liqueur", 0.5, "oz"),
                SeedLine("Cream", 0.5, "oz"),
                SeedLine("Orgeat Syrup", 0.5, "oz"),
                SeedLine("Club soda", 0, "topUp", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Bourbon Renewal", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Crème de cassis", 15, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Bourbon Stone Sour", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Orange juice", 30, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Brainstorm", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Irish whiskey", 2, "oz"),
                SeedLine("Dry Vermouth", 0.5, "oz"),
                SeedLine("Bénédictine", 0.5, "oz"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Bramble", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 50, "ml"),
                SeedLine("Lemon juice", 25, "ml"),
                SeedLine("Simple Syrup", 12, "ml"),
                SeedLine("Crème de mûre", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Brandy Crusta", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Brandy", 52, "ml"),
                SeedLine("Maraschino", 7, "ml"),
                SeedLine("Orange Curaçao", 1, "barspoon"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Simple Syrup", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Brasserie Special", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 45, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Cointreau", 22.5, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Breakfast Margarita", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 1.75, "oz"),
                SeedLine("Lime juice", 1, "oz"),
                SeedLine("Grand Marnier", 0.5, "oz"),
                SeedLine("Agave Syrup", 0.5, "oz"),
                SeedLine("Marmalade", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Breakfast Martini", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 50, "ml"),
                SeedLine("Marmalade", 1, "barspoon"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Cointreau", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Bright Orchard Gin and Tonic", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 25, "ml"),
                SeedLine("Apple Juice", 20, "ml"),
                SeedLine("Lemon juice", 10, "ml"),
                SeedLine("Tonic", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Brooklyn", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dry Vermouth", 0.75, "oz"),
                SeedLine("Amaro CioCiaro", 0.25, "oz"),
                SeedLine("Maraschino", 1, "tsp"),
            ]
        ),
        SeedRecipe(
            name: "Brown Bomber", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Lillet Blanc", 22.5, "ml"),
                SeedLine("Suze", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Brown Derby", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 45, "ml"),
                SeedLine("Grapefruit juice", 30, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
                SeedLine("Lemon juice", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Burning Times", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 2, "oz"),
                SeedLine("Strega", 0.75, "oz"),
                SeedLine("Fernet Branca", 0.25, "oz"),
                SeedLine("Boker's bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Bywater", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Dark Rum", 52.5, "ml"),
                SeedLine("Amaro Averna", 22.5, "ml"),
                SeedLine("Green Chartreuse", 15, "ml"),
                SeedLine("Falernum", 7.5, "ml"),
                SeedLine("Peychauds Bitters", 2, "dash"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Cable Car", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 45, "ml"),
                SeedLine("Cointreau", 22.5, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Cafe Calva", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Apple Brandy", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Espresso", 1, "oz"),
                SeedLine("Coffee liqueur", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Bénédictine", 0.5, "oz"),
                SeedLine("Demerara Syrup", 0.38, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Cafe Ireland", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Irish whiskey", 45, "ml"),
                SeedLine("Dry Vermouth", 15, "ml"),
                SeedLine("Coffee liqueur", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Cafe Martini", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Reposado", 60, "ml"),
                SeedLine("Coffee liqueur", 30, "ml"),
                SeedLine("Espresso", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Cafe Racer", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Coffee", 30, "ml"),
                SeedLine("Demerara Syrup", 15, "ml"),
                SeedLine("Crème de Cacao (Dark)", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Caipirinha", glass: "Rocks", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Cachaça", 60, "ml"),
                SeedLine("Lime", 4, "wedge"),
                SeedLine("Sugar", 4, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Calvados & Tonic", glass: "Wine", method: "Layered",
            instructions: "Preparation reference: layered. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "layered"],
            lines: [
                SeedLine("Apple Brandy", 60, "ml"),
                SeedLine("Tonic", 100, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Calypso", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Barbados Rum", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Tawny Port", 0.75, "oz"),
                SeedLine("Pineapple juice", 0.75, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Italicus Rosolio di Bergamotto", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Cameo", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Apple Brandy", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cachaça", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Yellow Chartreuse", 0.25, "oz"),
                SeedLine("Pear Brandy", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Sweet Vermouth", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cocchi Aperitivo Americano", 0.75, "oz"),
            ]
        ),
    ]
    private static let importedRecipes3: [SeedRecipe] = [
        SeedRecipe(
            name: "Cameron's Kick", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Blended Scotch Whisky", 1, "oz"),
                SeedLine("Irish whiskey", 1, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Orgeat Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Camparajillo", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Campari", 1, "oz"),
                SeedLine("Coffee liqueur", 0.5, "oz"),
                SeedLine("Licor 43", 0.5, "oz"),
                SeedLine("Sweet Vermouth", 0.5, "oz"),
                SeedLine("Tequila Blanco", 0.25, "oz"),
                SeedLine("Mezcal", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Campari Spritz", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Campari", 60, "ml"),
                SeedLine("Prosecco", 90, "ml"),
                SeedLine("Club soda", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Campbeltown", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 60, "ml"),
                SeedLine("Cherry heering", 30, "ml"),
                SeedLine("Green Chartreuse", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Canchànchara", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Light Rum", 60, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
                SeedLine("Water", 50, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Cane & Table’s Royal Hawaiian", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Orgeat Syrup", 15, "ml"),
                SeedLine("Pineapple juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Cantaritos", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Tequila Reposado", 60, "ml"),
                SeedLine("Orange juice", 45, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Grapefruit juice", 90, "ml"),
                SeedLine("Salt", 2, "pinch", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Carajillo", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Licor 43", 3, "oz"),
                SeedLine("Espresso", 3, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Cardinale", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Dry Vermouth", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Caribbean Ember", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 45, "ml"),
                SeedLine("Rye whiskey", 15, "ml"),
                SeedLine("Pineapple juice", 15, "ml"),
                SeedLine("Lime juice", 7.5, "ml"),
                SeedLine("Maple syrup", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 5, "dash"),
                SeedLine("Ginger beer", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Caribbean Parachute", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 45, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Amaro Montenegro", 15, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Tonic", 90, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Caribeño", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 2, "part"),
                SeedLine("Coconut water", 4, "part"),
                SeedLine("Lime juice", 0.5, "part"),
                SeedLine("Simple Syrup", 0.25, "part"),
            ]
        ),
        SeedRecipe(
            name: "Casino", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Old Tom Gin", 40, "ml"),
                SeedLine("Maraschino", 10, "ml"),
                SeedLine("Lemon juice", 10, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Ce Soir", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Cognac", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cynar", 22.5, "ml"),
                SeedLine("Yellow Chartreuse", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Champagne Cocktail", glass: "Champagne", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Champagne. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Champagne", 90, "ml"),
                SeedLine("Cognac", 10, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Grand Marnier", 1, "drop", optional: true),
                SeedLine("Sugar", 1, "cube"),
            ]
        ),
        SeedRecipe(
            name: "Champs-Élysées", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cognac", 45, "ml"),
                SeedLine("Green Chartreuse", 10, "ml"),
                SeedLine("Lemon juice", 20, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Chauncey", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 22.5, "ml"),
                SeedLine("Cognac", 22.5, "ml"),
                SeedLine("Rye whiskey", 22.5, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Chesapeake Junction", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Grapefruit bitters", 3, "dash"),
                SeedLine("Demerara Syrup", 0.25, "oz"),
                SeedLine("Lemon juice", 0.25, "oz"),
                SeedLine("Grapefruit juice", 1, "oz"),
                SeedLine("Absinthe", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pamplemousse Liqueur", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Apple Brandy", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Chocolate Martica", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Jamaican Rum", 30, "ml"),
                SeedLine("Cognac", 30, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Maraschino", 7.5, "ml"),
                SeedLine("Angostura cocoa bitters", 2, "dash", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Chrysanthemum", glass: "Absinthe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Absinthe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Dry Vermouth", 60, "ml"),
                SeedLine("Bénédictine", 30, "ml"),
                SeedLine("Absinthe", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Ciderhouse Mule", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 30, "ml"),
                SeedLine("Chambord", 15, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Ginger syrup", 15, "ml"),
                SeedLine("Prosecco", 75, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Cienfuegos Shake", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mint", 6, "leaf"),
                SeedLine("Simple Syrup", 0.75, "oz"),
                SeedLine("Brown Rum", 2, "oz"),
                SeedLine("Bénédictine", 0.5, "oz"),
                SeedLine("Lime juice", 1, "oz"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Cinder Bloom", glass: "Rocks", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Tequila Blanco", 1.5, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Aperol", 0.5, "oz"),
                SeedLine("Passoã", 0.5, "oz"),
                SeedLine("Chilli Pepper", 4, "each"),
                SeedLine("Demerara Syrup", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Orange bitters", 2, "dash", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Clarified New York Sour", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Milk", 30, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Red wine", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Coco Geisha", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Japanese Whiskey", 45, "ml"),
                SeedLine("Sake", 22.5, "ml"),
                SeedLine("Coconut water", 22.5, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Coffee & Cigarettes", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Islay Scotch Whiskey", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Coffee liqueur", 15, "ml"),
                SeedLine("Sweet Vermouth", 1, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Mole Bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Coffee Cobbler", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Dark Rum", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Coffee liqueur", 0.5, "oz"),
                SeedLine("Orange Curaçao", 0.25, "oz"),
                SeedLine("Simple Syrup", 0.25, "oz"),
                SeedLine("Lemon juice", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Coffee Cocktail", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tawny Port", 45, "ml"),
                SeedLine("Cognac", 30, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Egg", 1, "each"),
            ]
        ),
        SeedRecipe(
            name: "Coffee Enzoni", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 22.5, "ml"),
                SeedLine("Coffee liqueur", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Campari", 22.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Grapes", 8, "part", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Saline solution", 5, "drop", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Coffee Julep", glass: "Julep", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Julep. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 75, "ml"),
                SeedLine("Coffee liqueur", 7.5, "ml"),
                SeedLine("Demerara Syrup", 7.5, "ml"),
                SeedLine("Mint", 1, "sprig"),
            ]
        ),
        SeedRecipe(
            name: "Coffee Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Coffee liqueur", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Cold Girl Fever", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 1.75, "oz"),
                SeedLine("Islay Scotch Whiskey", 0.25, "oz"),
                SeedLine("Honey Syrup", 1, "tsp"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Comte de Sureau", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("St-Germain", 25, "ml"),
                SeedLine("Campari", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Conference Cocktail", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 15, "ml"),
                SeedLine("Brandy", 15, "ml"),
                SeedLine("Rye whiskey", 15, "ml"),
                SeedLine("Apple Brandy", 15, "ml"),
                SeedLine("Demerara Syrup", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Mole Bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Coronado Cocktail", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml"),
                SeedLine("Aperol", 30, "ml"),
                SeedLine("Lemon juice", 7.5, "ml"),
                SeedLine("Passionfruit syrup", 22.5, "ml"),
                SeedLine("Coconut water", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Corpse Reviver №2", glass: "Fizzio", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Fizzio. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Cointreau", 30, "ml"),
                SeedLine("Lillet Blanc", 30, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Absinthe", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Cosa Nostra №2", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Amaro Averna", 45, "ml"),
                SeedLine("Light Rum", 30, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Ginger beer", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Cradle to The Grave", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Brown Rum", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cynar", 0.5, "oz"),
                SeedLine("Oloroso", 0.5, "oz"),
                SeedLine("Allspice dram", 0.25, "oz"),
                SeedLine("Saline solution", 2, "drop"),
            ]
        ),
        SeedRecipe(
            name: "Creole Gimlet", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 2.5, "oz"),
                SeedLine("Falernum", 0.5, "oz"),
                SeedLine("Lime cordial", 0.25, "oz"),
                SeedLine("Peychauds Bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Crimson Affair", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Guava juice", 1, "oz"),
                SeedLine("Campari", 0.75, "oz"),
                SeedLine("Dry Vermouth", 0.75, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Fish sauce syrup", 0.5, "oz"),
            ]
        ),
    ]
    private static let importedRecipes4: [SeedRecipe] = [
        SeedRecipe(
            name: "Crown Chelsea", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 1.5, "oz"),
                SeedLine("Brown Rum", 0.5, "oz"),
                SeedLine("Orgeat Syrup", 1, "barspoon"),
                SeedLine("Allspice dram", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Cucumber Gimlet", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Club soda", 45, "ml"),
                SeedLine("Cucumber", 5, "slice"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Simple Syrup", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Cynar Flip", glass: "Wine", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cynar", 60, "ml"),
                SeedLine("Egg", 1, "each"),
                SeedLine("Simple Syrup", 2, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Daiquiri #4", glass: "Coupe", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Light Rum", 1.5, "oz"),
                SeedLine("Maraschino", 0.25, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Sugar", 0.5, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Daiquiri With Benefits", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rhum agricole", 2, "oz"),
                SeedLine("Arrack", 0.5, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Dante’s Garibaldi", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Campari", 45, "ml"),
                SeedLine("Orange juice", 120, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Death Flip", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 30, "ml"),
                SeedLine("Yellow Chartreuse", 15, "ml"),
                SeedLine("Jägermeister", 15, "ml"),
                SeedLine("Simple Syrup", 1, "dash"),
                SeedLine("Egg", 1, "each"),
            ]
        ),
        SeedRecipe(
            name: "Debbie, Don't", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Reposado", 30, "ml"),
                SeedLine("Amaro Averna", 30, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Maple syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Deep South", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Rye whiskey", 30, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Peach syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Delta T", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Fernet Branca", 0.5, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Cinnamon syrup", 0.25, "oz"),
                SeedLine("Ginger beer", 3, "oz"),
                SeedLine("Angostura aromatic bitters", 4, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Diki-Diki", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Apple Brandy", 45, "ml"),
                SeedLine("Swedish punsch", 15, "ml"),
                SeedLine("Grapefruit juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Dirty Martini", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Dry Vermouth", 22.5, "ml"),
                SeedLine("Olive brine", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Division Bell", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Aperol", 22.5, "ml"),
                SeedLine("Maraschino", 15, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Don Lockwood", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 30, "ml"),
                SeedLine("Islay Scotch Whiskey", 30, "ml"),
                SeedLine("Maple syrup", 10, "ml"),
                SeedLine("Angostura cocoa bitters", 2, "dash"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Don’s Mai Tai", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Jamaican Rum", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Grapefruit juice", 20, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Orange Curaçao", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Falernum", 10, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Simple Syrup", 1, "barspoon"),
                SeedLine("Absinthe", 2, "dash", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Doubleplusgood", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 60, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Orgeat Syrup", 15, "ml"),
                SeedLine("Cointreau", 15, "ml"),
                SeedLine("Egg White", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Dreamy Dorini Smoking Martini", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Vodka", 60, "ml"),
                SeedLine("Islay Scotch Whiskey", 15, "ml"),
                SeedLine("Pernod", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Drifter", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Japanese Whiskey", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Vermouth Bianco", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Amaro Nonino", 15, "ml"),
                SeedLine("Peychauds Bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Drunk Uncle", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Islay Scotch Whiskey", 45, "ml"),
                SeedLine("Cynar", 22.5, "ml"),
                SeedLine("Vermouth Bianco", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "E Tonico", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Gin", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Navy Strength Gin", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dry Vermouth", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Campari", 7.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Tonic", 0, "topUp", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Saline solution", 1, "drop"),
            ]
        ),
        SeedRecipe(
            name: "Eastside", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Cucumber", 4, "slice"),
                SeedLine("Mint", 8, "leaf"),
            ]
        ),
        SeedRecipe(
            name: "Eel Bar’s Marianito", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Sweet Vermouth", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Rhum agricole", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cointreau", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Eeyore’s Requiem", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Campari", 1.5, "oz"),
                SeedLine("Vermouth Bianco", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Gin", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cynar", 0.25, "oz"),
                SeedLine("Fernet Branca", 0.25, "oz"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "El Borracho", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Blended Scotch Whisky", 1.5, "oz"),
                SeedLine("Pineapple juice", 0.75, "oz"),
                SeedLine("Cointreau", 0.5, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "El Gibson", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz"),
                SeedLine("Vermouth Bianco", 0.75, "oz"),
                SeedLine("Onion brine", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "El Pepe", glass: "Rocks", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Mezcal", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Génépy", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Basil", 2, "leaf"),
                SeedLine("Chilli Pepper", 1, "slice", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Angostura aromatic bitters", 4, "dash"),
            ]
        ),
        SeedRecipe(
            name: "El Presidente", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Light Rum", 45, "ml"),
                SeedLine("Dry Vermouth", 22.5, "ml"),
                SeedLine("Orange Curaçao", 7.5, "ml"),
                SeedLine("Grenadine Syrup", 1, "tsp"),
            ]
        ),
        SeedRecipe(
            name: "Elder Fashion (Gin)", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Electro Lit", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Chinola (Passionfruit)", 0.75, "oz"),
                SeedLine("Lime juice", 1, "oz"),
                SeedLine("Coconut water", 2, "oz"),
                SeedLine("Curry-turmeric cordial", 0.5, "oz"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Elusive Dreams", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pineapple Rum", 1, "oz"),
                SeedLine("Light Rum", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pineapple juice", 1, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Cinnamon syrup", 0.75, "oz"),
                SeedLine("Crème de banane", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Endless Summer", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Campari", 22.5, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Pineapple juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "English Garden", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("St-Germain", 30, "ml"),
                SeedLine("Apple Juice", 50, "ml"),
                SeedLine("Lime juice", 10, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Enzo", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Fernet Branca", 0.75, "oz"),
                SeedLine("Campari", 0.75, "oz"),
                SeedLine("Sweet Vermouth", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Enzoni", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Grapes", 5, "each"),
            ]
        ),
        SeedRecipe(
            name: "Eponine Collins", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Grapefruit juice", 30, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Amaro Montenegro", 15, "ml"),
                SeedLine("Suze", 15, "ml"),
                SeedLine("Gin", 45, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Eric Alperin’s Tuxedo No. 2", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Dry Vermouth", 22.5, "ml"),
                SeedLine("Maraschino", 7.5, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "European Union", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Old Tom Gin", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Apple Brandy", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Sweet Vermouth", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Strega", 1, "tsp"),
                SeedLine("Angostura aromatic bitters", 1, "dash", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Fairy Sugar Momma", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Absinthe", 30, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Orgeat Syrup", 15, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Pineapple juice", 45, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Fancy Free", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Maraschino", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Femme Fatale", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 1.25, "oz"),
                SeedLine("Lime juice", 1, "oz"),
                SeedLine("Falernum", 0.75, "oz"),
                SeedLine("Sparkling wine", 1, "oz"),
                SeedLine("Passionfruit syrup", 22.5, "ml"),
                SeedLine("Vanilla syrup", 7.5, "ml"),
            ]
        ),
    ]
    private static let importedRecipes5: [SeedRecipe] = [
        SeedRecipe(
            name: "Fernandito", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Fernet Branca", 50, "ml"),
                SeedLine("Cola", 120, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Ferrari", glass: "Shot", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Shot. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Fernet Branca", 1, "oz"),
                SeedLine("Campari", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Final Ward", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 22.5, "ml"),
                SeedLine("Green Chartreuse", 22.5, "ml"),
                SeedLine("Maraschino", 22.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Fiore di Francia", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 37.5, "ml"),
                SeedLine("St-Germain", 30, "ml"),
                SeedLine("Cynar", 22.5, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Fire & Brimstone", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 45, "ml"),
                SeedLine("Triple Sec", 15, "ml"),
                SeedLine("Chilli Pepper", 2, "slice", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 20, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
                SeedLine("Agave Syrup", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Fish Sauce Vesper", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 1.25, "oz"),
                SeedLine("Gin", 0.75, "oz"),
                SeedLine("Cocchi Aperitivo Americano", 0.5, "oz"),
                SeedLine("Vermouth Bianco", 0.25, "oz"),
                SeedLine("Fish sauce", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Five Point Palm Exploding Heart Technique", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 45, "ml"),
                SeedLine("Punt e Mes", 22.5, "ml"),
                SeedLine("Coffee liqueur", 15, "ml"),
                SeedLine("Angostura cocoa bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Flannel Shirt", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Scotch whiskey", 52.5, "ml"),
                SeedLine("Apple Cider", 45, "ml"),
                SeedLine("Amaro Averna", 15, "ml"),
                SeedLine("Lemon juice", 7.5, "ml"),
                SeedLine("Demerara Syrup", 1, "barspoon"),
                SeedLine("Allspice dram", 0.5, "barspoon"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Floppydisk", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Grapefruit juice", 60, "ml"),
                SeedLine("Cynar", 15, "ml"),
                SeedLine("Dry Curaçao", 15, "ml"),
                SeedLine("Mezcal", 7.5, "ml"),
                SeedLine("Club soda", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Flor de Piña", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz"),
                SeedLine("Bénédictine", 1, "oz"),
                SeedLine("Honey Syrup", 1.5, "oz"),
                SeedLine("Pineapple juice", 2, "oz"),
                SeedLine("Coconut water", 2, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Floradora", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Raspberry Syrup", 15, "ml"),
                SeedLine("Ginger syrup", 7.5, "ml"),
                SeedLine("Club soda", 90, "ml"),
            ]
        ),
        SeedRecipe(
            name: "For Mezcalicus Sake", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Sake", 50, "ml"),
                SeedLine("Mezcal", 15, "ml"),
                SeedLine("Italicus Rosolio di Bergamotto", 15, "ml"),
                SeedLine("Bitters", 4, "drop", optional: true, note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Saline solution", 3, "drop", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Four Points", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 37.5, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
                SeedLine("Green Chartreuse", 30, "ml"),
                SeedLine("Lime juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Fourth Regiment", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Sweet Vermouth", 45, "ml"),
                SeedLine("Peychauds Bitters", 2, "dash"),
                SeedLine("Orange bitters", 2, "dash"),
                SeedLine("Celery bitters", 2, "dash"),
                SeedLine("Saline solution", 2, "drop"),
            ]
        ),
        SeedRecipe(
            name: "French Gimlet", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("St-Germain", 45, "ml"),
                SeedLine("Lime juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "French Martini", glass: "Fizzio", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Fizzio. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 45, "ml"),
                SeedLine("Chambord", 15, "ml"),
                SeedLine("Pineapple juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "French Pearl", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Mint", 1, "sprig"),
                SeedLine("Absinthe", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Frozen Margarita", glass: "Rocks", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Tequila Blanco", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cointreau", 1, "oz"),
                SeedLine("Lime juice", 1, "oz"),
                SeedLine("Orange juice", 0.25, "oz"),
                SeedLine("Agave Syrup", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Frozen Mudslide", glass: "Highball", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Coffee liqueur", 30, "ml"),
                SeedLine("Vodka", 30, "ml"),
                SeedLine("Baileys Irish Cream", 45, "ml"),
                SeedLine("Ice cream", 3, "scoop"),
            ]
        ),
        SeedRecipe(
            name: "Full Sun", glass: "Coconut shell", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coconut shell. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 1.5, "oz"),
                SeedLine("Allspice dram", 0.5, "oz"),
                SeedLine("Coconut milk", 1, "oz"),
                SeedLine("Cream of Coconut", 1, "barspoon"),
                SeedLine("Demerara Syrup", 0.5, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Fumata Bianca", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Vermouth Bianco", 1, "oz"),
                SeedLine("Suze", 1, "oz"),
                SeedLine("Mezcal", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Garibaldi Spritz", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Campari", 1.5, "oz"),
                SeedLine("Orange juice", 3.5, "oz"),
                SeedLine("Prosecco", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Gaz Regan’s Negroni", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Jägermeister", 30, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Gemišt", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("White wine", 150, "ml"),
                SeedLine("Club soda", 100, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Gentleman’s Exchange", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 45, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Suze", 15, "ml"),
                SeedLine("Amaro Averna", 15, "ml"),
                SeedLine("Coffee liqueur", 1, "tsp"),
                SeedLine("Absinthe", 4, "dash"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Getaway Car", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pineapple juice", 45, "ml"),
                SeedLine("Ancho Reyes", 30, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Ghost Coast", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Reposado", 30, "ml"),
                SeedLine("Tequila Blanco", 15, "ml"),
                SeedLine("Crème de banane", 15, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
                SeedLine("Maple syrup", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Gibson", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 2.5, "oz"),
                SeedLine("Dry Vermouth", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Gilda", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pineapple juice", 0.5, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Cinnamon syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Gin Basil Smash", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Basil", 10, "leaf"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Gin Blossom", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Vermouth Bianco", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Apricot Brandy", 22.5, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Gin Daisy (New School)", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 1.5, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Grenadine Syrup", 0.25, "oz"),
                SeedLine("Simple Syrup", 0.25, "oz"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Gin Fizz", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Gin-Gin Mule", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 30, "ml"),
                SeedLine("Mint", 6, "sprig"),
                SeedLine("Ginger beer", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Gin & It", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 2, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Gin Pahit", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 75, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Gin & Tonic", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Tonic", 120, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Ginger Baker", glass: "Rocks", method: "Layered",
            instructions: "Preparation reference: layered. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "layered"],
            lines: [
                SeedLine("Dark Rum", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Rye whiskey", 0.75, "oz"),
                SeedLine("Amaretto", 0.75, "oz"),
                SeedLine("Cold brew coffee", 0.5, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Ginger syrup", 0.5, "oz"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Saline solution", 1, "dash"),
                SeedLine("Egg White", 1, "each", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Giving Basil", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Italicus Rosolio di Bergamotto", 15, "ml"),
                SeedLine("Orgeat Syrup", 22.5, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Basil", 4, "leaf"),
            ]
        ),
        SeedRecipe(
            name: "Godfather IV", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Amaretto", 7.5, "ml"),
                SeedLine("Walnut Liqueur", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
    ]
    private static let importedRecipes6: [SeedRecipe] = [
        SeedRecipe(
            name: "Going Out West", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 30, "ml"),
                SeedLine("Mezcal", 15, "ml"),
                SeedLine("Amaro Averna", 15, "ml"),
                SeedLine("Simple Syrup", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Gold Rush", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Honey Syrup", 30, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Golden Dream", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Galliano", 20, "ml"),
                SeedLine("Triple Sec", 20, "ml"),
                SeedLine("Orange juice", 20, "ml"),
                SeedLine("Cream", 10, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Golden Sbagliato", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Aperitivo Cappelletti", 1, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Italicus Rosolio di Bergamotto", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Good Christian Pear", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pear Brandy", 45, "ml"),
                SeedLine("Honey Syrup", 30, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Absinthe", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Gram-Arita", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Reposado", 60, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Agave Syrup", 7.5, "ml"),
                SeedLine("Grand Marnier", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Grand Army’s Amaretto Sour", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Amaretto", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 1, "oz"),
                SeedLine("Campari", 0.25, "oz"),
                SeedLine("Egg White", 1, "each"),
            ]
        ),
        SeedRecipe(
            name: "Grand Collins", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Grand Marnier", 45, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 1, "barspoon"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Grapefruit Reviver", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cask-Proof Whiskey", 1.5, "oz"),
                SeedLine("Grapefruit juice", 0.75, "oz"),
                SeedLine("Malört", 0.5, "oz"),
                SeedLine("Demerara Syrup", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Grasshopper", glass: "Fizzio", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Fizzio. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Crème de Cacao (White)", 22.5, "ml"),
                SeedLine("Crème de menthe", 22.5, "ml"),
                SeedLine("Cream", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Green Eyes", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Green Chartreuse", 22.5, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Egg White", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Greta Garbo", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 60, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Absinthe", 5, "ml"),
                SeedLine("Maraschino", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Grog", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Overproof Rum", 60, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Water", 45, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Guillotine", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cynar", 1, "oz"),
                SeedLine("Dry Vermouth", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Halekulani", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 45, "ml"),
                SeedLine("Demerara Syrup", 15, "ml"),
                SeedLine("Grenadine Syrup", 1, "tsp"),
                SeedLine("Orange juice", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Pineapple juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Hanky Panky", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Sweet Vermouth", 45, "ml"),
                SeedLine("Fernet Branca", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Happy Bastard", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Brandy", 22.5, "ml"),
                SeedLine("St-Germain", 7.5, "ml"),
                SeedLine("Ginger syrup", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Tonic", 45, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Harvard", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Cognac", 60, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Club soda", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Harvey Wallbanger", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Vodka", 45, "ml"),
                SeedLine("Orange juice", 90, "ml"),
                SeedLine("Galliano", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Hastings", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Islay Scotch Whiskey", 1, "oz"),
                SeedLine("Apple Brandy", 1, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz"),
                SeedLine("Drambuie", 1, "tsp"),
            ]
        ),
        SeedRecipe(
            name: "Haymaker", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Espresso", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Coffee liqueur", 22.5, "ml"),
                SeedLine("Orgeat Syrup", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Heart of Stone", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 30, "ml"),
                SeedLine("Mezcal", 15, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Cynar", 22.5, "ml"),
                SeedLine("Saline solution", 3, "drop"),
            ]
        ),
        SeedRecipe(
            name: "Hedge Maze", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Vermouth Bianco", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Green Chartreuse", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Hell or High Water", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Irish whiskey", 1.5, "oz"),
                SeedLine("Dry Vermouth", 0.5, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Egg White", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Peach liqueur", 0.25, "oz"),
                SeedLine("Bénédictine", 0.25, "oz"),
                SeedLine("Honey", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Hemingway Special", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 60, "ml"),
                SeedLine("Grapefruit juice", 40, "ml"),
                SeedLine("Maraschino", 15, "ml"),
                SeedLine("Lime juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Highland Diver", glass: "Tiki", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Tiki. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Blended Scotch Whisky", 2, "oz"),
                SeedLine("Pineapple juice", 0.5, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Cream of Coconut", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Honey", 0.5, "oz"),
                SeedLine("Cinnamon syrup", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Hillside Cocktail", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 1.5, "oz"),
                SeedLine("Dry Vermouth", 0.75, "oz"),
                SeedLine("Amaro Nonino", 0.75, "oz"),
                SeedLine("Elixir Végétal de la Grande-Chartreuse", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Home on the Range", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Cointreau", 7.5, "ml"),
                SeedLine("Sweet Vermouth", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Honeyed Coffee Gin & Tonic", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Coffee", 45, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
                SeedLine("Tonic", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Honeymoon Cocktail", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Apple Brandy", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Orange Curaçao", 0.5, "oz"),
                SeedLine("Bénédictine", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Honeymoon", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Apple Brandy", 60, "ml"),
                SeedLine("Cointreau", 15, "ml"),
                SeedLine("Bénédictine", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Honeysuckle Daiquiri", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Brown Rum", 60, "ml"),
                SeedLine("Lemon juice", 20, "ml"),
                SeedLine("Orange juice", 15, "ml"),
                SeedLine("Honey Syrup", 20, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Hoodwinked", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 60, "ml"),
                SeedLine("Aperol", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Pineapple juice", 52.5, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Horse’s Neck", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Cognac", 40, "ml"),
                SeedLine("Ginger beer", 120, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Hot Oaxacan Penicillin", glass: "Glass mug", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Glass mug. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Tequila Reposado", 45, "ml"),
                SeedLine("Mezcal", 15, "ml"),
                SeedLine("Ginger syrup", 15, "ml"),
                SeedLine("Honey Syrup", 7.5, "ml"),
                SeedLine("Water", 120, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Hot Toddy", glass: "Glass mug", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Glass mug. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Bourbon Whiskey", 45, "ml"),
                SeedLine("Honey Syrup", 22.5, "ml"),
                SeedLine("Water", 120, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Hotel Valentine", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Campari", 1, "oz"),
                SeedLine("Pasubio", 1, "oz"),
                SeedLine("Aperitivo Cappelletti", 0.25, "oz"),
                SeedLine("Club soda", 1, "splash"),
                SeedLine("Beer", 6, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "House of Gucci Mane", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Amaro Montenegro", 1, "oz"),
                SeedLine("Pineapple juice", 1, "oz"),
                SeedLine("Fino", 0.5, "oz"),
                SeedLine("Chambord", 0.5, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "How Bout Them Salty Apples", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Apple Brandy", 45, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Cynar", 15, "ml"),
                SeedLine("Demerara Syrup", 1, "barspoon"),
                SeedLine("Allspice dram", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Hugo Spritz", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Prosecco", 90, "ml"),
                SeedLine("St-Germain", 60, "ml"),
                SeedLine("Club soda", 30, "ml"),
            ]
        ),
    ]
    private static let importedRecipes7: [SeedRecipe] = [
        SeedRecipe(
            name: "Humm Martini", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Vodka", 1.5, "oz"),
                SeedLine("Fino", 0.75, "oz"),
                SeedLine("Gin", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Apricot liqueur", 0.25, "oz"),
                SeedLine("Strega", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Hummingbird", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Umeshu", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Plum Brandy", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Génépy", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Demerara Syrup", 0.2, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Humuhumunukunukuapua'a", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Orgeat Syrup", 15, "ml"),
                SeedLine("Peychauds Bitters", 2, "dash"),
                SeedLine("Pineapple juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Hurricane", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 120, "ml"),
                SeedLine("Lemon juice", 60, "ml"),
                SeedLine("Passionfruit syrup", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Illegal", glass: "Fizzio", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Fizzio. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Light Rum", 15, "ml"),
                SeedLine("Falernum", 15, "ml"),
                SeedLine("Maraschino", 1, "tsp"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Egg White", 1, "drop", optional: true),
            ]
        ),
        SeedRecipe(
            name: "I’m on Fire", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tabasco", 2, "dash", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pineapple juice", 1, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Honey Syrup", 0.75, "oz"),
                SeedLine("Mezcal", 2, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Income Tax", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Dry Vermouth", 22.5, "ml"),
                SeedLine("Orange juice", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "part"),
            ]
        ),
        SeedRecipe(
            name: "Industry Sour", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Fernet Branca", 30, "ml"),
                SeedLine("Green Chartreuse", 1, "oz"),
                SeedLine("Simple Syrup", 1, "oz"),
                SeedLine("Lime juice", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Insanely Good Gin & Tonic", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Gin", 1.5, "oz"),
                SeedLine("Suze", 0.5, "oz"),
                SeedLine("Lime juice", 0.25, "oz"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Tonic", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Irish Maid", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Irish whiskey", 60, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Cucumber", 2, "slice", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Italicus Spritz", glass: "Wine", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Italicus Rosolio di Bergamotto", 60, "ml"),
                SeedLine("White wine", 60, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
                SeedLine("Club soda", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "J & Tony’s Kold Brew Americano", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Campari", 30, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Coffee", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 7.5, "ml"),
                SeedLine("Club soda", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Jack Rose", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Apple Brandy", 60, "ml"),
                SeedLine("Grenadine Syrup", 22.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Jägerita", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Jägermeister", 60, "ml"),
                SeedLine("Cointreau", 30, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Jakartian Peardition", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Arrack", 1, "oz"),
                SeedLine("Sherry", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pear Brandy", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Grapefruit juice", 0.5, "oz"),
                SeedLine("Orgeat Syrup", 0.5, "oz"),
                SeedLine("Cinnamon syrup", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Japanese cocktail", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Brandy", 60, "ml"),
                SeedLine("Orgeat Syrup", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Jasmine", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Cointreau", 7.5, "ml"),
                SeedLine("Campari", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Jimmy Dean", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mint", 3, "leaf"),
                SeedLine("Bourbon Whiskey", 45, "ml"),
                SeedLine("Honey liqueur", 22.5, "ml"),
                SeedLine("Orange juice", 30, "ml"),
                SeedLine("Tea", 120, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "John Collins", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Club soda", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "John deBary’s Singapore Sling", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Navy Strength Gin", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pineapple juice", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cherry heering", 15, "ml"),
                SeedLine("Grenadine Syrup", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cointreau", 7.5, "ml"),
                SeedLine("Bénédictine", 7.5, "ml"),
                SeedLine("Lime juice", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Juliet & Romeo", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Cucumber", 3, "slice"),
                SeedLine("Mint", 1, "sprig"),
            ]
        ),
        SeedRecipe(
            name: "Jungle Bird", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 45, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Pineapple juice", 45, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Jungle Cruise", glass: "Highball", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Pineapple juice", 1.5, "oz"),
                SeedLine("Gin", 1, "oz"),
                SeedLine("Campari", 1, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Prosecco", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Jungle Spritz", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Prosecco", 90, "ml"),
                SeedLine("Campari", 45, "ml"),
                SeedLine("Club soda", 0, "topUp"),
                SeedLine("Pineapple juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Kahuna's Atoll", glass: "Tiki", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Tiki. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 1.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Sweet Vermouth", 0.75, "oz"),
                SeedLine("Pineapple juice", 1, "oz"),
                SeedLine("Grenadine Syrup", 0.5, "oz"),
                SeedLine("Passionfruit syrup", 0.5, "oz"),
                SeedLine("Lime juice", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Ken Burns Effect", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Sherry", 15, "ml"),
                SeedLine("Maraschino", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Kentucky Flyer", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Maraschino", 22.5, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Keystone Highball", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Whiskey", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("St-Germain", 0.5, "oz"),
                SeedLine("Tea", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Club soda", 4, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Kill-Devil", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rhum agricole", 2, "oz"),
                SeedLine("Green Chartreuse", 0.5, "oz"),
                SeedLine("Demerara Syrup", 0.25, "oz"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "King’s Breakfast", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Italicus Rosolio di Bergamotto", 0.75, "oz"),
                SeedLine("Gin", 0.75, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Strawberry jam", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Kingston Club", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Drambuie", 1.5, "oz"),
                SeedLine("Pineapple juice", 1.5, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Fernet Branca", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
                SeedLine("Club soda", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Kingstone Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Jamaican Rum", 30, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "KIR", glass: "Champagne", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Champagne. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("White wine", 90, "ml"),
                SeedLine("Crème de cassis", 10, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Kiwi Swizzle", glass: "Highball", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Light Rum", 60, "ml"),
                SeedLine("Green Chartreuse", 15, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Demerara Syrup", 15, "ml"),
                SeedLine("Kiwi", 1, "each"),
                SeedLine("Pineapple juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Kiwito", glass: "Rocks", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Cachaça", 1, "oz"),
                SeedLine("Rhum agricole", 1, "oz"),
                SeedLine("Kiwi", 0.5, "part"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Mint", 3, "leaf"),
                SeedLine("Sugar", 2, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Koffie Van Brunt", glass: "Glass mug", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Glass mug. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Dark Rum", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cherry heering", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.75, "oz"),
                SeedLine("Water", 5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Espresso", 1, "oz"),
                SeedLine("Cream", 2, "oz"),
            ]
        ),
        SeedRecipe(
            name: "La Concha", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 45, "ml"),
                SeedLine("Pineapple juice", 37.5, "ml"),
                SeedLine("Coconut water", 30, "ml"),
                SeedLine("Sherry", 7.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 7.5, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "La Louisiane", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Bénédictine", 30, "ml"),
                SeedLine("Absinthe", 5, "ml"),
                SeedLine("Peychauds Bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "La Rosita", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila Reposado", 45, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Dry Vermouth", 15, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "La Vida Buena", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Sweet Vermouth", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Aperol", 22.5, "ml"),
                SeedLine("Orange bitters", 3, "dash"),
            ]
        ),
    ]
    private static let importedRecipes8: [SeedRecipe] = [
        SeedRecipe(
            name: "Lantern Fly", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Jamaican Rum", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Ginger syrup", 0.75, "oz"),
                SeedLine("Amargo-Vallet", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Lavender & Espresso", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 2, "oz"),
                SeedLine("Espresso", 1.25, "oz"),
                SeedLine("Amaro Averna", 0.5, "oz"),
                SeedLine("Coffee liqueur", 0.5, "oz"),
                SeedLine("Lavender syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Layover in Paris", glass: "Wine", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rosé wine", 3, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Club soda", 1, "oz"),
                SeedLine("Grapefruit juice", 0.75, "oz"),
                SeedLine("Pamplemousse Liqueur", 0.75, "oz"),
                SeedLine("Absinthe", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Left Hand", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 45, "ml"),
                SeedLine("Campari", 22.5, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Angostura cocoa bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Lemon drop Martini", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 30, "ml"),
                SeedLine("Triple Sec", 20, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Leña", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 1, "oz"),
                SeedLine("Pineapple juice", 1, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Mezcal", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Gentian Liqueur", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Agave Syrup", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Ancho Reyes", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Limoncello Spritz", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Limoncello", 45, "ml"),
                SeedLine("Prosecco", 30, "ml"),
                SeedLine("Club soda", 20, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Lion’s Tail", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 2, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Allspice dram", 0.5, "oz"),
                SeedLine("Simple Syrup", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Lite Treason", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Vodka", 45, "ml"),
                SeedLine("Coffee liqueur", 15, "ml"),
                SeedLine("Cynar", 15, "ml"),
                SeedLine("Cream", 1, "part", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Simple Syrup", 15, "ml", optional: true, note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Little Italy", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Cynar", 15, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Lodge Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 1, "oz"),
                SeedLine("Campari", 1, "oz"),
                SeedLine("Sweet Vermouth", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Coffee liqueur", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Lone Ranger", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Rosé wine", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Long Island Ice Tea", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Vodka", 15, "ml"),
                SeedLine("Tequila Blanco", 15, "ml"),
                SeedLine("Light Rum", 15, "ml"),
                SeedLine("Gin", 15, "ml"),
                SeedLine("Cointreau", 15, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 20, "ml"),
                SeedLine("Cola", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Lost Lake", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Jamaican Rum", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Pineapple juice", 0.5, "oz"),
                SeedLine("Passionfruit syrup", 0.75, "oz"),
                SeedLine("Maraschino", 0.25, "oz"),
                SeedLine("Campari", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Love & Murder", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Green Chartreuse", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Saline solution", 5, "drop"),
            ]
        ),
        SeedRecipe(
            name: "Lucien Gaudin", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Cointreau", 15, "ml"),
                SeedLine("Dry Vermouth", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Lust for Life", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz"),
                SeedLine("Sherry", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Orgeat Syrup", 0.75, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Pineapple juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mamie Taylor", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Scotch whiskey", 2, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Ginger beer", 4, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Man O' War", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 45, "ml"),
                SeedLine("Orange Curaçao", 15, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Simple Syrup", 2.5, "ml", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Manager's Meeting", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 52.5, "ml"),
                SeedLine("Amaro Montenegro", 22.5, "ml"),
                SeedLine("Cointreau", 15, "ml"),
                SeedLine("Mole Bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Mango Mule", glass: "Julep", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Julep. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Ginger beer", 45, "ml"),
                SeedLine("Cucumber", 5, "slice"),
                SeedLine("Honey Syrup", 30, "ml"),
                SeedLine("Mango puree", 45, "ml"),
                SeedLine("Lime juice", 45, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Maracuya Caipirinha", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cachaça", 1.5, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Passionfruit puree", 0.5, "oz"),
                SeedLine("Peach liqueur", 0.5, "oz"),
                SeedLine("Absinthe", 4, "dash"),
                SeedLine("Lime", 2, "wheel"),
            ]
        ),
        SeedRecipe(
            name: "Maracuyá Mojito", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 60, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Passionfruit syrup", 30, "ml"),
                SeedLine("Mint", 4, "leaf"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Margarita Soda", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Agave Syrup", 22.5, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Marigold Mule", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Ginger beer", 90, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Marseilles Rhum", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rhum agricole", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Bénédictine", 0.75, "oz"),
                SeedLine("Green Chartreuse", 0.75, "oz"),
                SeedLine("Lime juice", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Martinez", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Sweet Vermouth", 45, "ml"),
                SeedLine("Maraschino", 1, "tsp"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Mary Celeste", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz"),
                SeedLine("Campari", 0.75, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Orgeat Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mary Pickford", glass: "Fizzio", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Fizzio. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 45, "ml"),
                SeedLine("Pineapple juice", 45, "ml"),
                SeedLine("Maraschino", 7.5, "ml"),
                SeedLine("Grenadine Syrup", 5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Matador", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 22.5, "ml"),
                SeedLine("Dry Curaçao", 22.5, "ml"),
                SeedLine("Dry Vermouth", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Medicina Latina", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 60, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Honey Syrup", 10, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Ginger syrup", 10, "ml"),
                SeedLine("Mezcal", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Merry Spritzmas", glass: "Tiki", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Tiki. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Aperol", 0.75, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Tawny Port", 15, "ml"),
                SeedLine("Cognac", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Falernum", 0.5, "oz"),
                SeedLine("Fig jam", 2, "barspoon"),
                SeedLine("Cardamom bitters", 1, "dash"),
                SeedLine("Prosecco", 2.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mexican Firing Squad", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 60, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Grenadine Syrup", 22.5, "ml"),
                SeedLine("Angostura aromatic bitters", 5, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Mexican Razor Blade", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 60, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Cucumber", 2, "slice"),
            ]
        ),
        SeedRecipe(
            name: "Mezcal Margarita", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 60, "ml"),
                SeedLine("Cointreau", 30, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Mezcal Mule", glass: "Highball", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Ginger beer", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Passionfruit syrup", 0.75, "oz"),
                SeedLine("Agave Syrup", 0.5, "oz"),
                SeedLine("Cucumber", 3, "slice"),
            ]
        ),
        SeedRecipe(
            name: "Mezchine Head", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 45, "ml"),
                SeedLine("Cynar", 15, "ml"),
                SeedLine("Pineapple juice", 30, "ml"),
                SeedLine("Honey ginger syrup", 22.5, "ml"),
                SeedLine("Lime juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Mickey Finn", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Navy Strength Gin", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dry Vermouth", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Absinthe", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Crème de menthe", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Midnight Marauder No. 2", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 1, "oz"),
                SeedLine("Sweet Vermouth", 0.5, "oz"),
                SeedLine("Coffee liqueur", 0.5, "oz"),
                SeedLine("Mezcal", 0.25, "oz"),
                SeedLine("Orange Curaçao", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "MIG Royale", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 1, "oz"),
                SeedLine("Cointreau", 0.75, "oz"),
                SeedLine("Maraschino", 0.5, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
            ]
        ),
    ]
    private static let importedRecipes9: [SeedRecipe] = [
        SeedRecipe(
            name: "Miš Maš", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Orange Soda", 200, "ml"),
                SeedLine("Red wine", 100, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Misi’s Negroni Sour", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 22.5, "ml"),
                SeedLine("Campari", 22.5, "ml"),
                SeedLine("Vermouth Bianco", 22.5, "ml"),
                SeedLine("Orange juice", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Egg White", 1, "part"),
            ]
        ),
        SeedRecipe(
            name: "Missionary’s Downfall", glass: "Hurricane", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Light Rum", 30, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Mint", 15, "leaf"),
                SeedLine("Peach liqueur", 15, "ml"),
                SeedLine("Pineapple juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "M&M Mezcal Montenegro", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Amaro Montenegro", 30, "ml"),
                SeedLine("Mezcal", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Modern Medicine", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 45, "ml"),
                SeedLine("Aperol", 15, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Islay Scotch Whiskey", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Molasses Energy Balances", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Green Chartreuse", 0.25, "oz"),
                SeedLine("Pineapple juice", 0.75, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Honey Syrup", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Moment in the Sun", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Apple Brandy", 1, "oz"),
                SeedLine("Mezcal", 1, "oz"),
                SeedLine("Honey Syrup", 0.75, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Monk’s Respite", glass: "Rocks", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Coconut water", 3, "oz"),
                SeedLine("Gin", 1.5, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Honey Syrup", 7.5, "ml"),
                SeedLine("Yellow Chartreuse", 0.25, "oz"),
                SeedLine("Club soda", 1, "oz"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Monte Cassino", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 0.75, "oz"),
                SeedLine("Bénédictine", 0.75, "oz"),
                SeedLine("Yellow Chartreuse", 0.75, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Monte Mule Recipe", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Vodka", 30, "ml"),
                SeedLine("Amaro Montenegro", 30, "ml"),
                SeedLine("Ginger beer", 30, "ml"),
                SeedLine("Lime juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Montenegro Spritz", glass: "Wine", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Amaro Montenegro", 60, "ml"),
                SeedLine("Prosecco", 90, "ml"),
                SeedLine("Club soda", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "More Supreme", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rhum agricole", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Demerara Syrup", 15, "ml"),
                SeedLine("Campari", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Morning Glory Fizz", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Scotch whiskey", 60, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Lime juice", 7.5, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Absinthe", 1, "barspoon"),
                SeedLine("Egg White", 1, "each"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Mosquito", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 0.75, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Ginger syrup", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Campari", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mr. Brown", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Coffee liqueur", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Simple Syrup", 1, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Orange bitters", 1, "dash"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Mucho Picchu", glass: "Champagne", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Champagne. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pisco", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Maraschino", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Grapefruit juice", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Mule in Paradise", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Ginger syrup", 15, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
                SeedLine("Club soda", 90, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Naked and Famous", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 22.5, "ml"),
                SeedLine("Yellow Chartreuse", 22.5, "ml"),
                SeedLine("Aperol", 22.5, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Navy Grog", glass: "Rocks", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Brown Rum", 1, "oz"),
                SeedLine("Jamaican Rum", 1, "oz"),
                SeedLine("Demerara Rum", 1, "oz"),
                SeedLine("Honey Syrup", 1, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Grapefruit juice", 0.75, "oz"),
                SeedLine("Allspice dram", 3, "dash"),
                SeedLine("Crushed ice", 3, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Needle in the Hay", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Islay Scotch Whiskey", 30, "ml"),
                SeedLine("Apple Brandy", 22.5, "ml"),
                SeedLine("Maple syrup", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Negroni Sbagliato", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Prosecco", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Negroski", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Vodka", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Neruda", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Grenadine Syrup", 30, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Cinnamon syrup", 15, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "New Fashioned", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Sake", 60, "ml"),
                SeedLine("Cocchi Aperitivo Americano", 30, "ml"),
                SeedLine("Red wine", 30, "ml"),
                SeedLine("Grapefruit bitters", 3, "dash"),
                SeedLine("Sugar", 1, "cube", optional: true),
            ]
        ),
        SeedRecipe(
            name: "New York Sour", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Whiskey", 60, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Egg White", 1, "drop", optional: true),
                SeedLine("Red wine", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Nice (by Way of Antibes)", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Bénédictine", 30, "ml"),
                SeedLine("Grapefruit juice", 60, "ml"),
                SeedLine("Club soda", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Night Nurse", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Jamaican Rum", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Punt e Mes", 1, "oz"),
                SeedLine("Campari", 0.75, "oz"),
                SeedLine("Overproof Rum", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cynar", 0.25, "oz"),
                SeedLine("Crème de banane", 1, "barspoon"),
                SeedLine("Coffee liqueur", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Non-Alc Hurricane", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Passionfruit syrup", 22.5, "ml"),
                SeedLine("Grenadine Syrup", 7.5, "ml"),
                SeedLine("Club soda", 0, "topUp"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Norwegian Paralysis", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Aquavit", 45, "ml"),
                SeedLine("Orgeat Syrup", 7.5, "ml"),
                SeedLine("Demerara Syrup", 7.5, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Pineapple juice", 45, "ml"),
                SeedLine("Orange juice", 45, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Not Far From A Tree", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mint", 12, "leaf", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Yellow Chartreuse", 30, "ml"),
                SeedLine("Apple Brandy", 30, "ml"),
                SeedLine("Pear liqueur", 60, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Lime juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "OAK->KIN", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Jamaican Rum", 15, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Dry Vermouth", 15, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Oaxaca Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 1, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz"),
                SeedLine("Cynar", 0.5, "oz"),
                SeedLine("Aperol", 0.5, "oz"),
                SeedLine("Mole Bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Oaxaca Old Fashioned", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila Reposado", 45, "ml"),
                SeedLine("Mezcal", 15, "ml"),
                SeedLine("Agave Syrup", 7.5, "ml"),
                SeedLine("Mole Bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Oaxacanite", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Tequila Blanco", 30, "ml"),
                SeedLine("Honey Syrup", 22.5, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Obituary", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 82.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dry Vermouth", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Absinthe", 6, "dash", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Ol’ Poet’s Smoke", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Scotch whiskey", 60, "ml"),
                SeedLine("Amaro Montenegro", 15, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Old Cuban", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 45, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Mint", 6, "sprig"),
                SeedLine("Simple Syrup", 30, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Champagne", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Old Flame", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Triple Sec", 15, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Orange juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Old Friend", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Campari", 15, "ml"),
                SeedLine("St-Germain", 7.5, "ml"),
                SeedLine("Grapefruit juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Old Haitian", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rhum agricole", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Demerara Syrup", 15, "ml"),
                SeedLine("Dry Curaçao", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
                SeedLine("Champagne", 60, "ml"),
            ]
        ),
    ]
    private static let importedRecipes10: [SeedRecipe] = [
        SeedRecipe(
            name: "Old Pal", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 45, "ml"),
                SeedLine("Dry Vermouth", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Old Salt", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Saline solution", 2, "dash"),
                SeedLine("Grapefruit juice", 120, "ml"),
            ]
        ),
        SeedRecipe(
            name: "On the Avenue", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 0.5, "oz"),
                SeedLine("Cognac", 0.5, "oz"),
                SeedLine("Campari", 0.5, "oz"),
                SeedLine("Cynar", 0.5, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Padua Paloma", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila Blanco", 1.5, "oz"),
                SeedLine("Aperol", 0.75, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Grapefruit juice", 3, "oz"),
                SeedLine("Club soda", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Painkiller (NA)", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pineapple juice", 60, "ml"),
                SeedLine("Orange juice", 30, "ml"),
                SeedLine("Cream of Coconut", 45, "ml"),
                SeedLine("Tonic", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Painkiller", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pineapple juice", 4, "oz"),
                SeedLine("Orange juice", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cream of Coconut", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Palmetto No. 1", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Jamaican Rum", 60, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Palmetto No. 2", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Brown Rum", 30, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Orange bitters", 1, "dash"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Pan American Clipper", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Apple Brandy", 60, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Grenadine Syrup", 5, "ml"),
                SeedLine("Simple Syrup", 5, "ml"),
                SeedLine("Absinthe", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Pancho Villa", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 45, "ml"),
                SeedLine("Gin", 15, "ml"),
                SeedLine("Apricot Brandy", 15, "ml"),
                SeedLine("Cherry heering", 15, "ml"),
                SeedLine("Lime juice", 7.5, "ml"),
                SeedLine("Club soda", 0, "topUp"),
                SeedLine("Pineapple juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Paper Airplane", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 22.5, "ml"),
                SeedLine("Triple Sec", 22.5, "ml"),
                SeedLine("Aperol", 22.5, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Paradise", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Apricot Brandy", 20, "ml"),
                SeedLine("Orange juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Paris is Burning", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Gin", 30, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Pineapple juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Parisien Mojito", glass: "Highball", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Light Rum", 60, "ml"),
                SeedLine("Mint", 12, "leaf"),
                SeedLine("St-Germain", 45, "ml"),
                SeedLine("Lime juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Pasión", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Aperol", 15, "ml"),
                SeedLine("Passionfruit syrup", 22.5, "ml"),
                SeedLine("Club soda", 90, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Pear Martini", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Pear Brandy", 30, "ml"),
                SeedLine("Dry Vermouth", 30, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Pearl Diver", glass: "Tiki", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Tiki. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Orange juice", 1, "oz"),
                SeedLine("Gardenia Mix", 0.75, "oz"),
                SeedLine("Demerara Rum", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Brown Rum", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Jamaican Rum", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Falernum", 1, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Crushed ice", 6, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Pegu Club", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Cointreau", 22.5, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Penicillin", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Scotch whiskey", 60, "ml"),
                SeedLine("Islay Scotch Whiskey", 7.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Honey Syrup", 22.5, "ml"),
                SeedLine("Ginger", 2, "slice"),
            ]
        ),
        SeedRecipe(
            name: "Pete’s Word", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Islay Scotch Whiskey", 22.5, "ml"),
                SeedLine("Maraschino", 22.5, "ml"),
                SeedLine("Green Chartreuse", 22.5, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Pimm’s Cup", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Pimm’s #1", 60, "ml"),
                SeedLine("Lemon soda", 6, "oz"),
                SeedLine("Cucumber", 4, "slice"),
                SeedLine("Lemon", 4, "slice"),
                SeedLine("Strawberry", 4, "slice"),
            ]
        ),
        SeedRecipe(
            name: "Piña Colada (Cuban Style)", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Demerara Rum", 60, "ml"),
                SeedLine("Pineapple juice", 120, "ml"),
                SeedLine("Lime juice", 7.5, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Piña Colada", glass: "Hurricane", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Light Rum", 50, "ml"),
                SeedLine("Cream of Coconut", 30, "ml"),
                SeedLine("Pineapple juice", 50, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Piña Verde", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Green Chartreuse", 45, "ml"),
                SeedLine("Pineapple juice", 45, "ml"),
                SeedLine("Cream of Coconut", 22.5, "ml"),
                SeedLine("Lime juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Pinch Hitter", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Lemon juice", 2, "oz"),
                SeedLine("Ginger syrup", 1, "oz"),
                SeedLine("Apple cider vinegar", 1, "barspoon"),
                SeedLine("Aquafaba", 15, "ml"),
                SeedLine("Saline solution", 6, "drop", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Pineapple Daiquiri", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pineapple juice", 1, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Pink Lady", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Apple Brandy", 15, "ml"),
                SeedLine("Grenadine Syrup", 15, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Egg White", 1, "part"),
            ]
        ),
        SeedRecipe(
            name: "Pinky Gonzales", glass: "Highball", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Tequila Reposado", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 1, "oz"),
                SeedLine("Dry Curaçao", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Orgeat Syrup", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Pisco Sour", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pisco", 60, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 20, "ml"),
                SeedLine("Egg White", 1, "drop", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Pistachio Martini", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vanilla Vodka", 60, "ml"),
                SeedLine("Amaretto", 10, "ml"),
                SeedLine("Blue Curaçao", 2.5, "ml"),
                SeedLine("Pistachio cream liqueur", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Planter’s Punch", glass: "Hurricane", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Jamaican Rum", 45, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Simple Syrup", 30, "ml"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Poet’s Dream", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 22.5, "ml"),
                SeedLine("Dry Vermouth", 0.75, "oz"),
                SeedLine("Bénédictine", 15, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Poolside Gossip", glass: "Wine", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Peach liqueur", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Strawberry", 1, "each"),
                SeedLine("Peychauds Bitters", 2, "dash"),
                SeedLine("Prosecco", 3, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Poppa’s Pride", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Ginger syrup", 30, "ml"),
                SeedLine("Lemon", 2, "wedge"),
                SeedLine("Mint", 5, "leaf"),
                SeedLine("Club soda", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Porn Star Martini", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vanilla Vodka", 60, "ml"),
                SeedLine("Passoã", 15, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Champagne", 60, "ml", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Port Light", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
                SeedLine("Grenadine Syrup", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Pousse Café", glass: "Shot", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Shot. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Grenadine Syrup", 7.5, "ml"),
                SeedLine("Crème de Cacao (Dark)", 7.5, "ml"),
                SeedLine("Crème de menthe", 7.5, "ml"),
                SeedLine("Green Chartreuse", 7.5, "ml"),
                SeedLine("Cognac", 7.5, "ml"),
                SeedLine("Absinthe", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Prado", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Maraschino", 15, "ml"),
                SeedLine("Egg White", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Prime Inspector", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Apple Brandy", 30, "ml"),
                SeedLine("Amaro Averna", 30, "ml"),
                SeedLine("Punt e Mes", 30, "ml"),
                SeedLine("Peychauds Bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Prince Charles Don’t Surf", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Orgeat Syrup", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Beer", 120, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
    ]
    private static let importedRecipes11: [SeedRecipe] = [
        SeedRecipe(
            name: "Prodigal Son", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Amaro CioCiaro", 0.5, "oz"),
                SeedLine("Crème de Pêche", 1, "tsp", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Elixir Végétal de la Grande-Chartreuse", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Prospector Cocktail", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Cognac", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Green Chartreuse", 0.5, "oz"),
                SeedLine("Cointreau", 0.5, "oz"),
                SeedLine("Crème de Cacao (White)", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Puebla York", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 1.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Tequila Reposado", 0.75, "oz"),
                SeedLine("Cynar", 0.5, "oz"),
                SeedLine("Crème de cassis", 0.5, "oz"),
                SeedLine("Mole Bitters", 0.5, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Queen of the Rodeo", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Vodka", 60, "ml"),
                SeedLine("Maraschino", 7.5, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Grapefruit juice", 22.5, "ml"),
                SeedLine("Grenadine Syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Queen's Park Hotel Super Cocktail", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 45, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Grenadine Syrup", 15, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Queens Park Swizzle", glass: "Highball", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Dark Rum", 60, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Mint", 5, "sprig"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
                SeedLine("Peychauds Bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Quilty", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Sherry", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Coffee liqueur", 22.5, "ml"),
                SeedLine("Bourbon Whiskey", 15, "ml"),
                SeedLine("Islay Scotch Whiskey", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Rabbit Szn", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Ginger syrup", 22.5, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Rabo de Galo", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Cachaça", 45, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Cynar", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Rainy Day Fund", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 45, "ml"),
                SeedLine("Dry Vermouth", 22.5, "ml"),
                SeedLine("Italicus Rosolio di Bergamotto", 22.5, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Ramos Fizz", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Cream", 45, "ml"),
                SeedLine("Egg White", 15, "ml"),
                SeedLine("Orange Flower Water", 6, "dash"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Rapscallion", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 1.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pedro Ximénez", 0.75, "oz"),
                SeedLine("Pernod", 0.5, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Rattlesnake", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Absinthe", 2, "dash"),
                SeedLine("Egg White", 1, "each"),
            ]
        ),
        SeedRecipe(
            name: "Red Hook", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Maraschino", 15, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Red Morning Light", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 45, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Dry Vermouth", 15, "ml"),
                SeedLine("Coffee liqueur", 15, "ml"),
                SeedLine("Mole Bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Refajo", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Beer", 8, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cola", 8, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Remember the Alimony", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Sherry", 37.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cynar", 37.5, "ml"),
                SeedLine("Gin", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Remember the Maine", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Cherry heering", 2, "barspoon"),
                SeedLine("Absinthe", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Revolver", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Coffee liqueur", 15, "ml"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Rib Tickler", glass: "Wine", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dry Vermouth", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Suze", 22.5, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Ric Pear Blanc", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vermouth Bianco", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Pear Brandy", 15, "ml"),
                SeedLine("Ginger syrup", 7.5, "ml"),
                SeedLine("Egg White", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Risorgimento d’Italia", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 1.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Campari", 0.75, "oz"),
                SeedLine("Orange juice", 3, "oz"),
                SeedLine("Grenadine Syrup", 1, "barspoon"),
                SeedLine("Absinthe", 2, "dash", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Rob Roy No. 3", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dry Vermouth", 15, "ml"),
                SeedLine("Vermouth Bianco", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Rocinante", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz"),
                SeedLine("Gentian Liqueur", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Italicus Rosolio di Bergamotto", 0.5, "oz"),
                SeedLine("Honey Syrup", 1, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Rocket Power", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Balsamic vinegar", 3, "drop"),
                SeedLine("Arugula", 8, "leaf"),
            ]
        ),
        SeedRecipe(
            name: "Roman Holiday", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 1, "oz"),
                SeedLine("Amaro Averna", 1, "oz"),
                SeedLine("Campari", 0.5, "oz"),
                SeedLine("Pineapple juice", 1, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Cold brew coffee", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Rome With a View", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Campari", 30, "ml"),
                SeedLine("Dry Vermouth", 30, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Room Key", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 45, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Ginger syrup", 22.5, "ml"),
                SeedLine("Angostura aromatic bitters", 8, "dash"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Rubino Tequila Spritz", glass: "Wine", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 1, "oz"),
                SeedLine("Italicus Rosolio di Bergamotto", 0.75, "oz"),
                SeedLine("Lemon juice", 0.25, "oz"),
                SeedLine("Prosecco", 3, "oz"),
                SeedLine("Orange Soda", 2, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Rum Old Fashioned", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Dark Rum", 50, "ml"),
                SeedLine("Simple Syrup", 5, "ml"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Russian Spring Punch", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 25, "ml"),
                SeedLine("Lemon juice", 25, "ml"),
                SeedLine("Crème de cassis", 15, "ml"),
                SeedLine("Simple Syrup", 10, "ml"),
                SeedLine("Champagne", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Rusty Ringo", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Apple Brandy", 52.5, "ml"),
                SeedLine("Scotch whiskey", 7.5, "ml"),
                SeedLine("Drambuie", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Saisonnière", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 30, "ml"),
                SeedLine("Pear Brandy", 22.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Demerara Syrup", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Sakura Martini", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Sake", 2.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Gin", 1, "oz"),
                SeedLine("Maraschino", 0.25, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Saladito", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 2, "oz"),
                SeedLine("Honey Syrup", 0.75, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "San Luis Sour", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 60, "ml"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Orange juice", 0.75, "oz"),
                SeedLine("Honey Syrup", 0.33, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cinnamon syrup", 0.33, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Sana Sana", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Navy Strength Gin", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Mango puree", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Garlic falernum", 0.25, "oz"),
                SeedLine("Demerara Syrup", 0.25, "oz"),
                SeedLine("Allspice dram", 1, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Sang Amer", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila Blanco", 30, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Aperol", 15, "ml"),
                SeedLine("Blood Orange Juice", 45, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Saturn", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
                SeedLine("Orgeat Syrup", 7.5, "ml"),
                SeedLine("Falernum", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Sauvignon Blanc Punch", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("White wine", 3, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Aperol", 0.5, "oz"),
                SeedLine("Grapefruit juice", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Simple Syrup", 0.25, "oz"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
    ]
    private static let importedRecipes12: [SeedRecipe] = [
        SeedRecipe(
            name: "Save the Robots", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 1.25, "oz"),
                SeedLine("Apple Brandy", 0.5, "oz"),
                SeedLine("Cynar", 0.75, "oz"),
                SeedLine("Yellow Chartreuse", 0.5, "oz"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Savoy Special #1", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Dry Vermouth", 30, "ml"),
                SeedLine("Grenadine Syrup", 7.5, "ml"),
                SeedLine("Absinthe", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Scorched Earth", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Cynar", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Orange bitters", 2, "dash", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Scorpion Bowl", glass: "Tiki", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Tiki. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Orange juice", 180, "ml"),
                SeedLine("Lemon juice", 120, "ml"),
                SeedLine("Orgeat Syrup", 45, "ml"),
                SeedLine("Light Rum", 180, "ml"),
                SeedLine("Brandy", 30, "ml"),
                SeedLine("Crushed ice", 480, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Scotch and Coconut", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Dark Rum", 30, "ml"),
                SeedLine("Scotch whiskey", 30, "ml"),
                SeedLine("Coconut water", 15, "ml"),
                SeedLine("Cointreau", 7.5, "ml"),
                SeedLine("Demerara Syrup", 1, "barspoon"),
                SeedLine("Mole Bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Scotch Dram", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Sweet Vermouth", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Drambuie", 0.25, "oz"),
                SeedLine("Peychauds Bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Scotch Sling", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Islay Scotch Whiskey", 60, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
                SeedLine("Maraschino", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Screaming Orgasm", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 37.5, "ml"),
                SeedLine("Coffee liqueur", 37.5, "ml"),
                SeedLine("Amaretto", 37.5, "ml"),
                SeedLine("Baileys Irish Cream", 37.5, "ml"),
                SeedLine("Cream", 37.5, "ml"),
                SeedLine("Milk", 37.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Sea Legs", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Islay Scotch Whiskey", 1, "oz"),
                SeedLine("Mezcal", 1, "oz"),
                SeedLine("Orgeat Syrup", 22.5, "ml"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Celery bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Second Line Season", glass: "Rocks", method: "Layered",
            instructions: "Preparation reference: layered. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "layered"],
            lines: [
                SeedLine("Apple Brandy", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Amaro Montenegro", 2, "barspoon"),
                SeedLine("Maraschino", 1, "barspoon"),
                SeedLine("Boker's bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Second Serve", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Amaro Montenegro", 1, "oz"),
                SeedLine("Sherry", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 1, "oz"),
                SeedLine("Simple Syrup", 0.75, "oz"),
            ]
        ),
        SeedRecipe(
            name: "See You on Wednesday", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Chilli Pepper", 2, "slice"),
                SeedLine("Cilantro", 1, "sprig"),
                SeedLine("Agave Syrup", 22.5, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Saline solution", 3, "drop"),
            ]
        ),
        SeedRecipe(
            name: "Seelbach", glass: "Champagne", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Champagne. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 30, "ml"),
                SeedLine("Cointreau", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 5, "dash"),
                SeedLine("Peychauds Bitters", 5, "dash"),
                SeedLine("Champagne", 90, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Sentimental Gentleman", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 60, "ml"),
                SeedLine("Bénédictine", 15, "ml"),
                SeedLine("Walnut Liqueur", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Seven Seas Swizzle", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Arrack", 60, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Sex on the Beach", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Vodka", 40, "ml"),
                SeedLine("Peach liqueur", 20, "ml"),
                SeedLine("Orange juice", 40, "ml"),
                SeedLine("Cranberry juice", 40, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Shade Thrower", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Amaro Averna", 15, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Aperol", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Shady Grove", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vermouth Bianco", 1.33, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Suze", 0.75, "oz"),
                SeedLine("Apple Brandy", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Simple Syrup", 0.33, "oz"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Salt", 1, "pinch"),
                SeedLine("Grapefruit soda", 2.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Shaft", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cold brew coffee", 60, "ml"),
                SeedLine("Vodka", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Baileys Irish Cream", 30, "ml"),
                SeedLine("Coffee liqueur", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Shannon Tebay’s Paloma", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Club soda", 2, "oz"),
                SeedLine("Tequila Blanco", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Grapefruit juice", 1.5, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Shliva Sour", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Plum Brandy", 60, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Honey Syrup", 22.5, "ml"),
                SeedLine("St-Germain", 7.5, "ml"),
                SeedLine("Egg White", 1, "part", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Shoot the Moon", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Pear Brandy", 15, "ml"),
                SeedLine("Cinnamon syrup", 7.5, "ml"),
                SeedLine("Grapefruit bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Siesta", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Grapefruit juice", 15, "ml"),
                SeedLine("Campari", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Silhouettes", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Plum Brandy", 0.5, "oz"),
                SeedLine("Vanilla syrup", 0.5, "oz"),
                SeedLine("Grenadine Syrup", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Sin Cyn", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 30, "ml"),
                SeedLine("Cynar", 30, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Singapore Sling", glass: "Hurricane", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Hurricane. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Cherry heering", 15, "ml"),
                SeedLine("Cointreau", 7.5, "ml"),
                SeedLine("Bénédictine", 7.5, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Grenadine Syrup", 10, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Pineapple juice", 120, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Single Village Fix", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Pineapple Syrup", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Sitting Pretty", glass: "Highball", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Light Rum", 2, "oz"),
                SeedLine("Coconut water", 1, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Grapefruit soda", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Sleeping Tiger", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 1.5, "oz"),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Ginger syrup", 0.25, "oz"),
                SeedLine("Honey Syrup", 0.25, "oz"),
                SeedLine("Pineapple juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Slow Comfortable Screw Against The Wall", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Vodka", 45, "ml"),
                SeedLine("Southern Comfort", 15, "ml"),
                SeedLine("Orange juice", 90, "ml"),
                SeedLine("Sloe Gin", 15, "ml"),
                SeedLine("Galliano", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "SmokeRoni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 15, "ml"),
                SeedLine("Tequila Blanco", 15, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Smoky Embrace", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 1.5, "oz"),
                SeedLine("Mezcal", 0.5, "oz"),
                SeedLine("Maple syrup", 0.5, "oz"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Rosemary", 1, "sprig", optional: true, note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Smooth Kiss", glass: "Wine", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 40, "ml"),
                SeedLine("Apple Juice", 20, "ml"),
                SeedLine("Lime juice", 20, "ml"),
                SeedLine("Rose syrup", 10, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Snake Eyes", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Coconut water", 60, "ml"),
                SeedLine("Lime juice", 7.5, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Crème de banane", 1, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Sno-Cone", glass: "Absinthe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Absinthe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Crème de Cacao (White)", 22.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Cocchi Aperitivo Americano", 15, "ml"),
                SeedLine("Blue Curaçao", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cinnamon syrup", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Society Street", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 1.5, "oz"),
                SeedLine("Cognac", 0.5, "oz"),
                SeedLine("Sweet Vermouth", 0.5, "oz"),
                SeedLine("Peach liqueur", 0.25, "oz"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Sour Strawberry Highball", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila", 2, "oz"),
                SeedLine("Strawberry shrub syrup", 1, "oz"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "South Slope", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 22.5, "ml"),
                SeedLine("Aperol", 22.5, "ml"),
                SeedLine("Lillet Blanc", 22.5, "ml"),
                SeedLine("Cointreau", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Spaceface from Young American", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml"),
                SeedLine("Pineapple Syrup", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Honey", 7.5, "ml"),
                SeedLine("Crème de menthe", 1, "barspoon"),
                SeedLine("Lime", 1, "wedge"),
                SeedLine("Mint", 6, "leaf"),
            ]
        ),
        SeedRecipe(
            name: "Spaghetti Western", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila Reposado", 30, "ml"),
                SeedLine("Amaro Nonino", 22.5, "ml"),
                SeedLine("Mezcal", 15, "ml"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
    ]
    private static let importedRecipes13: [SeedRecipe] = [
        SeedRecipe(
            name: "Spanish Monk", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 1.5, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Green Chartreuse", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Egg White", 1, "each"),
            ]
        ),
        SeedRecipe(
            name: "Spicy Fifty", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 50, "ml"),
                SeedLine("St-Germain", 15, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Honey Syrup", 10, "ml"),
                SeedLine("Chilli Pepper", 2, "slice"),
            ]
        ),
        SeedRecipe(
            name: "Spindrift", glass: "Wine", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Jamaican Rum", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Demerara Rum", 45, "ml"),
                SeedLine("Light Rum", 30, "ml"),
                SeedLine("Orange juice", 90, "ml"),
                SeedLine("Lemon juice", 60, "ml"),
                SeedLine("Passionfruit syrup", 30, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Vanilla Extract", 2.5, "ml"),
                SeedLine("Crushed ice", 600, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Split Decision", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Blended Scotch Whisky", 1, "oz"),
                SeedLine("Apple Brandy", 1, "oz"),
                SeedLine("Aperol", 0.25, "oz"),
                SeedLine("Vanilla syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Squeaky Wheel", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Coffee liqueur", 22.5, "ml"),
                SeedLine("Amaretto", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "St. John Frizell’s Irish Coffee", glass: "Glass mug", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Glass mug. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Irish whiskey", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Simple Syrup", 1, "oz"),
                SeedLine("Espresso", 45, "ml"),
                SeedLine("Cream", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "St. Regis Julep", glass: "Julep", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Julep. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Rye whiskey", 1.5, "oz"),
                SeedLine("Jamaican Rum", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Demerara Syrup", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Grenadine Syrup", 0.5, "barspoon"),
                SeedLine("Mint", 6, "leaf"),
            ]
        ),
        SeedRecipe(
            name: "Star", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Apple Brandy", 60, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Simple Syrup", 1, "barspoon"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Step Into Liquid", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Pineapple Rum", 45, "ml"),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Punt e Mes", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Stinger", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Cognac", 50, "ml"),
                SeedLine("Crème de menthe", 20, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Stork Club", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Triple Sec", 30, "ml"),
                SeedLine("Orange juice", 45, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Strawberry Daiquiri", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 45, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
                SeedLine("Sherry", 15, "ml", optional: true),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Strawberry", 2, "each"),
            ]
        ),
        SeedRecipe(
            name: "Strawberry Roan", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 2, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Green Chartreuse", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Simple Syrup", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Strawberry soda", 4, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Strictly Business", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 1.5, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Honey Syrup", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Sherry", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Sweet Vermouth", 0.25, "oz"),
                SeedLine("Bouquet bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Štrukani Pelin", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Pelinkovac", 30, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Tonic", 50, "ml", optional: true),
            ]
        ),
        SeedRecipe(
            name: "Suffering Bastard", glass: "Tiki", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Tiki. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cognac", 30, "ml"),
                SeedLine("Gin", 30, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Ginger beer", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Sunflower Cocktail Recipe", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 22.5, "ml"),
                SeedLine("St-Germain", 22.5, "ml"),
                SeedLine("Cointreau", 22.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Absinthe", 1, "rinse"),
            ]
        ),
        SeedRecipe(
            name: "Suze Greenburg", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 1.25, "oz"),
                SeedLine("Suze", 0.75, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Carrot juice", 0.5, "oz"),
                SeedLine("Honey Syrup", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "T. Summer Night", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Prosecco", 90, "ml"),
                SeedLine("St-Germain", 30, "ml"),
                SeedLine("Gin", 15, "ml"),
                SeedLine("Mint", 6, "leaf"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Club soda", 20, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tango Nuevo", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Dark Rum", 45, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
                SeedLine("Coffee liqueur", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tea Time", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tea", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Peach syrup", 30, "ml"),
                SeedLine("Ginger beer", 0, "topUp"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Telekinesis", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Yellow Chartreuse", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Temperance Grapefruit Collins", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Grapefruit juice", 60, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Tequila Daisy", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cointreau", 22.5, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tequila Matador", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 30, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Pineapple juice", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tequila Old Fashioned", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tequila Reposado", 60, "ml"),
                SeedLine("Agave Syrup", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Tequila Spritz", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Tequila Blanco", 300, "ml"),
                SeedLine("Aperol", 202.5, "ml"),
                SeedLine("Sweet Vermouth", 202.5, "ml"),
                SeedLine("Orange bitters", 0.25, "barspoon"),
                SeedLine("Tonic", 0, "topUp", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Terra Firma", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Japanese Whiskey", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Apple Brandy", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Vermouth Bianco", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Bénédictine", 0.25, "oz"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Teton Tanya", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Aperol", 1, "oz"),
                SeedLine("Cynar", 1, "oz"),
                SeedLine("Rye whiskey", 1, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Thad Vogler’s El Presidente", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Light Rum", 60, "ml"),
                SeedLine("Vermouth Bianco", 15, "ml"),
                SeedLine("Grenadine Syrup", 1, "barspoon"),
                SeedLine("Cointreau", 1, "barspoon"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "The Brave", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Mezcal", 1, "oz"),
                SeedLine("Tequila Blanco", 1, "oz"),
                SeedLine("Amaro Averna", 0.5, "oz"),
                SeedLine("Dry Curaçao", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "The Coffee House", glass: "Glass mug", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Glass mug. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 1.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Coffee liqueur", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "The Cutter", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Whiskey", 37.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Campari", 22.5, "ml"),
                SeedLine("Amaro Montenegro", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "The Dead Rabbit", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Tequila Blanco", 22.5, "ml"),
                SeedLine("Cynar", 7.5, "ml"),
                SeedLine("Raspberry Syrup", 22.5, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Egg White", 1, "each"),
            ]
        ),
        SeedRecipe(
            name: "The Doctor’s Orders", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 0.75, "oz"),
                SeedLine("Rum", 0.75, "oz"),
                SeedLine("Pineapple juice", 1, "oz"),
                SeedLine("Orange juice", 0.5, "oz"),
                SeedLine("Orgeat Syrup", 0.25, "oz"),
                SeedLine("Dark Rum", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "The End of the Road", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Islay Scotch Whiskey", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Campari", 30, "ml"),
                SeedLine("Green Chartreuse", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "The Greenpoint", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Yellow Chartreuse", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Orange bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "The Last Chateau", glass: "Wine", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Italicus Rosolio di Bergamotto", 45, "ml"),
                SeedLine("White wine", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Green Chartreuse", 15, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Sparkling wine", 90, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "The Last Spritz", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Maraschino", 30, "ml"),
                SeedLine("Green Chartreuse", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "The Mahatma", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Grenadine Syrup", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 0.75, "oz"),
                SeedLine("Peychauds Bitters", 2, "dash"),
            ]
        ),
    ]
    private static let importedRecipes14: [SeedRecipe] = [
        SeedRecipe(
            name: "The Mean Fiddler", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Irish whiskey", 30, "ml"),
                SeedLine("Green Chartreuse", 22.5, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Islay Scotch Whiskey", 15, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Cinnamon syrup", 5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "The Mystical One", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Sage", 3, "leaf"),
                SeedLine("Cinnamon syrup", 15, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "The Old Man and the Sea", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 60, "ml"),
                SeedLine("Grapefruit juice", 60, "ml"),
                SeedLine("Coconut water", 60, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Salt", 1, "pinch"),
            ]
        ),
        SeedRecipe(
            name: "The Ole Bull", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Aquavit", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dark Rum", 15, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Cinnamon syrup", 7.5, "ml"),
                SeedLine("Crème de Cacao (White)", 7.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Maple syrup", 7.5, "ml"),
                SeedLine("Egg White", 1, "each", optional: true),
            ]
        ),
        SeedRecipe(
            name: "The Outlander", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Blended Scotch Whisky", 2, "oz"),
                SeedLine("Maraschino", 0.5, "oz"),
                SeedLine("Absinthe", 2, "dash"),
                SeedLine("Peychauds Bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "The Perfect BQE", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Dry Vermouth", 15, "ml"),
                SeedLine("Green Chartreuse", 7.5, "ml"),
                SeedLine("Maraschino", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "The Quill", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 1, "oz"),
                SeedLine("Campari", 1, "oz"),
                SeedLine("Sweet Vermouth", 1, "oz"),
                SeedLine("Absinthe", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "The Right Hand", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Brown Rum", 1.75, "oz"),
                SeedLine("Sweet Vermouth", 0.75, "oz"),
                SeedLine("Campari", 0.75, "oz"),
                SeedLine("Angostura cocoa bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "The Second Marriage", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 30, "ml"),
                SeedLine("Apple Brandy", 30, "ml"),
                SeedLine("Sherry", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "The St-Germain Spritz", glass: "Highball", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Champagne", 60, "ml"),
                SeedLine("St-Germain", 45, "ml"),
                SeedLine("Club soda", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "The Tartan Cocktail", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 45, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Drambuie", 7.5, "ml"),
                SeedLine("Amaro Ramazzotti", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "The Turnbuckle", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Cynar", 30, "ml"),
                SeedLine("Jamaican Rum", 22.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
                SeedLine("Orgeat Syrup", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "The Vanderbilt", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Apple Brandy", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Gran Classico Bitter", 1, "oz"),
                SeedLine("Pear liqueur", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "The Warday’s", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Apple Brandy", 30, "ml"),
                SeedLine("Gin", 30, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Yellow Chartreuse", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "The West 8th", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Vodka", 60, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Club soda", 45, "ml"),
                SeedLine("Cucumber", 3, "slice"),
                SeedLine("Mint", 2, "sprig"),
            ]
        ),
        SeedRecipe(
            name: "Thief of Hearts", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Scotch whiskey", 30, "ml"),
                SeedLine("Dry Vermouth", 30, "ml"),
                SeedLine("Apple Brandy", 15, "ml"),
                SeedLine("Maraschino", 7.5, "ml"),
                SeedLine("Pear Brandy", 7.5, "ml"),
                SeedLine("Honey Syrup", 1, "barspoon"),
                SeedLine("Orange bitters", 1, "dash"),
                SeedLine("Islay Scotch Whiskey", 3, "drop"),
            ]
        ),
        SeedRecipe(
            name: "Three Dots and a Dash", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rhum agricole", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Brown Rum", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dry Curaçao", 0.5, "oz"),
                SeedLine("Falernum", 0.5, "oz"),
                SeedLine("Allspice dram", 0.25, "oz"),
                SeedLine("Lime juice", 1, "oz"),
                SeedLine("Honey Syrup", 0.5, "oz"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Three of a Kind", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Cocchi Aperitivo Americano", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Maraschino", 30, "ml"),
                SeedLine("Grapefruit bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Three Scots and a Dash", glass: "Tiki", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Tiki. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Blended Scotch Whisky", 1.5, "oz"),
                SeedLine("Drambuie", 0.5, "oz"),
                SeedLine("Islay Scotch Whiskey", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Passionfruit syrup", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Honey Syrup", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Allspice dram", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Thunderbird", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Maraschino", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Orange juice", 1, "oz"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Cream", 0.5, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Sugar", 0.5, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Thyme After Thyme", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Cocchi Aperitivo Americano", 30, "ml"),
                SeedLine("Grapefruit juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Ti’ Punch Highball", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Rhum agricole", 45, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Demerara Syrup", 0.75, "barspoon", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Coconut water", 60, "ml"),
                SeedLine("Tonic", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime", 1, "part", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Ti’ Punch", glass: "Rocks", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Rhum agricole", 45, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Lime", 1, "each"),
            ]
        ),
        SeedRecipe(
            name: "Tia Mia", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 30, "ml"),
                SeedLine("Jamaican Rum", 30, "ml"),
                SeedLine("Cointreau", 15, "ml"),
                SeedLine("Orgeat Syrup", 15, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tiki-Tiki Tom-Tom", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Dark Rum", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Brown Rum", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Drambuie", 0.5, "oz"),
                SeedLine("Strega", 1, "tsp"),
                SeedLine("Honey Syrup", 0.5, "tsp"),
            ]
        ),
        SeedRecipe(
            name: "Tipperary", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Irish whiskey", 45, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Green Chartreuse", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Tobacco Road", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 45, "ml"),
                SeedLine("Cynar", 37.5, "ml"),
                SeedLine("Fino", 15, "ml"),
                SeedLine("Peychauds Bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Tom Macy’s Gimlet", glass: "Nick and Nora", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Simple Syrup", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tommy’s Margarita", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Tequila Blanco", 60, "ml"),
                SeedLine("Lime juice", 30, "ml"),
                SeedLine("Agave Syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tonic Rickey", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Tonic", 45, "ml"),
                SeedLine("Club soda", 45, "ml"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Tonico di Corte", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Tonic", 45, "ml"),
                SeedLine("Italicus Rosolio di Bergamotto", 15, "ml"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Toronto", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Fernet Branca", 7.5, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 4, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Trader Vic's Sour", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Scotch whiskey", 60, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Orgeat Syrup", 15, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tradewinds Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Sweet Vermouth", 45, "ml"),
                SeedLine("Cointreau", 22.5, "ml"),
                SeedLine("Angostura aromatic bitters", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Trasatlántico Fizz", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 1.25, "oz"),
                SeedLine("Manzanilla sherry", 0.5, "oz"),
                SeedLine("Grand Marnier", 0.5, "oz"),
                SeedLine("Grapefruit juice", 0.5, "oz"),
                SeedLine("Tangerine juice", 0.5, "oz"),
                SeedLine("Egg White", 0.5, "oz"),
                SeedLine("Lemon juice", 0.35, "oz"),
                SeedLine("Simple Syrup", 0.35, "oz"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Treacle", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Jamaican Rum", 60, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Apple Juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Trinidad Sour", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Angostura aromatic bitters", 45, "ml"),
                SeedLine("Orgeat Syrup", 30, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Rye whiskey", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tropical Popsicle", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Whiskey", 45, "ml"),
                SeedLine("Aperol", 15, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
                SeedLine("Club soda", 90, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Tropical Storm", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Dark Rum", 60, "ml"),
                SeedLine("Lime juice", 15, "ml"),
                SeedLine("Passionfruit syrup", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Truly Scrumptious", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pisco", 30, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Pineapple Syrup", 22.5, "ml"),
                SeedLine("Pear Brandy", 15, "ml"),
            ]
        ),
    ]
    private static let importedRecipes15: [SeedRecipe] = [
        SeedRecipe(
            name: "Tucupi Martini", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Tucupi-infused gin", 2, "oz"),
                SeedLine("Soju", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cocchi Aperitivo Americano", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Tunnel", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 1, "oz"),
                SeedLine("Dry Vermouth", 1, "oz"),
                SeedLine("Campari", 22.5, "ml"),
                SeedLine("Punt e Mes", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Turf Club", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 2, "oz"),
                SeedLine("Dry Vermouth", 0.75, "oz"),
                SeedLine("Maraschino", 0.25, "oz"),
                SeedLine("Absinthe", 2, "dash"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Tuxedo No. 3", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Light Rum", 2, "oz"),
                SeedLine("Dry Vermouth", 0.5, "oz"),
                SeedLine("Maraschino", 0.25, "oz"),
                SeedLine("Pineapple Syrup", 1, "tsp"),
                SeedLine("Elixir Végétal de la Grande-Chartreuse", 21, "drop"),
                SeedLine("Saline solution", 3, "drop"),
            ]
        ),
        SeedRecipe(
            name: "Tuxedo", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Dry Vermouth", 30, "ml"),
                SeedLine("Maraschino", 1, "tsp"),
                SeedLine("Absinthe", 2, "tsp"),
                SeedLine("Orange bitters", 3, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Twelve Mile Limit", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 30, "ml"),
                SeedLine("Rye whiskey", 15, "ml"),
                SeedLine("Cognac", 15, "ml"),
                SeedLine("Grenadine Syrup", 15, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Ultima Palabra", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Mezcal", 22.5, "ml"),
                SeedLine("Green Chartreuse", 22.5, "ml"),
                SeedLine("Maraschino", 22.5, "ml"),
                SeedLine("Pineapple juice", 22.5, "ml"),
                SeedLine("Lime juice", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Umami Martini", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 570, "ml"),
                SeedLine("Dry Vermouth", 190, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Orange bitters", 10, "dash"),
                SeedLine("Water", 135, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Under The Mistletoe", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pear liqueur", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Vermouth Bianco", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Pear Brandy", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Valkyrie", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Amaro Montenegro", 15, "ml"),
                SeedLine("Cynar", 15, "ml"),
                SeedLine("St-Germain", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Velvet Tuxedo No. 2", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 1.75, "oz"),
                SeedLine("Sloe Gin", 0.5, "oz"),
                SeedLine("Maraschino", 0.25, "oz"),
                SeedLine("Dry Vermouth", 0.25, "oz"),
                SeedLine("Vermouth Bianco", 0.25, "oz"),
                SeedLine("Orange bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "VE.N.TO", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Grappa", 45, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Honey Syrup", 15, "ml"),
                SeedLine("Chamomile Liqueur", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Verte Chaud", glass: "Wine", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Green Chartreuse", 1.5, "oz"),
                SeedLine("Hot chocolate", 6, "oz"),
                SeedLine("Cream", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Vesper", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Vodka", 15, "ml"),
                SeedLine("Lillet Blanc", 7.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Vieille Place", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Bourbon Whiskey", 30, "ml"),
                SeedLine("Brandy", 30, "ml"),
                SeedLine("Suze", 20, "ml"),
                SeedLine("Dry Vermouth", 15, "ml"),
                SeedLine("Amaretto", 5, "ml"),
                SeedLine("Simple Syrup", 10, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Peychauds Bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Vieux Carrè", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Rye whiskey", 30, "ml"),
                SeedLine("Cognac", 30, "ml"),
                SeedLine("Sweet Vermouth", 30, "ml"),
                SeedLine("Bénédictine", 1, "tsp"),
                SeedLine("Peychauds Bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Vitamin Parade", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Carrot juice", 60, "ml"),
                SeedLine("Pineapple juice", 22.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Cinnamon syrup", 15, "ml"),
                SeedLine("Ginger beer", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Wah-Wah", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pisco", 45, "ml"),
                SeedLine("St-Germain", 30, "ml"),
                SeedLine("Aperol", 22.5, "ml"),
                SeedLine("Grapefruit juice", 22.5, "ml"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Ward Eight", glass: "Cocktail", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 60, "ml"),
                SeedLine("Lemon juice", 15, "ml"),
                SeedLine("Orange juice", 15, "ml"),
                SeedLine("Grenadine Syrup", 1, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Wardman Park", glass: "Cocktail", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Cocktail. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Sherry", 37.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Brandy", 22.5, "ml"),
                SeedLine("Drambuie", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Washington's Mule", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Apple Brandy", 60, "ml"),
                SeedLine("Lime juice", 22.5, "ml"),
                SeedLine("Ginger syrup", 15, "ml"),
                SeedLine("Angostura aromatic bitters", 3, "dash"),
                SeedLine("Club soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Whiskey Apple Highball", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Rye whiskey", 30, "ml"),
                SeedLine("Apple Juice", 120, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Whiskey Business", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Rye whiskey", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Ancho Reyes", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Cinnamon syrup", 0.5, "oz"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Whiskey Peach Smash", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Bourbon Whiskey", 60, "ml"),
                SeedLine("Dry Curaçao", 30, "ml"),
                SeedLine("Peach", 2, "slice"),
                SeedLine("Lemon", 3, "wedge"),
                SeedLine("Mint", 4, "leaf"),
            ]
        ),
        SeedRecipe(
            name: "Whiskey Smash", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Whiskey", 2, "oz"),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Orange bitters", 2, "dash"),
                SeedLine("Mint", 1, "sprig"),
            ]
        ),
        SeedRecipe(
            name: "White Lady", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 45, "ml"),
                SeedLine("Triple Sec", 30, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
                SeedLine("Simple Syrup", 7.5, "ml", optional: true),
            ]
        ),
        SeedRecipe(
            name: "White Mezcal Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Mezcal", 45, "ml"),
                SeedLine("Vermouth Bianco", 22.5, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Domaine La Bohème Gentiane Extra Bitter Aperitif", 15, "ml"),
            ]
        ),
        SeedRecipe(
            name: "White Negroni (Corpse revived)", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Gin", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Avéze", 30, "ml"),
                SeedLine("Vermouth Bianco", 30, "ml", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "White Negroni Sbagliato", glass: "Rocks", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Suze", 30, "ml"),
                SeedLine("Vermouth Bianco", 30, "ml"),
                SeedLine("Prosecco", 120, "ml"),
            ]
        ),
        SeedRecipe(
            name: "White Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Suze", 30, "ml"),
                SeedLine("Lillet Blanc", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Whitechapel G&T", glass: "Highball", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("Gin", 60, "ml"),
                SeedLine("Campari", 15, "ml"),
                SeedLine("Sweet Vermouth", 15, "ml"),
                SeedLine("Tonic", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Widow’s Kiss", glass: "Nick and Nora", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Nick and Nora. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Apple Brandy", 1, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cognac", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Yellow Chartreuse", 0.25, "oz"),
                SeedLine("Bénédictine", 0.25, "oz"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Widow’s Laurel", glass: "Coupe", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Apple Brandy", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Drambuie", 0.5, "oz"),
                SeedLine("Sweet Vermouth", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Allspice dram", 1, "tsp", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
            ]
        ),
        SeedRecipe(
            name: "Wildest Redhead", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Scotch whiskey", 45, "ml"),
                SeedLine("Lemon juice", 0.75, "oz"),
                SeedLine("Honey Syrup", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Allspice dram", 0.25, "oz"),
                SeedLine("Cherry heering", 0.25, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Willsour", glass: "Highball", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Pear Brandy", 60, "ml"),
                SeedLine("St-Germain", 7.5, "ml"),
                SeedLine("Simple Syrup", 15, "ml"),
                SeedLine("Lemon juice", 30, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Winter Lady", glass: "Rocks", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Ginger syrup", 0.5, "oz"),
                SeedLine("Lemon juice", 0.5, "oz"),
                SeedLine("Allspice dram", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dry Curaçao", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Cognac", 1.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Winterized Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 30, "ml"),
                SeedLine("Campari", 22.5, "ml"),
                SeedLine("Sweet Vermouth", 22.5, "ml"),
                SeedLine("Islay Scotch Whiskey", 0.5, "barspoon"),
            ]
        ),
        SeedRecipe(
            name: "Wisconsin Old Fashioned", glass: "Rocks", method: "Muddled",
            instructions: "Preparation reference: muddled. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "muddled"],
            lines: [
                SeedLine("Brandy", 60, "ml"),
                SeedLine("Simple Syrup", 5, "ml"),
                SeedLine("Orange", 1, "wedge"),
                SeedLine("Cocktail cherry", 1, "each"),
            ]
        ),
        SeedRecipe(
            name: "Yacht Rock", glass: "Wine", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Jamaican Rum", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Dark Rum", 0.75, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Campari", 0.75, "oz"),
                SeedLine("Vermouth Bianco", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Crème de Cacao (White)", 0.5, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Simple Syrup", 0.5, "oz"),
                SeedLine("Lime juice", 0.5, "oz"),
                SeedLine("Orange juice", 0.5, "oz"),
            ]
        ),
        SeedRecipe(
            name: "Yellow Bird", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Light Rum", 30, "ml"),
                SeedLine("Galliano", 15, "ml"),
                SeedLine("Triple Sec", 15, "ml"),
                SeedLine("Lime juice", 15, "ml"),
            ]
        ),
    ]
    private static let importedRecipes16: [SeedRecipe] = [
        SeedRecipe(
            name: "Yellow", glass: "Coupe", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Coupe. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Gin", 22.5, "ml"),
                SeedLine("Suze", 22.5, "ml"),
                SeedLine("Yellow Chartreuse", 22.5, "ml"),
                SeedLine("Lemon juice", 22.5, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Your Mother’s Spritz", glass: "Wine", method: "Built",
            instructions: "Preparation reference: built. Serving vessel: Wine. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "built"],
            lines: [
                SeedLine("White wine", 2, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
                SeedLine("Italicus Rosolio di Bergamotto", 1, "oz"),
                SeedLine("Grapefruit juice", 0.5, "oz"),
                SeedLine("Grapefruit soda", 0, "topUp"),
            ]
        ),
        SeedRecipe(
            name: "Yuzu Negroni", glass: "Rocks", method: "Stirred",
            instructions: "Preparation reference: stirred. Serving vessel: Rocks. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "stirred"],
            lines: [
                SeedLine("Gin", 1, "oz"),
                SeedLine("Suze", 0.75, "oz"),
                SeedLine("Cocchi Aperitivo Americano", 0.5, "oz"),
                SeedLine("Sake", 0.25, "oz", note: "Source has an additional ingredient specification; verify before preparing."),
            ]
        ),
        SeedRecipe(
            name: "Zombie Spritz", glass: "Tiki", method: "Shaken",
            instructions: "Preparation reference: shaken. Serving vessel: Tiki. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "shaken"],
            lines: [
                SeedLine("Lillet Rose", 45, "ml"),
                SeedLine("Aperol", 15, "ml"),
                SeedLine("Dark Rum", 7.5, "ml"),
                SeedLine("Absinthe", 1, "barspoon"),
                SeedLine("Crème de banane", 1, "barspoon"),
                SeedLine("Vodka", 1, "barspoon"),
                SeedLine("Grapefruit juice", 15, "ml"),
                SeedLine("Lime juice", 7.5, "ml"),
                SeedLine("Cinnamon syrup", 7.5, "ml"),
                SeedLine("Angostura aromatic bitters", 2, "dash"),
                SeedLine("Saline solution", 1, "dash"),
                SeedLine("Rosé wine", 60, "ml"),
            ]
        ),
        SeedRecipe(
            name: "Zombie", glass: "Highball", method: "Blended",
            instructions: "Preparation reference: blended. Serving vessel: Highball. The measured ingredients are listed below. Detailed mixing sequence, garnish, and variations are not included; verify the full recipe before preparation.",
            garnish: nil, tags: ["catalog", "blended"],
            lines: [
                SeedLine("Jamaican Rum", 45, "ml"),
                SeedLine("Brown Rum", 45, "ml"),
                SeedLine("Demerara Rum", 30, "ml"),
                SeedLine("Lime juice", 20, "ml"),
                SeedLine("Falernum", 15, "ml"),
                SeedLine("Donn's Mix", 15, "ml"),
                SeedLine("Grenadine Syrup", 1, "tsp"),
                SeedLine("Angostura aromatic bitters", 1, "dash"),
                SeedLine("Pernod", 6, "drop"),
            ]
        ),
    ]
    private static let recipes: [SeedRecipe] = [houseRecipes,
        importedRecipes0,
        importedRecipes1,
        importedRecipes2,
        importedRecipes3,
        importedRecipes4,
        importedRecipes5,
        importedRecipes6,
        importedRecipes7,
        importedRecipes8,
        importedRecipes9,
        importedRecipes10,
        importedRecipes11,
        importedRecipes12,
        importedRecipes13,
        importedRecipes14,
        importedRecipes15,
        importedRecipes16,
    ].flatMap { $0 }
    // END GENERATED BAR ASSISTANT FACTUAL CATALOG
}
