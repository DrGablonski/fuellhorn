import XCTest
import SwiftData
@testable import FuellhornKit

@MainActor
final class ProbeT1Tests: ProbeCase {
    private func bought(_ it: Item, _ amount: Double, unit: String = "Stück", _ c: ModelContext) -> ShoppingEntry {
        let e = ShoppingEntry(item: it, amount: amount, unit: unit, isBought: true)
        c.insert(e)
        return e
    }

    func testP1_movesAllBoughtKeepsOpenReturnsCount() {
        let c = ctx()
        let milk = item("Milch", c), bread = item("Brot", zone: .pantry, c), eggs = item("Eier", c)
        _ = bought(milk, 2, c); _ = bought(bread, 1, c)
        c.insert(ShoppingEntry(item: eggs, amount: 6, unit: "Stück", isBought: false))
        try! c.save()
        XCTAssertEqual(ListOps.stockInAllBought(context: c), 2)
        let left = all(ShoppingEntry.self, c)
        XCTAssertEqual(left.count, 1)
        XCTAssertEqual(left.first?.item?.name, "Eier")
        let inv = all(InventoryEntry.self, c)
        XCTAssertEqual(Set(inv.map { $0.item?.name ?? "" }), ["Milch", "Brot"])
        XCTAssertEqual(inv.first { $0.item?.name == "Milch" }?.amount, 2)
        XCTAssertEqual(inv.first { $0.item?.name == "Brot" }?.zone, .pantry)
    }

    func testP2_recordsPurchases() {
        let c = ctx()
        _ = bought(item("Milch", c), 2, c); _ = bought(item("Brot", c), 1, c)
        try! c.save()
        _ = ListOps.stockInAllBought(context: c)
        XCTAssertEqual(count(PurchaseRecord.self, c), 2)
    }

    func testP3_hiddenZoneResolvesToVisible() {
        let c = ctx()
        _ = bought(item("Eis", zone: .freezer, c), 1, c)
        try! c.save()
        ZoneManager.shared.toggle(.freezer)
        _ = ListOps.stockInAllBought(context: c)
        XCTAssertEqual(all(InventoryEntry.self, c).first?.zone, ZoneManager.shared.resolve(.freezer))
        XCTAssertNotEqual(all(InventoryEntry.self, c).first?.zone, .freezer)
    }

    func testP4_mergesWithExistingStock() {
        let c = ctx()
        let milk = item("Milch", unit: "Flasche", c)
        c.insert(InventoryEntry(item: milk, amount: 1, unit: "Flasche", zone: .fridge))
        _ = bought(milk, 2, unit: "Flasche", c)
        try! c.save()
        _ = ListOps.stockInAllBought(context: c)
        let inv = all(InventoryEntry.self, c)
        XCTAssertEqual(inv.count, 1)
        XCTAssertEqual(inv.first?.amount, 3)
    }

    func testP5_atomicSingleSave() {
        let c = ctx()
        for n in ["A", "B", "C"] { _ = bought(item(n, c), 1, c) }
        try! c.save()
        var saves = 0
        let token = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: c, queue: nil) { _ in saves += 1 }
        defer { NotificationCenter.default.removeObserver(token) }
        _ = ListOps.stockInAllBought(context: c)
        XCTAssertEqual(saves, 1, "genau ein Save für die ganze Operation")
        XCTAssertFalse(c.hasChanges)
    }

    func testP6_nothingBought() {
        let c = ctx()
        c.insert(ShoppingEntry(item: item("Milch", c), amount: 1, unit: "Stück", isBought: false))
        try! c.save()
        XCTAssertEqual(ListOps.stockInAllBought(context: c), 0)
        XCTAssertEqual(count(ShoppingEntry.self, c), 1)
        XCTAssertEqual(count(InventoryEntry.self, c), 0)
    }

    func testP7_zeroAmountRemovedNotStocked() {
        let c = ctx()
        _ = bought(item("Milch", c), 0, c); _ = bought(item("Brot", c), 1, c)
        try! c.save()
        XCTAssertEqual(ListOps.stockInAllBought(context: c), 2)
        XCTAssertEqual(count(ShoppingEntry.self, c), 0)
        XCTAssertEqual(all(InventoryEntry.self, c).map { $0.item?.name }, ["Brot"])
    }

    func testP8_persistedAfterReload() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(UUID().uuidString).sqlite")
        let schema = Schema(FuellhornSchema.models)
        let c1 = try! ModelContainer(for: schema, configurations: ModelConfiguration(url: url))
        let ctx1 = c1.mainContext
        _ = bought(item("Milch", ctx1), 1, ctx1); _ = bought(item("Brot", ctx1), 1, ctx1)
        try! ctx1.save()
        _ = ListOps.stockInAllBought(context: ctx1)
        let ctx2 = ModelContext(c1)
        XCTAssertEqual((try? ctx2.fetchCount(FetchDescriptor<InventoryEntry>())) ?? -1, 2)
        XCTAssertEqual((try? ctx2.fetchCount(FetchDescriptor<ShoppingEntry>())) ?? -1, 0)
        withExtendedLifetime(c1) {}
    }
}
