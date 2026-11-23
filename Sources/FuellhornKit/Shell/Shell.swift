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
        Catalog.repairSymbols(context: context)
        #if DEBUG
        // QA-Hook: `Fuellhorn -fhRunDemo YES` legt beim Start Demodaten an.
        if UserDefaults.standard.bool(forKey: "fhRunDemo") {
            SeedData.addDemoData(context: context)
        }
        #endif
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
    #if DEBUG
    /// QA-Hook: `Fuellhorn -fhStartTab 2` öffnet beim Start direkt Tab 2 (Vorschläge).
    @State private var selection = UserDefaults.standard.integer(forKey: "fhStartTab")
    #else
    @State private var selection = 0
    #endif

    var body: some View {
        TabView(selection: $selection) {
            InventoryView()
                .tabItem { Label("Vorrat", systemImage: "archivebox.fill") }
                .tag(0)

            ShoppingListView()
                .tabItem { Label("Liste", systemImage: "cart.fill") }
                .badge(openListCount)
                .tag(1)

            SuggestionsView()
                .tabItem { Label("Vorschläge", systemImage: "lightbulb.fill") }
                .tag(2)

            MoreView()
                .tabItem { Label("Mehr", systemImage: "ellipsis.circle.fill") }
                .tag(3)
        }
        #if DEBUG
        // QA-Hook: `-fhStartTab 4/5` zeigt Statistik bzw. Einstellungen als Vollbild.
        .fhFullScreenCover(isPresented: Binding(
            get: { selection == 4 },
            set: { if !$0 { selection = 3 } }
        )) {
            NavigationStack { StatsView() }
        }
        .fhFullScreenCover(isPresented: Binding(
            get: { selection == 5 },
            set: { if !$0 { selection = 3 } }
        )) {
            NavigationStack { SettingsView() }
        }
        #endif
    }
}
