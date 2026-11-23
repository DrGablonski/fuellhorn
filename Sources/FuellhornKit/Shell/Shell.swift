import SwiftUI
import SwiftData

/// Öffentliche Einstiegs-Punkte der Bibliothek – nur DIESSES ist von außen sichtbar.
/// Der Rest des Kits bleibt intern, damit die Feature-Teams ohne public-Keule arbeiten.

public enum FuellhornStore {
    /// Erzeugt den ModelContainer mit dem kompletten Schema.
    public static func makeContainer() -> ModelContainer {
        let schema = Schema(FuellhornSchema.models)
        let config = ModelConfiguration(schema: schema)
        do {
            return try ModelContainer(for: schema, configurations: config)
        } catch {
            fatalError("ModelContainer konnte nicht erstellt werden: \(error)")
        }
    }

    /// Startdaten anlegen (idempotent) – wird beim ersten App-Start aufgerufen.
    public static func seedIfNeeded(context: ModelContext) {
        SeedData.seedIfNeeded(context: context)
    }
}

/// Die komplette Wurzel-View der App.
public struct FuellhornRootView: View {
    public init() {}

    public var body: some View {
        RootView()
            .tint(FH.accent)
    }
}

/// Entscheidet Onboarding vs. Haupt-Tab-View und zeigt das Listen-Badge.
struct RootView: View {
    @AppStorage("fhOnboarded") private var onboarded = false
    @Query(filter: #Predicate<ShoppingEntry> { !$0.isBought }) private var openEntries: [ShoppingEntry]

    var body: some View {
        if onboarded {
            MainTabView(openListCount: openEntries.count)
        } else {
            OnboardingView()
        }
    }
}

/// Die vier Tabs der App. Die Inhalt-Views gehören den Feature-Teams.
struct MainTabView: View {
    var openListCount: Int = 0

    var body: some View {
        TabView {
            InventoryView()
                .tabItem { Label("Vorrat", systemImage: "archivebox.fill") }

            ShoppingListView()
                .tabItem { Label("Liste", systemImage: "cart.fill") }
                .badge(openListCount)

            SuggestionsView()
                .tabItem { Label("Vorschläge", systemImage: "lightbulb.fill") }

            MoreView()
                .tabItem { Label("Mehr", systemImage: "ellipsis.circle.fill") }
        }
    }
}
