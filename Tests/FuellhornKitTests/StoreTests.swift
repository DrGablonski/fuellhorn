import XCTest
import SwiftData
@testable import FuellhornKit

/// Tests für die zentralen Schreib-Operationen (Store.swift).
@MainActor
final class StoreTests: StoreTestCase {

    private func makeItem(_ name: String = "Testmilch", context: ModelContext) -> Item {
        Catalog.findOrCreateItem(named: name, unit: "Flasche", zone: .fridge, context: context)
    }

    private func inventory(_ context: ModelContext) -> [InventoryEntry] {
        (try? context.fetch(FetchDescriptor<InventoryEntry>())) ?? []
    }

    private func purchases(_ context: ModelContext) -> [PurchaseRecord] {
        (try? context.fetch(FetchDescriptor<PurchaseRecord>())) ?? []
    }

    private func shopping(_ context: ModelContext) -> [ShoppingEntry] {
        (try? context.fetch(FetchDescriptor<ShoppingEntry>())) ?? []
    }

    private func days(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now
    }

    // MARK: - Gemeinsame Artikeleingabe

    func testQuickAddRespectsAliasFilterAndDestination() throws {
        let context = makeContext()
        SeedData.seedIfNeeded(context: context)
        let milk = try XCTUnwrap(Catalog.autocomplete("vollmilch", context: context, limit: 1).first)
        XCTAssertEqual(milk.name, "Milch")
        XCTAssertTrue(QuickAddDestination.shoppingList.add(name: " Vollmilch ", context: context))
        XCTAssertEqual(shopping(context).first?.unit, "Flasche")
        XCTAssertTrue(purchases(context).isEmpty)

        let target = QuickAddDestination.inventory(zone: .freezer)
        XCTAssertTrue(target.add(name: milk.name, selected: milk, context: context))
        XCTAssertTrue(target.add(name: "Milch", context: context))
        let entry = try XCTUnwrap(inventory(context).first)
        XCTAssertEqual(entry.zone, ZoneManager.shared.resolve(.freezer))
        XCTAssertEqual(entry.amount, 2)
        XCTAssertEqual(entry.unit, "Flasche")
        XCTAssertEqual(milk.preferredZone, .fridge)
        XCTAssertEqual(purchases(context).count, 2)
        XCTAssertEqual(shopping(context).first?.amount, 1)
    }

    func testQuickAddRemembersNewUnitAndIgnoresBlankInput() throws {
        let context = makeContext()
        let list = QuickAddDestination.shoppingList
        XCTAssertFalse(list.add(name: "   ", context: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Item>()), 0)
        XCTAssertTrue(list.add(name: "Kakaopulver", unit: "g", context: context))
        XCTAssertTrue(list.add(name: "kakaopulver", context: context))
        XCTAssertEqual(shopping(context).count, 1)
        XCTAssertEqual(shopping(context).first?.amount, 100)
        XCTAssertEqual(shopping(context).first?.unit, "g")
    }

    func testQuickAddDetailsOverrideFilterAndKeepBestBefore() throws {
        let context = makeContext()
        let target = QuickAddDestination.inventory(zone: .pantry)
        let date = days(7)
        XCTAssertTrue(target.add(name: "Testmilch", unit: "L", amount: 1.5,
                                 zone: .fridge, bestBefore: date, context: context))
        let entry = try XCTUnwrap(inventory(context).first)
        XCTAssertEqual(entry.zone, .fridge)
        XCTAssertEqual(entry.item?.preferredZone, .fridge)
        XCTAssertEqual(entry.bestBefore, date)
        XCTAssertEqual(entry.amount, 1.5)
        XCTAssertEqual(purchases(context).count, 1)
    }

    // MARK: - Stock.add

    func testAddTwiceMergesIntoOneEntry() {
        let context = makeContext()
        let item = makeItem(context: context)
        let first = Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, context: context)
        let second = Stock.add(item: item, amount: 2, unit: "Flasche", zone: .fridge, context: context)

        XCTAssertNotNil(first)
        XCTAssertTrue(first === second)
        let all = inventory(context)
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.amount, 3)
        XCTAssertTrue(purchases(context).isEmpty, "ohne recordPurchase kein Kauf")
    }

    func testAddKeepsDifferentUnitsAndZonesApart() {
        let context = makeContext()
        let item = makeItem(context: context)
        Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, context: context)
        Stock.add(item: item, amount: 1, unit: "Liter", zone: .fridge, context: context)
        Stock.add(item: item, amount: 1, unit: "Flasche", zone: .pantry, context: context)
        XCTAssertEqual(inventory(context).count, 3)
    }

    func testAddRespectsBestBeforeDay() {
        let context = makeContext()
        let item = makeItem(context: context)
        let inFive = days(5)
        let a = Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, bestBefore: inFive, context: context)
        // Gleicher Kalendertag → zusammenfassen.
        let b = Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, bestBefore: inFive, context: context)
        XCTAssertTrue(a === b)
        // Anderer Tag → neuer Eintrag.
        let c = Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, bestBefore: days(9), context: context)
        XCTAssertFalse(a === c)
        // Ohne MHD → darf in einen noch nicht abgelaufenen Eintrag.
        let d = Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, context: context)
        XCTAssertNotNil(d?.bestBefore)
        XCTAssertEqual(inventory(context).count, 2)
    }

    func testAddDoesNotMergeIntoDemoEntryAndRemoveDemoKeepsRealAmount() {
        let context = makeContext()
        XCTAssertTrue(SeedData.addDemoData(context: context))
        let items = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        guard let milk = items.first(where: { $0.name == "Milch" }) else { return XCTFail("Milch fehlt") }
        let demo = inventory(context).filter { $0.item === milk }
        XCTAssertEqual(demo.count, 1)
        guard let demoEntry = demo.first else { return }

        let real = Stock.add(item: milk, amount: 2, unit: demoEntry.unit, zone: demoEntry.zone, context: context)
        XCTAssertNotNil(real)
        XCTAssertFalse(real === demoEntry, "echte Menge darf nicht im Demo-Eintrag landen")
        XCTAssertEqual(demoEntry.amount, 1)

        SeedData.removeDemoData(context: context)
        let remaining = inventory(context).filter { $0.item === milk }
        XCTAssertEqual(remaining.count, 1)
        XCTAssertEqual(remaining.first?.amount, 2)
        XCTAssertNotEqual(remaining.first?.isDemoData, true)
    }

    func testZeroAmountDoesNothing() {
        let context = makeContext()
        let item = makeItem(context: context)
        XCTAssertNil(Stock.add(item: item, amount: 0, unit: "Flasche", zone: .fridge,
                               recordPurchase: true, context: context))
        XCTAssertNil(Stock.add(item: item, amount: -1, unit: "Flasche", zone: .fridge, context: context))
        XCTAssertNil(ListOps.add(item: item, amount: 0, unit: "Flasche", context: context))
        XCTAssertTrue(inventory(context).isEmpty)
        XCTAssertTrue(purchases(context).isEmpty)
        XCTAssertTrue(shopping(context).isEmpty)

        // Listeneintrag mit Menge 0 einlagern → nur löschen, kein Kauf/Vorrat.
        context.insert(ShoppingEntry(item: item, amount: 0, unit: "Flasche"))
        context.fhSave()
        guard let zeroEntry = shopping(context).first else { return XCTFail("Listeneintrag fehlt") }
        ListOps.stockIn(zeroEntry, to: .fridge, context: context)
        XCTAssertTrue(shopping(context).isEmpty)
        XCTAssertTrue(inventory(context).isEmpty)
        XCTAssertTrue(purchases(context).isEmpty)
    }

    func testRecordPurchaseCreatesPurchaseRecord() {
        let context = makeContext()
        let item = makeItem(context: context)
        let entry = Stock.add(item: item, amount: 3, unit: "Flasche", zone: .pantry,
                              recordPurchase: true, context: context)
        XCTAssertNotNil(entry)
        let records = purchases(context)
        XCTAssertEqual(records.count, 1)
        XCTAssertTrue(records.first?.item === item)
        XCTAssertEqual(records.first?.amount, 3)
        XCTAssertEqual(records.first?.unit, "Flasche")
        XCTAssertEqual(records.first?.zone, .pantry)
    }

    // MARK: - ListOps.stockIn

    func testStockInWithExpiredOldEntryCreatesFreshEntry() {
        let context = makeContext()
        let item = makeItem(context: context)
        let expired = days(-3)
        context.insert(InventoryEntry(item: item, amount: 1, unit: "Flasche", zone: .fridge, bestBefore: expired))
        context.fhSave()

        guard let listEntry = ListOps.add(item: item, amount: 2, unit: "Flasche", context: context) else {
            return XCTFail("Listeneintrag fehlt")
        }
        ListOps.stockIn(listEntry, to: .fridge, context: context)

        let all = inventory(context)
        XCTAssertEqual(all.count, 2, "frischer Einkauf darf nicht ins abgelaufene MHD")
        let fresh = all.first { $0.bestBefore == nil }
        XCTAssertEqual(fresh?.amount, 2)
        let old = all.first { $0.bestBefore != nil }
        XCTAssertEqual(old?.amount, 1)
        XCTAssertEqual(purchases(context).count, 1)
        XCTAssertTrue(shopping(context).isEmpty)
    }

    func testStockInMergesIntoFreshEntry() {
        let context = makeContext()
        let item = makeItem(context: context)
        Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, context: context)
        guard let listEntry = ListOps.add(item: item, amount: 2, unit: "Flasche", context: context) else {
            return XCTFail("Listeneintrag fehlt")
        }
        ListOps.stockIn(listEntry, to: .fridge, context: context)
        let all = inventory(context)
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.amount, 3)
        XCTAssertEqual(purchases(context).count, 1)
    }

    // MARK: - Stock.update

    func testUpdateMergesIntoMatchingEntry() {
        let context = makeContext()
        let item = makeItem(context: context)
        guard let a = Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, context: context),
              let b = Stock.add(item: item, amount: 2, unit: "Flasche", zone: .pantry, context: context)
        else { return XCTFail("Einträge fehlen") }
        XCTAssertFalse(a === b)

        let survivor = Stock.update(b, amount: 2, unit: "Flasche", zone: .fridge, bestBefore: nil, context: context)
        XCTAssertTrue(survivor === a)
        let all = inventory(context)
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.amount, 3)
        XCTAssertEqual(all.first?.zone, .fridge)
    }

    func testUpdateDoesNotMergeDifferentBestBefore() {
        let context = makeContext()
        let item = makeItem(context: context)
        guard Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, bestBefore: days(3), context: context) != nil,
              let b = Stock.add(item: item, amount: 2, unit: "Flasche", zone: .pantry, context: context)
        else { return XCTFail("Einträge fehlen") }
        // b ohne MHD in den Kühlschrank: der andere hat ein MHD → kein Zusammenfassen.
        Stock.update(b, amount: 2, unit: "Flasche", zone: .fridge, bestBefore: nil, context: context)
        XCTAssertEqual(inventory(context).count, 2)
    }

    func testUpdateWithZeroDeletes() {
        let context = makeContext()
        let item = makeItem(context: context)
        guard let a = Stock.add(item: item, amount: 1, unit: "Flasche", zone: .fridge, context: context) else {
            return XCTFail("Eintrag fehlt")
        }
        XCTAssertNil(Stock.update(a, amount: 0, unit: "Flasche", zone: .fridge, bestBefore: nil, context: context))
        XCTAssertTrue(inventory(context).isEmpty)
    }

    // MARK: - ListOps.add

    func testListAddMergesOpenEntriesButNotDemo() {
        let context = makeContext()
        let item = makeItem(context: context)
        context.insert(ShoppingEntry(item: item, amount: 1, unit: "Flasche", isDemoData: true))
        context.fhSave()

        let real = ListOps.add(item: item, amount: 1, unit: "Flasche", context: context)
        XCTAssertNotNil(real)
        XCTAssertNotEqual(real?.isDemoData, true)
        XCTAssertEqual(shopping(context).count, 2, "nicht in den Demo-Eintrag mischen")

        let again = ListOps.add(item: item, amount: 2, unit: "Flasche", context: context)
        XCTAssertTrue(again === real)
        XCTAssertEqual(real?.amount, 3)
        XCTAssertEqual(shopping(context).count, 2)
    }

    // MARK: - Catalog

    func testFindOrCreateWithEmptyNameDoesNotOverwriteExistingPlaceholder() {
        let context = makeContext()
        let existing = Catalog.findOrCreateItem(named: "Neuer Artikel", unit: "kg", zone: .freezer, context: context)
        let again = Catalog.findOrCreateItem(named: "   ", unit: "Stück", zone: .pantry, context: context)

        XCTAssertTrue(existing === again)
        XCTAssertEqual(existing.defaultUnit, "kg")
        XCTAssertEqual(existing.preferredZone, .freezer)
        let items = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        XCTAssertEqual(items.filter { $0.name == "Neuer Artikel" }.count, 1)
    }

    // MARK: - ZoneManager

    func testZoneManagerResolveAndReset() {
        let manager = ZoneManager.shared
        let before = manager.hiddenRaw
        defer {
            // Nicht dauerhaft verändern: alten Zustand wiederherstellen.
            manager.reset()
            for zone in Zone.allCases where before.split(separator: ",").contains(Substring(zone.rawValue)) {
                manager.toggle(zone)
            }
        }
        manager.reset()
        XCTAssertEqual(manager.visibleZones, Zone.allCases)
        XCTAssertEqual(manager.resolve(.fridge), .fridge)

        manager.toggle(.fridge)
        XCTAssertFalse(manager.isVisible(.fridge))
        XCTAssertEqual(manager.resolve(.fridge), .freezer)

        manager.reset()
        XCTAssertTrue(manager.isVisible(.fridge))
    }
}
