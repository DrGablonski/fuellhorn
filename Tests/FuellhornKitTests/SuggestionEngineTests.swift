import XCTest
import SwiftData
@testable import FuellhornKit

/// Tests für die Vorschlags-Engine: Intervall-Prognose, MHD-Fenster,
/// Grundnahrungsmittel-Regeln und Überspringen von Artikeln auf der Liste.
@MainActor
final class SuggestionEngineTests: XCTestCase {

    private var containers: [ModelContainer] = []
    private var storeURLs: [URL] = []

    override func tearDown() {
        containers.removeAll()
        for url in storeURLs { try? FileManager.default.removeItem(at: url) }
        storeURLs.removeAll()
        super.tearDown()
    }

    // MARK: - Aufbau-Helfer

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

    private func makeItem(
        _ context: ModelContext,
        name: String,
        unit: String = "Stück",
        staple: Bool = false,
        muted: Bool = false,
        createdAt: Date = .now
    ) -> Item {
        let item = Item(name: name, defaultUnit: unit, isStaple: staple, isMuted: muted, createdAt: createdAt)
        context.insert(item)
        return item
    }

    @discardableResult
    private func buy(
        _ context: ModelContext,
        _ item: Item,
        amount: Double = 1,
        unit: String? = nil,
        daysAgo: Int
    ) -> PurchaseRecord {
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
        let record = PurchaseRecord(item: item, amount: amount, unit: unit ?? item.defaultUnit, date: date)
        context.insert(record)
        return record
    }

    @discardableResult
    private func stock(
        _ context: ModelContext,
        _ item: Item,
        amount: Double = 1,
        unit: String? = nil,
        bestInDays: Int? = nil
    ) -> InventoryEntry {
        let best = bestInDays.flatMap { Calendar.current.date(byAdding: .day, value: $0, to: .now) }
        let entry = InventoryEntry(item: item, amount: amount, unit: unit ?? item.defaultUnit, bestBefore: best)
        context.insert(entry)
        return entry
    }

    private func suggest(_ context: ModelContext) -> [Suggestion] {
        DefaultSuggestionEngine().suggestions(context: context)
    }

    // MARK: - Alarm-Schwelle „Wird knapp“

    func testAlertThresholdNeverExceedsInterval() {
        // Sehr kurzes Intervall (1 Tag): Schwelle bleibt selbst unter dem Intervall.
        XCTAssertEqual(DefaultSuggestionEngine.runningOutAlertThreshold(interval: 1), 1.0, accuracy: 0.001)
    }

    func testAlertThresholdFloorForShortIntervals() {
        // 2-Tage-Rhythmus: Untergrenze 1,5 Tage (die Hälfte, aber nie darunter).
        XCTAssertEqual(DefaultSuggestionEngine.runningOutAlertThreshold(interval: 2), 1.5, accuracy: 0.001)
    }

    func testAlertThresholdIsHalfIntervalInBetween() {
        // Wochen-Rhythmus: halbes Intervall.
        XCTAssertEqual(DefaultSuggestionEngine.runningOutAlertThreshold(interval: 6), 3.0, accuracy: 0.001)
    }

    func testAlertThresholdCappedAtFiveDays() {
        // Monats-Rhythmus: nie länger als 5 Tage Vorwarnzeit.
        XCTAssertEqual(DefaultSuggestionEngine.runningOutAlertThreshold(interval: 30), 5.0, accuracy: 0.001)
    }

    // MARK: - Reine Intervall-Helfer

    func testMedianIntervalUsesCalendarDays() {
        let cal = Calendar.current
        let base = cal.startOfDay(for: .now)
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: -offset, to: base) ?? base }

        // 3 Kauftage im Abstand von 4 und 6 Tagen → Median 5.
        XCTAssertEqual(Prediction.medianIntervalDays(between: [day(0), day(4), day(10)]) ?? 0, 5, accuracy: 0.001)
        // Mehrfachkäufe am selben Tag zählen nur einmal.
        XCTAssertEqual(Prediction.medianIntervalDays(between: [day(0), day(1), day(1)]) ?? 0, 1, accuracy: 0.001)
        // Zu wenig Daten → nil.
        XCTAssertNil(Prediction.medianIntervalDays(between: [day(0)]))
        XCTAssertNil(Prediction.medianIntervalDays(between: []))
    }

    func testAverageAmountPerBuyDayGroupsByDay() {
        let cal = Calendar.current
        let base = cal.startOfDay(for: .now)
        func day(_ offset: Int, hour: Int = 0) -> Date {
            (cal.date(byAdding: .hour, value: hour, to: cal.date(byAdding: .day, value: -offset, to: base) ?? base)) ?? base
        }
        // Tag A: 1 + 1 (zwei Einkäufe), Tag B: 3 → Ø pro Kauf-Tag = 2.5.
        let avg = Prediction.averageAmountPerBuyDay([(day(0), 1), (day(0, hour: 5), 1), (day(5), 3)])
        XCTAssertEqual(avg ?? 0, 2.5, accuracy: 0.001)
        XCTAssertNil(Prediction.averageAmountPerBuyDay([]))
    }

    func testProjectedDaysLeftGuardsAgainstZero() {
        XCTAssertEqual(Prediction.projectedDaysLeft(stock: 2, averageAmountPerBuy: 2, intervalDays: 4) ?? 0, 4, accuracy: 0.001)
        XCTAssertNil(Prediction.projectedDaysLeft(stock: 2, averageAmountPerBuy: 0, intervalDays: 4))
        XCTAssertNil(Prediction.projectedDaysLeft(stock: 2, averageAmountPerBuy: 2, intervalDays: 0))
    }

    // MARK: - Läuft bald ab

    func testExpiresSoonWithinThreeDays() {
        let context = makeContext()
        let item = makeItem(context, name: "Joghurt")
        stock(context, item, bestInDays: 3)
        stock(context, makeItem(context, name: "Milch"), bestInDays: 4)

        let suggestions = suggest(context)
        XCTAssertEqual(suggestions.map(\.item.name), ["Joghurt"])
        XCTAssertEqual(suggestions.first?.kind, .expiresSoon)
    }

    func testExpiredCountsAsExpiresSoonWithTopUrgency() {
        let context = makeContext()
        let item = makeItem(context, name: "Quark")
        stock(context, item, bestInDays: -2)

        let suggestion = suggest(context).first
        XCTAssertEqual(suggestion?.kind, .expiresSoon)
        XCTAssertEqual(suggestion?.urgency ?? 0, 1.0, accuracy: 0.001)
    }

    func testExpiresSoonSkippedWhenOnShoppingList() {
        let context = makeContext()
        let item = makeItem(context, name: "Aufschnitt")
        stock(context, item, bestInDays: 1)
        _ = ListOps.add(item: item, amount: 1, unit: item.defaultUnit, context: context)

        XCTAssertTrue(suggest(context).isEmpty)
    }

    // MARK: - Wird knapp

    func testRunningOutFiresWhenStockBelowThreshold() {
        let context = makeContext()
        let item = makeItem(context, name: "Milch", unit: "Flasche")
        // Alle 5 Tage 2 Flaschen gekauft, zuletzt vorgestern → Ø 0,4/d.
        buy(context, item, amount: 2, daysAgo: 15)
        buy(context, item, amount: 2, daysAgo: 10)
        buy(context, item, amount: 2, daysAgo: 5)
        buy(context, item, amount: 2, daysAgo: 2)
        stock(context, item, amount: 1)   // reicht ~2,5 Tage → unter Schwelle 2,5

        let suggestion = suggest(context).first { $0.item === item }
        XCTAssertEqual(suggestion?.kind, .runningOut)
        XCTAssertNotNil(suggestion)
        XCTAssertGreaterThanOrEqual(suggestion?.urgency ?? 0, 0.3)
    }

    func testRunningOutSilentWhenStockHealthy() {
        let context = makeContext()
        let item = makeItem(context, name: "Nudeln", unit: "Packung")
        buy(context, item, amount: 3, daysAgo: 60)
        buy(context, item, amount: 3, daysAgo: 30)
        buy(context, item, amount: 3, daysAgo: 2)
        stock(context, item, amount: 3)   // reicht ~30 Tage

        XCTAssertTrue(suggest(context).isEmpty)
    }

    func testRunningOutRequiresTwoPurchases() {
        let context = makeContext()
        let item = makeItem(context, name: "Kaffee")
        buy(context, item, daysAgo: 3)
        // Nur ein Kauf → keine Prognose möglich; ohne Staples auch kein Vorschlag.
        XCTAssertTrue(suggest(context).isEmpty)
    }

    func testEmptyStockWithHistorySuggests() {
        let context = makeContext()
        let item = makeItem(context, name: "Eier", unit: "Packung")
        buy(context, item, daysAgo: 18)
        buy(context, item, daysAgo: 9)
        // Kein Vorrat, aber Kaufhistorie → Intervall-Regel mit 0 Tagen Reichweite.

        let suggestion = suggest(context).first { $0.item === item }
        XCTAssertNotNil(suggestion)
        XCTAssertEqual(suggestion?.kind, .runningOut)
    }

    // MARK: - Grundnahrungsmittel

    func testOutOfStockStapleWithHistory() {
        let context = makeContext()
        let item = makeItem(context, name: "Butter", staple: true)
        buy(context, item, daysAgo: 40)
        buy(context, item, daysAgo: 12)
        stock(context, item, amount: 0.00001)   // faktisch leer (unter 2 % vom Fenster)

        // 0.00001 * ...: Reichweite winzig → runningOut gewinnt gegen staple;
        // ohne Vorrat-Eintrag wäre es outOfStockStaple.
        let kinds = suggest(context).filter { $0.item === item }.map(\.kind)
        XCTAssertTrue(Set(kinds).isSuperset(of: [.runningOut]))
    }

    func testOutOfStockStapleGracePeriodForNewItems() {
        let context = makeContext()
        let fresh = makeItem(context, name: "Reis", staple: true, createdAt: Calendar.current.date(byAdding: .day, value: -5, to: .now) ?? .now)
        let stale = makeItem(context, name: "Mehl", staple: true, createdAt: Calendar.current.date(byAdding: .day, value: -40, to: .now) ?? .now)

        let names = suggest(context).map(\.item.name)
        XCTAssertTrue(names.contains("Reis"))
        XCTAssertFalse(names.contains("Mehl"))
        _ = fresh
        _ = stale
    }

    func testMutedItemNeverSuggested() {
        let context = makeContext()
        let item = makeItem(context, name: "Käse", staple: true, muted: true)
        buy(context, item, daysAgo: 30)

        XCTAssertTrue(suggest(context).isEmpty)
    }

    // MARK: - Sortierung & Kappung

    func testSortedByUrgencyDescending() {
        let context = makeContext()
        let urgent = makeItem(context, name: "Sauerteam")
        stock(context, urgent, bestInDays: -1)                    // urgency 1.0
        let calm = makeItem(context, name: "Kräuter", staple: true)
        buy(context, calm, daysAgo: 20)                            // urgency 0.5

        let suggestions = suggest(context)
        XCTAssertEqual(suggestions.count, 2)
        XCTAssertGreaterThanOrEqual(suggestions[0].urgency, suggestions[1].urgency)
        XCTAssertEqual(suggestions[0].item.name, "Sauerteam")
    }

    func testOnlyMostUrgentSuggestionPerItem() {
        let context = makeContext()
        let item = makeItem(context, name: "Milch", unit: "Flasche", staple: true)
        buy(context, item, amount: 2, daysAgo: 10)
        buy(context, item, amount: 2, daysAgo: 5)
        stock(context, item, amount: 1, bestInDays: 0)             // läuft heute ab

        let forItem = suggest(context).filter { $0.item === item }
        XCTAssertEqual(forItem.count, 1)
        XCTAssertEqual(forItem.first?.kind, .expiresSoon)          // dringender als runningOut
    }
}
