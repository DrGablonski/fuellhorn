import os
import SwiftUI
import SwiftData

/// Öffentliche Einstiegs-Punkte der Bibliothek – nur DIESSES ist von außen sichtbar.
/// Der Rest des Kits bleibt intern, damit die Feature-Teams ohne public-Keule arbeiten.

public enum FuellhornStore {
    /// Hinweis aus `makeContainer()`, falls der Datenspeicher nicht geladen werden konnte.
    /// Wird von `RootView` einmalig angezeigt (`takeStartupProblem()` leert ihn).
    private static var startupProblem: String?
    private static let startupProblemLock = NSLock()

    /// Liefert den Start-Hinweis genau einmal (danach `nil`).
    static func takeStartupProblem() -> String? {
        startupProblemLock.lock()
        defer { startupProblemLock.unlock() }
        let problem = startupProblem
        startupProblem = nil
        return problem
    }

    private static func setStartupProblem(_ message: String) {
        startupProblemLock.lock()
        startupProblem = message
        startupProblemLock.unlock()
    }

    /// Erzeugt den ModelContainer mit dem kompletten, versionierten Schema.
    /// Kein `fatalError` bei Ladefehlern – und die Store-Dateien werden NIE angefasst
    /// (weder gelöscht noch verschoben): Ein vorübergehender Fehler darf keine Daten kosten,
    /// und ein Schema-Fehler wird mit dem nächsten App-Update behoben, die Daten sind dann wieder da.
    /// Fallback: In-Memory-Container (App bleibt benutzbar, Änderungen nur für diese Sitzung)
    /// plus einmaliger Hinweis in `RootView`.
    public static func makeContainer() -> ModelContainer {
        let schema = Schema(versionedSchema: FuellhornSchemaV1.self)
        #if DEBUG
        // QA-Hook für die UI-Tests: `-fhUITest YES` startet mit frischem In-Memory-Speicher
        // und ohne gespeicherte Einstellungen (siehe `FHUITest`).
        if FHUITest.isActive {
            FHUITest.resetPersistentDefaults()
            let memoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: schema, configurations: memoryConfig)
            } catch {
                // Im Testmodus nie auf den echten Speicher ausweichen.
                fatalError("UI-Testmodus: In-Memory-ModelContainer fehlgeschlagen: \(error)")
            }
        }
        #endif
        let config = ModelConfiguration(schema: schema)
        do {
            return try ModelContainer(
                for: schema,
                migrationPlan: FuellhornMigrationPlan.self,
                configurations: config
            )
        } catch {
            fhStoreLog.error("ModelContainer konnte nicht geladen werden: \(error, privacy: .public)")
        }

        do {
            let memoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            let container = try ModelContainer(for: schema, configurations: memoryConfig)
            setStartupProblem(
                "Deine Daten konnten gerade nicht geladen werden. Sie sind nicht gelöscht. "
                    + "Bitte beende Füllhorn und starte es neu. Bis dahin wird nichts dauerhaft gespeichert."
            )
            return container
        } catch {
            // Ohne jeden Container kann die App nicht laufen.
            fatalError("Auch ein In-Memory-ModelContainer konnte nicht erstellt werden: \(error)")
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
    @ObservedObject private var errorCenter = FHErrorCenter.shared

    var body: some View {
        Group {
            if onboarded {
                MainTabView(openListCount: openEntries.count)
            } else {
                OnboardingView()
            }
        }
        .alert(
            "Hinweis",
            isPresented: Binding(
                get: { errorCenter.message != nil },
                set: { if !$0 { errorCenter.message = nil } }
            )
        ) {
            Button("OK", role: .cancel) { errorCenter.message = nil }
        } message: {
            Text(errorCenter.message ?? "")
        }
        .onAppear {
            // Einmaliger Hinweis, falls der Datenspeicher beim Start nicht geladen werden konnte.
            if let problem = FuellhornStore.takeStartupProblem() {
                errorCenter.report(problem)
            }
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
