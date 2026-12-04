import XCTest
import SwiftData
@testable import FuellhornKit

@MainActor
final class ProbeT2Tests: ProbeCase {
    private let allZones = Set(Zone.allCases)

    private func stock(_ it: Item, days: Int?, amount: Double = 1, zone: Zone = .fridge, _ c: ModelContext) {
        c.insert(InventoryEntry(item: it, amount: amount, unit: "Stück", zone: zone, bestBefore: days.map(day)))
    }

    private func engineCount(_ c: ModelContext, _ zones: Set<Zone>) -> Int {
        DefaultSuggestionEngine(visibleZones: zones).suggestions(context: c).filter { $0.kind == .expiresSoon }.count
    }

    private func check(_ c: ModelContext, _ zones: Set<Zone>? = nil, expected: Int, file: StaticString = #filePath, line: UInt = #line) {
        try! c.save()
        let z = zones ?? allZones
        XCTAssertEqual(ExpiryNotice.count(context: c, visibleZones: z), expected, file: file, line: line)
        XCTAssertEqual(ExpiryNotice.count(context: c, visibleZones: z), engineCount(c, z), "gleich wie Vorschläge", file: file, line: line)
    }

    func testQ1_withinThreeDays() { let c = ctx(); stock(item("Joghurt", c), days: 2, c); check(c, expected: 1) }
    func testQ2_fiveDaysOut() { let c = ctx(); stock(item("Käse", c), days: 5, c); check(c, expected: 0) }
    func testQ3_alreadyExpired() { let c = ctx(); stock(item("Sahne", c), days: -1, c); check(c, expected: 1) }
    func testQ4_twoEntriesSameItem() {
        let c = ctx(); let it = item("Joghurt", c)
        stock(it, days: 1, c); stock(it, days: 2, c); check(c, expected: 1)
    }
    func testQ5_hiddenZone() {
        let c = ctx(); stock(item("Eis", zone: .freezer, c), days: 1, zone: .freezer, c)
        check(c, Set([.fridge, .pantry, .household]), expected: 0)
    }
    func testQ6_onShoppingList() {
        let c = ctx(); let it = item("Joghurt", c); stock(it, days: 1, c)
        c.insert(ShoppingEntry(item: it, amount: 1, unit: "Stück")); check(c, expected: 0)
    }
    func testQ7_muted() {
        let c = ctx(); let it = item("Joghurt", c); it.isMuted = true; stock(it, days: 1, c); check(c, expected: 0)
    }
    func testQ8_zeroAmount() { let c = ctx(); stock(item("Joghurt", c), days: 1, amount: 0, c); check(c, expected: 0) }
    func testQ9_mixedFixture() {
        let c = ctx()
        for (i, d) in [-3, 0, 1, 3, 4, 10].enumerated() { stock(item("A\(i)", c), days: d, c) }
        stock(item("NoDate", c), days: nil, c)
        stock(item("Pantry", zone: .pantry, c), days: 2, zone: .pantry, c)
        check(c, expected: 5)
        check(c, Set([.fridge]), expected: 4)
    }
}
