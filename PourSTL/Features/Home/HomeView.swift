import SwiftUI
import SwiftData

/// Fields that change Home matching, search, or card labels. Compared to skip
/// rematching when SwiftUI re-evaluates `body` for sheets or navigation.
struct HomeLibraryFingerprint: Equatable {
    struct RecipeStamp: Equatable {
        var id: PersistentIdentifier
        var name: String
        var glassType: String
        var isCustom: Bool
        var tags: [String]
        var ingredients: [IngredientStamp]
    }

    struct IngredientStamp: Equatable {
        var id: PersistentIdentifier
        var name: String
        var unit: String
        var amount: Double
        var isOptional: Bool
        var position: Int
    }

    struct InventoryStamp: Equatable {
        var id: PersistentIdentifier
        var name: String
        var canonicalOverride: String?
        var isAvailable: Bool
    }

    var recipes: [RecipeStamp]
    var inventory: [InventoryStamp]
    var searchText: String
    var selectedTag: String?
    var availability: HomeView.AvailabilityFilter

    init(
        recipes: [Recipe],
        inventory: [InventoryItem],
        searchText: String,
        selectedTag: String?,
        availability: HomeView.AvailabilityFilter
    ) {
        self.recipes = recipes.map { recipe in
            RecipeStamp(
                id: recipe.persistentModelID,
                name: recipe.name,
                glassType: recipe.glassType,
                isCustom: recipe.isCustom,
                tags: recipe.tags,
                ingredients: recipe.sortedIngredients.map {
                    IngredientStamp(
                        id: $0.persistentModelID,
                        name: $0.name,
                        unit: $0.unit,
                        amount: $0.amount,
                        isOptional: $0.isOptional,
                        position: $0.position
                    )
                }
            )
        }
        self.inventory = inventory.map { item in
            InventoryStamp(
                id: item.persistentModelID,
                name: item.name,
                canonicalOverride: item.canonicalOverride,
                isAvailable: item.isAvailable
            )
        }
        self.searchText = searchText
        self.selectedTag = selectedTag
        self.availability = availability
    }
}

/// Ranked matches, availability filters, and tag chips computed once per input change.
struct HomeLibrarySnapshot {
    var fingerprint: HomeLibraryFingerprint
    var ranked: [RecipeMatch]
    var matchesByID: [PersistentIdentifier: RecipeMatch]
    var filteredRecipes: [Recipe]
    var makeable: [RecipeMatch]
    var almostCount: Int
    var filterTags: [String]
    var inventoryIsEmpty: Bool

    static func make(
        recipes: [Recipe],
        inventory: [InventoryItem],
        searchText: String,
        selectedTag: String?,
        availability: HomeView.AvailabilityFilter,
        fingerprint: HomeLibraryFingerprint? = nil
    ) -> HomeLibrarySnapshot {
        let fingerprint = fingerprint ?? HomeLibraryFingerprint(
            recipes: recipes,
            inventory: inventory,
            searchText: searchText,
            selectedTag: selectedTag,
            availability: availability
        )
        let stock = InventoryStockIndex(inventory: inventory)
        let ranked = RecipeEngine.rankedMatches(recipes: recipes, stock: stock)
        let matchesByID = Dictionary(uniqueKeysWithValues: ranked.map { ($0.recipe.persistentModelID, $0) })
        let searched = RecipeEngine.search(recipes: recipes, query: searchText, tag: selectedTag)
        let filteredRecipes: [Recipe]
        switch availability {
        case .all:
            filteredRecipes = searched
        case .ready:
            filteredRecipes = searched.filter { matchesByID[$0.persistentModelID]?.canMake == true }
        case .almost:
            filteredRecipes = searched.filter { matchesByID[$0.persistentModelID]?.isAlmost == true }
        }
        return HomeLibrarySnapshot(
            fingerprint: fingerprint,
            ranked: ranked,
            matchesByID: matchesByID,
            filteredRecipes: filteredRecipes,
            makeable: ranked.filter(\.canMake),
            almostCount: ranked.filter(\.isAlmost).count,
            filterTags: Self.topFilterTags(in: recipes),
            inventoryIsEmpty: inventory.isEmpty
        )
    }

    /// Most frequent tags across the library become filter chips.
    static func topFilterTags(in recipes: [Recipe]) -> [String] {
        var counts: [String: Int] = [:]
        for recipe in recipes {
            for tag in recipe.tags { counts[tag, default: 0] += 1 }
        }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map(\.key).prefix(12).map { $0 }
    }
}

/// Display values for a drink card. Closures stay on the wrapper so equality
/// can skip redrawing unchanged cards while scrolling or re-filtering.
struct DrinkCardSnapshot: Equatable {
    var recipeID: PersistentIdentifier
    var name: String
    var glassType: String
    var isCustom: Bool
    var canMake: Bool
    var canMakeWithSwaps: Bool
    var isAlmost: Bool
    var missingCount: Int

    init(recipe: Recipe, match: RecipeMatch) {
        recipeID = recipe.persistentModelID
        name = recipe.name
        glassType = recipe.glassType
        isCustom = recipe.isCustom
        canMake = match.canMake
        canMakeWithSwaps = match.canMakeWithSwaps
        isAlmost = match.isAlmost
        missingCount = match.missing.count
    }

    var accessibilityLabel: String {
        let status: String
        if canMake {
            status = "can make"
        } else if canMakeWithSwaps {
            status = "can make with swaps"
        } else if isAlmost {
            status = "missing \(missingCount) ingredient\(missingCount == 1 ? "" : "s")"
        } else {
            status = "not stocked"
        }
        return "\(name), \(glassType), \(status)"
    }
}

struct HomeView: View {
    @Query(sort: \Recipe.name) private var recipes: [Recipe]
    @Query private var inventory: [InventoryItem]
    @Query private var venues: [Venue]
    @Environment(DeepLinkRouter.self) private var router
    @Environment(AppSettings.self) private var settings
    @Environment(ProEntitlementStore.self) private var pro
    @State private var showEventPlanner = false
    @State private var showEventUpsell = false

    @State private var searchText = ""
    @State private var selectedTag: String? = nil
    @State private var availability: AvailabilityFilter = .all
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum AvailabilityFilter: String, CaseIterable, Equatable {
        case all = "All drinks", ready = "Can make", almost = "Almost there"
    }
    @State private var path = NavigationPath()
    @State private var showAssistant = false
    @State private var showVoiceStub = false
    @State private var showSettings = false
    @State private var showVenueSheet = false
    @State private var showNewRecipe = false
    @State private var cachedLibrarySnapshot: HomeLibrarySnapshot?

    private var checkedInVenue: Venue? { venues.first { $0.isCheckedIn } }

    private var liveLibraryFingerprint: HomeLibraryFingerprint {
        HomeLibraryFingerprint(
            recipes: recipes,
            inventory: inventory,
            searchText: searchText,
            selectedTag: selectedTag,
            availability: availability
        )
    }

    /// Prefer the cached snapshot when bar, library, and filters are unchanged so
    /// sheet and navigation updates do not rematch every recipe.
    private var resolvedLibrarySnapshot: HomeLibrarySnapshot {
        let fingerprint = liveLibraryFingerprint
        if let cachedLibrarySnapshot, cachedLibrarySnapshot.fingerprint == fingerprint {
            return cachedLibrarySnapshot
        }
        return HomeLibrarySnapshot.make(
            recipes: recipes,
            inventory: inventory,
            searchText: searchText,
            selectedTag: selectedTag,
            availability: availability,
            fingerprint: fingerprint
        )
    }

    var body: some View {
        let snapshot = resolvedLibrarySnapshot
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let venue = checkedInVenue {
                        venueIndicator(venue)
                    }
                    whatCanIMakeSection(snapshot)
                    availabilityPicker
                    filterChips(snapshot)
                    drinkGrid(snapshot)
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
            .background(PourColor.background)
            .refreshable {
                // Recipes are local; a refresh still re-runs matching and
                // gives users the expected pull-to-refresh behavior.
                cachedLibrarySnapshot = HomeLibrarySnapshot.make(
                    recipes: recipes,
                    inventory: inventory,
                    searchText: searchText,
                    selectedTag: selectedTag,
                    availability: availability
                )
                Haptics.selection()
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search drinks, ingredients, tags")
            .navigationTitle("PourSTL")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showNewRecipe = true
                    } label: {
                        Image(systemName: "plus")
                            .foregroundStyle(PourColor.accent)
                    }
                    .accessibilityLabel("New recipe")
                    .accessibilityAddTraits(.isButton)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            if ProGate.isLocked(.eventPlanner, isPro: pro.isPro) { showEventUpsell = true }
                            else { showEventPlanner = true }
                        } label: {
                            Label("Event Planner", systemImage: pro.isPro ? "calendar" : "lock")
                        }
                        Button { showAssistant = true } label: {
                            Label("Bar Assistant", systemImage: "sparkles")
                        }
                        Section("Coming soon") {
                            Button { showVoiceStub = true } label: {
                                Label("Voice search", systemImage: "mic")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(PourColor.textSecondary)
                    }
                    .accessibilityLabel("More features")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(PourColor.textSecondary)
                    }
                    .accessibilityLabel("Settings")
                    .accessibilityAddTraits(.isButton)
                }
            }
            .navigationDestination(for: Recipe.self) { recipe in
                RecipeDetailView(recipe: recipe)
            }
            .sheet(isPresented: $showAssistant) { AssistantSheet() }
            .sheet(isPresented: $showEventPlanner) { EventPlannerSheet() }
            .sheet(isPresented: $showEventUpsell) { ProUpsellView() }
            .sheet(isPresented: $showVoiceStub) { VoiceSearchPlaceholderView() }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showVenueSheet) { VenueSheet() }
            .sheet(isPresented: $showNewRecipe) { RecipeEditorView() }
        }
        .onChange(of: router.pendingRecipeName, initial: true) { _, _ in
            openPendingRecipe()
        }
        .onChange(of: recipes.count) { _, _ in
            openPendingRecipe()
        }
        .onChange(of: liveLibraryFingerprint, initial: true) { _, fingerprint in
            cacheLibrarySnapshot(for: fingerprint)
        }
    }

    private func cacheLibrarySnapshot(for fingerprint: HomeLibraryFingerprint) {
        guard cachedLibrarySnapshot?.fingerprint != fingerprint else { return }
        cachedLibrarySnapshot = HomeLibrarySnapshot.make(
            recipes: recipes,
            inventory: inventory,
            searchText: searchText,
            selectedTag: selectedTag,
            availability: availability,
            fingerprint: fingerprint
        )
    }

    private func openPendingRecipe() {
        guard let name = router.pendingRecipeName, !recipes.isEmpty else { return }
        if let recipe = recipes.first(where: {
            IngredientNormalizer.normalize($0.name) == IngredientNormalizer.normalize(name)
        }) {
            path.append(recipe)
        }
        router.pendingRecipeName = nil
    }

    private var availabilityPicker: some View {
        AdaptiveSegmentedPicker(
            title: "Filter drinks by availability",
            selection: $availability,
            options: AvailabilityFilter.allCases,
            optionTitle: { $0.rawValue }
        )
    }

    // MARK: - Venue indicator

    private func venueIndicator(_ venue: Venue) -> some View {
        Button {
            showVenueSheet = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundStyle(PourColor.accent)
                Text(venue.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PourColor.textPrimary)
                Spacer()
                Text("Checked in")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PourColor.canMake)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(PourColor.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PourColor.border))
        }
        .accessibilityLabel("Checked in to \(venue.name)")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - What can I make

    @ViewBuilder
    private func whatCanIMakeSection(_ snapshot: HomeLibrarySnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PourSectionHeader(
                title: "What can I make",
                trailing: snapshot.inventoryIsEmpty ? nil : "\(snapshot.makeable.count) drinks"
            )
            .accessibilityLabel("What can I make, \(snapshot.makeable.count) drinks")

            if snapshot.inventoryIsEmpty {
                moduleCard {
                    HStack(spacing: 12) {
                        Image(systemName: "tray.full")
                            .font(.title2)
                            .foregroundStyle(PourColor.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Stock your bar")
                                .font(.headline)
                                .foregroundStyle(PourColor.textPrimary)
                            Text("Add bottles in My Bar and this fills in instantly.")
                                .font(.subheadline)
                                .foregroundStyle(PourColor.textSecondary)
                        }
                        Spacer()
                        Button {
                            router.pendingTab = .bar
                        } label: {
                            Text("Add items")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(PourColor.accentFill, in: Capsule())
                        }
                        .accessibilityLabel("Add items to My Bar")
                        .accessibilityAddTraits(.isButton)
                    }
                }
            } else if snapshot.makeable.isEmpty {
                moduleCard {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundStyle(PourColor.almost)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Nothing fully stocked yet")
                                .font(.headline)
                                .foregroundStyle(PourColor.textPrimary)
                            Text("\(snapshot.almostCount) drinks need only 1–2 ingredients.")
                                .font(.subheadline)
                                .foregroundStyle(PourColor.textSecondary)
                        }
                        Spacer()
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(snapshot.makeable.prefix(10), id: \.recipe.persistentModelID) { match in
                            Button {
                                path.append(match.recipe)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(PourColor.canMake)
                                    Text(match.recipe.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(PourColor.textPrimary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(PourColor.card, in: Capsule())
                                .overlay(Capsule().stroke(PourColor.border))
                            }
                            .accessibilityLabel("\(match.recipe.name), can make")
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                }
                .frame(minHeight: 44)
            }
        }
    }

    private func moduleCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(PourColor.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(PourColor.border))
    }

    // MARK: - Filter chips

    @ViewBuilder
    private func filterChips(_ snapshot: HomeLibrarySnapshot) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(snapshot.filterTags, id: \.self) { tag in
                    let selected = selectedTag == tag
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.3)) {
                            selectedTag = selected ? nil : tag
                        }
                        Haptics.selection()
                    } label: {
                        Text(tag.capitalized)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(selected ? .black : PourColor.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(selected ? PourColor.accentFill : PourColor.surface, in: Capsule())
                    }
                    .accessibilityLabel("\(tag), \(selected ? "selected" : "not selected")")
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
        .frame(minHeight: 40)
    }

    // MARK: - Grid

    @ViewBuilder
    private func drinkGrid(_ snapshot: HomeLibrarySnapshot) -> some View {
        if snapshot.filteredRecipes.isEmpty {
            EmptyStateView(
                symbol: "wineglass",
                title: searchText.isEmpty ? "No drinks found" : "No results for “\(searchText)”",
                message: searchText.isEmpty ? "Try a different filter." : "Check the spelling or search an ingredient like “gin” or “Campari”.",
                actionTitle: searchText.isEmpty && selectedTag == nil && availability == .all ? nil : "Clear filters",
                action: searchText.isEmpty && selectedTag == nil && availability == .all ? nil : {
                    searchText = ""
                    selectedTag = nil
                    availability = .all
                }
            )
        } else {
            DrinkCardGrid(
                recipes: snapshot.filteredRecipes,
                inventory: inventory,
                matches: snapshot.matchesByID
            ) { recipe in
                path.append(recipe)
            }
        }
    }
}

// MARK: - Drink cards (shared by Home + Favorites)

struct DrinkCardGrid: View {
    let recipes: [Recipe]
    let inventory: [InventoryItem]
    var matches: [PersistentIdentifier: RecipeMatch]? = nil
    var onSelect: ((Recipe) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        let resolvedMatches = matches ?? RecipeEngine.matchesByID(recipes: recipes, inventory: inventory)
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(recipes, id: \.persistentModelID) { recipe in
                DrinkCard(
                    recipe: recipe,
                    match: resolvedMatches[recipe.persistentModelID]
                        ?? RecipeEngine.match(recipe, inventory: inventory),
                    onSelect: onSelect
                )
            }
        }
        .accessibilityLabel("Drinks, \(recipes.count)")
    }
}

struct DrinkCard: View {
    let recipe: Recipe
    let match: RecipeMatch
    var onSelect: ((Recipe) -> Void)? = nil

    var body: some View {
        DrinkCardLabel(snapshot: DrinkCardSnapshot(recipe: recipe, match: match))
            .equatable()
            .onSelectHandler(onSelect, recipe: recipe)
    }
}

struct DrinkCardLabel: View, Equatable {
    let snapshot: DrinkCardSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(PourColor.surface)
                    .overlay {
                        Image(systemName: GlassIcon.fillSymbol(for: snapshot.glassType))
                            .font(.system(size: 44, weight: .regular))
                            .foregroundStyle(PourColor.accent.opacity(0.30))
                            .accessibilityHidden(true)
                    }
                    .overlay(alignment: .bottom) {
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.6)],
                            startPoint: .top, endPoint: .bottom
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(PourColor.border))
                    .frame(height: 110)

                Text(snapshot.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .padding(10)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: GlassIcon.symbol(for: snapshot.glassType))
                        .font(.caption)
                        .foregroundStyle(PourColor.textTertiary)
                        .accessibilityHidden(true)
                    Text(snapshot.glassType)
                        .font(.caption)
                        .foregroundStyle(PourColor.textTertiary)
                }
                HStack(spacing: 6) {
                    if snapshot.canMake {
                        StatusPill(kind: .canMake)
                    } else if snapshot.canMakeWithSwaps {
                        Text("Can make with swaps")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(PourColor.almost)
                    } else if snapshot.isAlmost {
                        StatusPill(kind: .almost)
                    }
                    if snapshot.isCustom {
                        StatusPill(kind: .custom)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(PourColor.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(PourColor.border))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(snapshot.accessibilityLabel)
    }
}

private extension View {
    @ViewBuilder
    func onSelectHandler(_ onSelect: ((Recipe) -> Void)?, recipe: Recipe) -> some View {
        if let onSelect {
            Button {
                onSelect(recipe)
            } label: {
                self
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityAddTraits(.isButton)
        } else {
            NavigationLink(value: recipe) {
                self
            }
            .buttonStyle(PressScaleStyle())
        }
    }
}

/// Subtle scale-down on press, respects Reduce Motion automatically.
struct PressScaleStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25), value: configuration.isPressed)
    }
}
