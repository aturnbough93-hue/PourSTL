import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var settings
    @Environment(DeepLinkRouter.self) private var router
    @Environment(\.personalBarAccess) private var access
    @State private var tab: AppTab = .home
    @State private var showSeedError = false

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house") }
                .tag(AppTab.home)
            personalTab("My Bar", symbol: "square.stack.3d.up",
                        message: "Sign in to save your bottles and see what you can make.") {
                MyBarView()
            }
            .tabItem { Label("My Bar", systemImage: "square.stack.3d.up") }
            .tag(AppTab.bar)
            personalTab("Shopping", symbol: "cart",
                        message: "Sign in to save a shopping list across your iPhones.") {
                ShoppingListView()
            }
            .tabItem { Label("Shopping", systemImage: "cart") }
            .tag(AppTab.shopping)
            personalTab("Favorites", symbol: "heart",
                        message: "Sign in to keep your favorite cocktails in one place.") {
                FavoritesView()
            }
            .tabItem { Label("Favorites", systemImage: "heart") }
            .tag(AppTab.favorites)
        }
        .tint(PourColor.accent)
        .task {
            seedLibrary()
            #if DEBUG
            // Screenshot/demo seam: `simctl launch … -deepLink pourstl://…` routes
            // through the same handler as a real URL open.
            if let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-deepLink=") }),
               let url = URL(string: String(arg.dropFirst("-deepLink=".count))) {
                router.handle(url)
            }
            #endif
        }
        .onChange(of: router.pendingTab, initial: true) { _, pending in
            if let pending {
                tab = pending
                router.pendingTab = nil
            }
        }
        .alert("Recipe library couldn’t load", isPresented: $showSeedError) {
            Button("Retry") { seedLibrary() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your existing data has not been replaced. Check available device storage and try again.")
        }
        .sheet(isPresented: onboardingVisible) {
            OnboardingView()
                .interactiveDismissDisabled(false)
        }
    }

    @ViewBuilder
    private func personalTab<Content: View>(_ title: String, symbol: String, message: String,
                                            @ViewBuilder content: () -> Content) -> some View {
        if access.canSave { content() }
        else { PersonalBarSignInPrompt(title: title, symbol: symbol, message: message) }
    }

    private func seedLibrary() {
        do { try SeedData.seedIfNeeded(in: modelContext) }
        catch { showSeedError = true }
    }

    private var onboardingVisible: Binding<Bool> {
        Binding(
            get: { !settings.hasCompletedOnboarding },
            set: { if !$0 { settings.hasCompletedOnboarding = true } }
        )
    }
}

/// Favorites tab — the seeded/custom library filtered to favorited recipes.
struct FavoritesView: View {
    @Query private var recipes: [Recipe]
    @Query private var inventory: [InventoryItem]
    @Environment(DeepLinkRouter.self) private var router

    @State private var favoritesCache = FavoritesDerivedCache()

    private var favoritesKey: FavoritesDerivedCache.Key {
        FavoritesDerivedCache.Key(
            recipes: FavoriteLibrarySnapshot(recipes),
            inventory: InventoryMatchSnapshot(inventory)
        )
    }

    private func resolvedFavorites() -> FavoritesDerivedCache {
        let key = favoritesKey
        if favoritesCache.key == key { return favoritesCache }
        return FavoritesDerivedCache.make(key: key, recipes: recipes, inventory: inventory)
    }

    var body: some View {
        let derived = resolvedFavorites()
        NavigationStack {
            Group {
                if derived.favorites.isEmpty {
                    EmptyStateView(
                        symbol: "heart",
                        title: "No favorites yet",
                        message: "Tap the heart on any recipe to keep it here for quick service."
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    ScrollView {
                        DrinkCardGrid(
                            recipes: derived.favorites,
                            inventory: inventory,
                            matches: derived.matchesByID
                        )
                            .padding()
                    }
                }
            }
            .background(PourColor.background)
            .navigationTitle("Favorites")
            .navigationDestination(for: Recipe.self) { recipe in
                RecipeDetailView(recipe: recipe)
            }
        }
        .background(PourColor.background)
        .onChange(of: favoritesKey, initial: true) { _, key in
            guard favoritesCache.key != key else { return }
            favoritesCache = FavoritesDerivedCache.make(key: key, recipes: recipes, inventory: inventory)
        }
    }
}

private struct FavoritesDerivedCache {
    struct Key: Equatable {
        var recipes: FavoriteLibrarySnapshot
        var inventory: InventoryMatchSnapshot
    }

    var key: Key?
    var favorites: [Recipe] = []
    var matchesByID: [PersistentIdentifier: RecipeMatch] = [:]

    static func make(key: Key, recipes: [Recipe], inventory: [InventoryItem]) -> FavoritesDerivedCache {
        let favorites = recipes.filter(\.isFavorite).sorted { $0.name < $1.name }
        return FavoritesDerivedCache(
            key: key,
            favorites: favorites,
            matchesByID: RecipeEngine.matchesByID(recipes: favorites, inventory: inventory)
        )
    }
}
