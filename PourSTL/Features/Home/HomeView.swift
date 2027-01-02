import SwiftUI
import SwiftData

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
    @State private var searchPresented = false
    @State private var selectedTag: String? = nil
    @State private var availability: AvailabilityFilter = .all
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    fileprivate enum AvailabilityFilter: String, CaseIterable {
        case all = "All drinks", ready = "Can make", almost = "Almost there"
    }
    @State private var path = NavigationPath()
    @State private var showAssistant = false
    @State private var showVoiceSearch = false
    @State private var showSettings = false
    @State private var showVenueSheet = false
    @State private var showNewRecipe = false
    @State private var matchCache = HomeMatchCache()
    @State private var filterCache = HomeFilterCache()

    private var checkedInVenue: Venue? { venues.first { $0.isCheckedIn } }

    private var matchKey: HomeMatchSnapshotKey {
        HomeMatchSnapshotKey(
            recipes: RecipeMatchSnapshot(recipes),
            inventory: InventoryMatchSnapshot(inventory)
        )
    }

    private var filterKey: HomeFilterSnapshotKey {
        HomeFilterSnapshotKey(
            matches: matchKey,
            searchText: searchText,
            selectedTag: selectedTag,
            availability: availability.rawValue
        )
    }

    private var adaptiveRow: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
    }

    /// Level 1: ranked matches change only with recipe or inventory fingerprints.
    private func resolvedMatches() -> HomeMatchCache {
        if matchCache.key == matchKey { return matchCache }
        return HomeMatchCache.make(key: matchKey, recipes: recipes, inventory: inventory)
    }

    /// Level 2: search, tag, and availability reuse the cached ranked matches.
    private func resolvedFilters(matches: HomeMatchCache) -> HomeFilterCache {
        if filterCache.key == filterKey { return filterCache }
        return HomeFilterCache.make(
            key: filterKey,
            recipes: recipes,
            ranked: matches.ranked,
            searchText: searchText,
            selectedTag: selectedTag,
            availability: availability
        )
    }

    var body: some View {
        let matches = resolvedMatches()
        let filters = resolvedFilters(matches: matches)
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if let venue = checkedInVenue {
                        venueIndicator(venue)
                    }
                    whatCanIMakeSection(matches)
                    availabilityPicker
                    filterChips(filters)
                    drinkGrid(matches: matches, filters: filters)
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
            .background(PourColor.background)
            .refreshable {
                // Recipes are local. Matching recomputes when the cache key
                // changes; pull-to-refresh keeps the expected gesture.
                Haptics.selection()
            }
            .searchable(text: $searchText, isPresented: $searchPresented, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search drinks, ingredients, tags")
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
                        Button { showVoiceSearch = true } label: {
                            Label("Voice search", systemImage: "mic")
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
                RecipeDetailView(recipe: recipe) {
                    // Drop the deleted recipe from the stack and leave search,
                    // otherwise Home can stay covered or hide the New recipe button.
                    path = NavigationPath()
                    searchText = ""
                    searchPresented = false
                }
            }
            .sheet(isPresented: $showAssistant) { AssistantSheet() }
            .sheet(isPresented: $showEventPlanner) { EventPlannerSheet() }
            .sheet(isPresented: $showEventUpsell) { ProUpsellView() }
            .sheet(isPresented: $showVoiceSearch) {
                VoiceSearchView { query in
                    searchText = query
                    selectedTag = nil
                    availability = .all
                }
            }
            .sheet(isPresented: $showSettings, onDismiss: replayOnboardingIfRequested) { SettingsView() }
            .sheet(isPresented: $showVenueSheet) { VenueSheet() }
            .sheet(isPresented: $showNewRecipe) { RecipeEditorView() }
        }
        .onChange(of: router.pendingRecipeName, initial: true) { _, _ in
            openPendingRecipe()
        }
        .onChange(of: recipes.count) { _, _ in
            openPendingRecipe()
        }
        .onChange(of: matchKey, initial: true) { _, key in
            guard matchCache.key != key else { return }
            matchCache = HomeMatchCache.make(key: key, recipes: recipes, inventory: inventory)
        }
        .onChange(of: filterKey, initial: true) { _, key in
            guard filterCache.key != key else { return }
            let matches = matchCache.key == matchKey
                ? matchCache
                : HomeMatchCache.make(key: matchKey, recipes: recipes, inventory: inventory)
            filterCache = HomeFilterCache.make(
                key: key,
                recipes: recipes,
                ranked: matches.ranked,
                searchText: searchText,
                selectedTag: selectedTag,
                availability: availability
            )
        }
    }

    private func replayOnboardingIfRequested() {
        guard settings.shouldReplayOnboarding else { return }
        settings.shouldReplayOnboarding = false
        settings.hasCompletedOnboarding = false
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
            adaptiveRow {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundStyle(PourColor.accent)
                Text(venue.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PourColor.textPrimary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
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
    private func whatCanIMakeSection(_ matches: HomeMatchCache) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PourSectionHeader(
                title: "What can I make",
                trailing: inventory.isEmpty ? nil : "\(matches.makeable.count) drinks"
            )
            .accessibilityLabel("What can I make, \(matches.makeable.count) drinks")

            if inventory.isEmpty {
                moduleCard {
                    adaptiveRow {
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
                        if !dynamicTypeSize.isAccessibilitySize { Spacer() }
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
            } else if matches.makeable.isEmpty {
                moduleCard {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundStyle(PourColor.almost)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Nothing fully stocked yet")
                                .font(.headline)
                                .foregroundStyle(PourColor.textPrimary)
                            Text("\(matches.almostCount) drinks need only 1–2 ingredients.")
                                .font(.subheadline)
                                .foregroundStyle(PourColor.textSecondary)
                        }
                        Spacer()
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(matches.makeable.prefix(10), id: \.recipe.persistentModelID) { match in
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
    private func filterChips(_ filters: HomeFilterCache) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filters.filterTags, id: \.self) { tag in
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
    private func drinkGrid(matches: HomeMatchCache, filters: HomeFilterCache) -> some View {
        if filters.filteredRecipes.isEmpty {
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
                recipes: filters.filteredRecipes,
                inventory: inventory,
                matches: matches.matchesByID
            ) { recipe in
                path.append(recipe)
            }
        }
    }
}

/// Level-1 cache: ranked matches, rebuilt only when recipes or inventory change.
private struct HomeMatchCache {
    var key: HomeMatchSnapshotKey?
    var ranked: [RecipeMatch] = []
    var matchesByID: [PersistentIdentifier: RecipeMatch] = [:]
    var makeable: [RecipeMatch] = []
    var almostCount = 0

    static func make(key: HomeMatchSnapshotKey, recipes: [Recipe], inventory: [InventoryItem]) -> HomeMatchCache {
        let ranked = AppStoreScreenshotOrder.matches(RecipeEngine.rankedMatches(recipes: recipes, inventory: inventory))
        return HomeMatchCache(
            key: key,
            ranked: ranked,
            matchesByID: Dictionary(uniqueKeysWithValues: ranked.map { ($0.recipe.persistentModelID, $0) }),
            makeable: ranked.filter(\.canMake),
            almostCount: ranked.filter(\.isAlmost).count
        )
    }
}

/// Level-2 cache: search, tag chips, and availability reuse the ranked matches.
private struct HomeFilterCache {
    var key: HomeFilterSnapshotKey?
    var filteredRecipes: [Recipe] = []
    var filterTags: [String] = []

    static func make(
        key: HomeFilterSnapshotKey,
        recipes: [Recipe],
        ranked: [RecipeMatch],
        searchText: String,
        selectedTag: String?,
        availability: HomeView.AvailabilityFilter
    ) -> HomeFilterCache {
        let searched = RecipeEngine.search(recipes: recipes, query: searchText, tag: selectedTag)
        let filtered: [Recipe]
        if availability == .all {
            filtered = searched
        } else {
            let eligible = Set(ranked.filter {
                availability == .ready ? $0.canMake : $0.isAlmost
            }.map { $0.recipe.persistentModelID })
            filtered = searched.filter { eligible.contains($0.persistentModelID) }
        }
        let ordered = AppStoreScreenshotOrder.recipes(filtered)
        var counts: [String: Int] = [:]
        for recipe in recipes {
            for tag in recipe.tags { counts[tag, default: 0] += 1 }
        }
        return HomeFilterCache(
            key: key,
            filteredRecipes: ordered,
            filterTags: counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map(\.key).prefix(12).map { $0 }
        )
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
            ForEach(recipes) { recipe in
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        card.onSelectHandler(onSelect, recipe: recipe)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(PourColor.surface)
                    .overlay {
                        RecipePhotoArtwork(recipe: recipe, symbolSize: 44, symbolOpacity: 0.30)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .overlay(alignment: .bottom) {
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.6)],
                            startPoint: .top, endPoint: .bottom
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(PourColor.border))

                Text(recipe.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                    .padding(10)
                    .frame(maxWidth: .infinity, minHeight: 110, alignment: .bottomLeading)
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: GlassIcon.symbol(for: recipe.glassType))
                        .font(.caption)
                        .foregroundStyle(PourColor.textTertiary)
                        .accessibilityHidden(true)
                    Text(recipe.glassType)
                        .font(.caption)
                        .foregroundStyle(PourColor.textTertiary)
                }
                HStack(spacing: 6) {
                    if match.canMake {
                        StatusPill(kind: .canMake)
                    } else if match.canMakeWithSwaps {
                        Text("Can make with swaps")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(PourColor.almost)
                    } else if match.isAlmost {
                        StatusPill(kind: .almost)
                    }
                    if recipe.isCustom {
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
        .accessibilityLabel("\(recipe.name), \(recipe.glassType), \(match.canMake ? "can make" : match.canMakeWithSwaps ? "can make with swaps" : match.isAlmost ? "missing \(match.missing.count) ingredient\(match.missing.count == 1 ? "" : "s")" : "not stocked")")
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
