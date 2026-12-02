import XCTest
import SwiftData
@testable import FuellhornKit

/// Tests für Startdaten und Demodaten.
@MainActor
final class SeedDataTests: XCTestCase {

    private var containers: [ModelContainer] = []
    private var storeURLs: [URL] = []

    override func tearDown() {
        containers.removeAll()
        for url in storeURLs { try? FileManager.default.removeItem(at: url) }
        storeURLs.removeAll()
        super.tearDown()
    }

    /// Eigener temporärer Store pro Test. Wichtig: Der ModelContainer muss in
    /// `containers` festgehalten werden – gibt man ihn frei, crasht SwiftData
    /// beim nächsten Zugriff auf den Context (EXC_BREAKPOINT).
    private func makeContext() -> ModelContext {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fh-tests-\(UUID().uuidString).sqlite")
        storeURLs.append(url)
        let config = ModelConfiguration(url: url)
        let container = try! ModelContainer(for: Schema(FuellhornSchema.models), configurations: config)
        containers.append(container)
        return container.mainContext
    }

    func testSeedIfNeededCreatesCatalogAndIsIdempotent() {
        let context = makeContext()
        SeedData.seedIfNeeded(context: context)
        let first = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        XCTAssertGreaterThanOrEqual(first.count, 25, "Katalog sollte ~30 Artikel enthalten")

        SeedData.seedIfNeeded(context: context)
        let second = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        XCTAssertEqual(first.count, second.count, "Zweiter Aufruf darf nichts anlegen")
    }

    func testCatalogZonesAndStaplesAreSpread() {
        let context = makeContext()
        SeedData.seedIfNeeded(context: context)
        let items = (try? context.fetch(FetchDescriptor<Item>())) ?? []

        let zones = Set(items.map(\.preferredZone))
        XCTAssertEqual(zones, Set(Zone.allCases), "Alle vier Zonen müssen vertreten sein")
        XCTAssertGreaterThanOrEqual(items.filter(\.isStaple).count, 10)
        XCTAssertTrue(items.allSatisfy { !$0.name.isEmpty })
    }

    func testAddDemoDataIsIdempotentAndConsistent() {
        let context = makeContext()
        SeedData.addDemoData(context: context)
        let purchases = (try? context.fetch(FetchDescriptor<PurchaseRecord>())) ?? []
        let inventory = (try? context.fetch(FetchDescriptor<InventoryEntry>())) ?? []
        XCTAssertFalse(purchases.isEmpty)
        XCTAssertFalse(inventory.isEmpty)

        SeedData.addDemoData(context: context)
        let purchasesAfter = (try? context.fetch(FetchDescriptor<PurchaseRecord>())) ?? []
        XCTAssertEqual(purchases.count, purchasesAfter.count, "Zweiter Aufruf darf keine Duplikate anlegen")

        // Konsistenz: jeder Kauf zeigt auf einen echten Artikel im Katalog.
        let catalogIDs = Set(((try? context.fetch(FetchDescriptor<Item>())) ?? []).map(\.persistentModelID))
        for purchase in purchases {
            guard let item = purchase.item else {
                return XCTFail("Kauf ohne Artikel")
            }
            XCTAssertTrue(catalogIDs.contains(item.persistentModelID))
        }
    }

    func testAddDemoDataWorksDespiteRealPurchases() {
        let context = makeContext()
        SeedData.seedIfNeeded(context: context)
        let items = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        guard let realItem = items.first else { return XCTFail("Katalog fehlt") }
        // Echter Kauf vorhanden – früher hat das „Demodaten laden“ still blockiert.
        Stock.add(item: realItem, amount: 1, unit: realItem.defaultUnit, zone: realItem.preferredZone,
                  recordPurchase: true, context: context)
        XCTAssertFalse(SeedData.hasDemoData(context: context))

        XCTAssertTrue(SeedData.addDemoData(context: context))
        XCTAssertTrue(SeedData.hasDemoData(context: context))
        XCTAssertFalse(SeedData.addDemoData(context: context), "zweiter Aufruf legt nichts an")
    }

    func testAddDemoDataRecreatesMissingCatalogItems() {
        let context = makeContext()
        // Katalog existiert, aber ohne die Demo-Artikel (z. B. vom Nutzer gelöscht).
        Catalog.findOrCreateItem(named: "Eigener Artikel", context: context)
        XCTAssertTrue(SeedData.addDemoData(context: context))
        let items = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        XCTAssertTrue(items.contains { $0.name == "Milch" })
        let inventory = (try? context.fetch(FetchDescriptor<InventoryEntry>())) ?? []
        XCTAssertTrue(inventory.allSatisfy { $0.isDemoData == true })
        XCTAssertFalse(inventory.isEmpty)
    }

    func testRemoveDemoDataKeepsCatalogAndUserData() {
        let context = makeContext()
        SeedData.addDemoData(context: context)
        XCTAssertTrue(SeedData.hasDemoData(context: context))

        // Echte Nutzerdaten daneben setzen.
        let items = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        guard let realItem = items.first else { return XCTFail("Katalog fehlt") }
        context.insert(PurchaseRecord(item: realItem, amount: 1, unit: realItem.defaultUnit))
        context.insert(InventoryEntry(item: realItem, amount: 2, unit: realItem.defaultUnit))
        context.insert(ShoppingEntry(item: realItem, amount: 1, unit: realItem.defaultUnit))

        SeedData.removeDemoData(context: context)

        XCTAssertFalse(SeedData.hasDemoData(context: context), "Demo-Käufe müssen weg sein")
        let purchases = (try? context.fetch(FetchDescriptor<PurchaseRecord>())) ?? []
        XCTAssertEqual(purchases.filter { $0.isDemoData != true }.count, 1, "echter Kauf bleibt erhalten")
        let inventory = (try? context.fetch(FetchDescriptor<InventoryEntry>())) ?? []
        XCTAssertEqual(inventory.filter { $0.isDemoData != true }.count, 1, "echter Vorrat bleibt erhalten")
        let shopping = (try? context.fetch(FetchDescriptor<ShoppingEntry>())) ?? []
        XCTAssertEqual(shopping.filter { $0.isDemoData != true }.count, 1, "echte Listeinträge bleiben erhalten")
        let catalogAfter = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        XCTAssertGreaterThanOrEqual(catalogAfter.count, 25, "Artikel-Katalog bleibt erhalten")
    }

    func testDemoDataProducesFewSuggestionsOnly() {
        let context = makeContext()
        SeedData.addDemoData(context: context)
        let suggestions = DefaultSuggestionEngine().suggestions(context: context)
        // Die App soll helfen, nicht zuflüllen: knapp/abgelaufen nur in Grenzen.
        let pressing = suggestions.filter { $0.kind != .outOfStockStaple }
        XCTAssertLessThanOrEqual(pressing.count, 6, "zu viele dringende Vorschläge: \(pressing.map(\.item.name))")
        XCTAssertLessThanOrEqual(suggestions.count, 30)
    }

    func testItemStatsFromDemoData() {
        let context = makeContext()
        SeedData.addDemoData(context: context)
        let stats = ItemStatsEngine.build(context: context)
        XCTAssertFalse(stats.isEmpty)
        // Sortiert nach Kaufhäufigkeit, absteigend.
        let counts = stats.map(\.buyCount)
        XCTAssertEqual(counts, counts.sorted(by: >))
        guard let top = stats.first else { return }
        XCTAssertGreaterThanOrEqual(top.buyCount, 2)
        XCTAssertFalse(top.itemName.isEmpty)
        XCTAssertFalse(top.unit.isEmpty)
    }
}
