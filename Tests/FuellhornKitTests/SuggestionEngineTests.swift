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
        // Mehrfachkäufe am selben Tag und Käufe an direkt aufeinanderfolgenden Tagen
        // zählen als EIN Kauftag → nur ein Kauftag, kein Intervall.
        XCTAssertNil(Prediction.medianIntervalDays(between: [day(0), day(1), day(1)]))
        // Kauftage 0 und 1 verschmelzen; Abstand zum nächsten Kauftag (Tag 6) = 5.
        XCTAssertEqual(Prediction.medianIntervalDays(between: [day(0), day(1), day(6)]) ?? 0, 5, accuracy: 0.001)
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
        // Alle 5 Tage 2 Flaschen gekauft (4 Kauftage), zuletzt vorgestern → Ø 0,4/d.
        buy(context, item, amount: 2, daysAgo: 15)
        buy(context, item, amount: 2, daysAgo: 10)
        buy(context, item, amount: 2, daysAgo: 5)
        buy(context, item, amount: 2, daysAgo: 2)
        // Reicht 0,9 / 0,4 = 2,25 Tage → klar unter der Schwelle 2,5 (kein Gleichstand
        // auf der Fließkomma-Grenze).
        stock(context, item, amount: 0.9)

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

    func testTwoPurchasesAreNotEnough() {
        let context = makeContext()
        let item = makeItem(context, name: "Tee")
        buy(context, item, daysAgo: 12)
        buy(context, item, daysAgo: 6)
        // Zwei Kauftage = nur ein Intervall → keine Prognose, auch bei leerem Vorrat.
        XCTAssertTrue(suggest(context).isEmpty)
    }

    func testConsecutiveDayPurchasesCountAsOneBuyDay() {
        let context = makeContext()
        let item = makeItem(context, name: "Hefe")
        buy(context, item, daysAgo: 12)
        buy(context, item, daysAgo: 6)
        buy(context, item, daysAgo: 5)   // Folgetag → gleicher Kauftag wie der vorige
        // Effektiv nur 2 Kauftage → keine Prognose.
        XCTAssertTrue(suggest(context).isEmpty)
    }

    func testPurchasesOlderThanLookbackAreIgnored() {
        let context = makeContext()
        let item = makeItem(context, name: "Hafermilch")
        // Drei Käufe, aber alle außerhalb des 240-Tage-Fensters.
        buy(context, item, daysAgo: 300)
        buy(context, item, daysAgo: 290)
        buy(context, item, daysAgo: 280)
        XCTAssertTrue(suggest(context).isEmpty)

        // Dieselbe Historie innerhalb des Fensters → Vorschlag (Vorrat leer, Kauf nicht zu alt).
        let other = makeItem(context, name: "Sojamilch")
        buy(context, other, daysAgo: 30)
        buy(context, other, daysAgo: 20)
        buy(context, other, daysAgo: 10)
        XCTAssertEqual(suggest(context).first { $0.item === other }?.kind, .runningOut)
    }

    func testEmptyStockButLastPurchaseTooOldNotSuggested() {
        let context = makeContext()
        let item = makeItem(context, name: "Ingwer")
        // Alle 5 Tage, aber zuletzt vor 20 Tagen (> 3 × 5) → nicht mehr regelmäßig gekauft.
        buy(context, item, daysAgo: 30)
        buy(context, item, daysAgo: 25)
        buy(context, item, daysAgo: 20)
        XCTAssertTrue(suggest(context).isEmpty)
    }

    func testEmptyStockWithinThreeIntervalsStillSuggested() {
        let context = makeContext()
        let item = makeItem(context, name: "Ingwer")
        // Zuletzt vor 14 Tagen bei Intervall 5 (<= 15) → noch aktuell.
        buy(context, item, daysAgo: 24)
        buy(context, item, daysAgo: 19)
        buy(context, item, daysAgo: 14)
        XCTAssertEqual(suggest(context).first?.kind, .runningOut)
    }

    func testZeroAmountPurchasesIgnored() {
        let context = makeContext()
        let item = makeItem(context, name: "Salz")
        buy(context, item, amount: 0, daysAgo: 20)
        buy(context, item, amount: 0, daysAgo: 10)
        buy(context, item, amount: 0, daysAgo: 4)
        XCTAssertTrue(suggest(context).isEmpty)
    }

    func testZeroAmountStockCountsAsEmptyForStaple() {
        let context = makeContext()
        let item = makeItem(context, name: "Zucker", staple: true)
        buy(context, item, daysAgo: 40)
        stock(context, item, amount: 0)
        XCTAssertEqual(suggest(context).first { $0.item === item }?.kind, .outOfStockStaple)
    }

    // MARK: - Einheiten

    func testUnitNormalization() {
        XCTAssertEqual(UnitPresets.normalized(amount: 1.5, unit: "kg").amount, 1500, accuracy: 0.001)
        XCTAssertEqual(UnitPresets.normalized(amount: 1.5, unit: "kg").unit, "g")
        XCTAssertEqual(UnitPresets.normalized(amount: 2, unit: "L").amount, 2000, accuracy: 0.001)
        XCTAssertEqual(UnitPresets.normalized(amount: 2, unit: "l").unit, "ml")
        XCTAssertEqual(UnitPresets.normalized(amount: 3, unit: "Stück").unit, "Stück")
        XCTAssertEqual(UnitPresets.unitKey("KG"), UnitPresets.unitKey("g"))
        XCTAssertNotEqual(UnitPresets.unitKey("g"), UnitPresets.unitKey("ml"))
    }

    func testStockInOtherUnitIsNotTreatedAsEmpty() {
        let context = makeContext()
        let item = makeItem(context, name: "Äpfel", unit: "kg")
        buy(context, item, amount: 1, unit: "kg", daysAgo: 20)
        buy(context, item, amount: 1, unit: "kg", daysAgo: 14)
        buy(context, item, amount: 1, unit: "kg", daysAgo: 8)
        stock(context, item, amount: 6, unit: "Stück")   // nicht vergleichbar mit kg

        XCTAssertTrue(suggest(context).isEmpty, "Vorrat in „Stück“ darf nicht als leer gelten")
    }

    func testStockInGramsMatchesPurchaseInKilograms() {
        let context = makeContext()
        let item = makeItem(context, name: "Mehl", unit: "kg")
        buy(context, item, amount: 1, unit: "kg", daysAgo: 20)
        buy(context, item, amount: 1, unit: "kg", daysAgo: 14)
        buy(context, item, amount: 1, unit: "kg", daysAgo: 8)
        // 4000 g = 4 kg bei Ø 1 kg pro 6 Tage → reicht ~24 Tage: kein Vorschlag.
        stock(context, item, amount: 4000, unit: "g")
        XCTAssertTrue(suggest(context).isEmpty)
    }

    func testOnlyUnitOfLatestPurchaseIsEvaluated() {
        let context = makeContext()
        let item = makeItem(context, name: "Reis", unit: "Packung")
        // Alte Käufe in Packung, der jüngste Kauf in kg: nur kg zählt (hier nur 1 Kauftag → keine Prognose).
        buy(context, item, amount: 1, unit: "Packung", daysAgo: 30)
        buy(context, item, amount: 1, unit: "Packung", daysAgo: 20)
        buy(context, item, amount: 1, unit: "Packung", daysAgo: 10)
        buy(context, item, amount: 1, unit: "kg", daysAgo: 2)
        XCTAssertTrue(suggest(context).isEmpty)
    }

    func testSuggestedUnitIsLatestPurchaseUnit() {
        let context = makeContext()
        let item = makeItem(context, name: "Kartoffeln", unit: "kg")
        buy(context, item, amount: 2, unit: "kg", daysAgo: 20)
        buy(context, item, amount: 2, unit: "kg", daysAgo: 14)
        buy(context, item, amount: 2, unit: "kg", daysAgo: 8)
        let suggestion = suggest(context).first { $0.item === item }
        XCTAssertEqual(suggestion?.kind, .runningOut)
        XCTAssertEqual(suggestion?.suggestedUnit, "kg")
        XCTAssertEqual(suggestion?.suggestedAmount ?? 0, 2, accuracy: 0.001)
    }

    // MARK: - Ausgeblendete Zonen

    func testHiddenZoneStockIgnoredForExpiry() {
        let context = makeContext()
        let item = makeItem(context, name: "Tiefkühlpizza")
        let entry = stock(context, item, bestInDays: 1)
        entry.zone = .freezer

        let visible = Set(Zone.allCases).subtracting([.freezer])
        let hidden = DefaultSuggestionEngine(visibleZones: visible).suggestions(context: context)
        XCTAssertTrue(hidden.isEmpty)
        let all = DefaultSuggestionEngine().suggestions(context: context)
        XCTAssertEqual(all.first?.kind, .expiresSoon)
    }

    func testItemWithHiddenPreferredZoneNotSuggestedForRunningOutOrStaple() {
        let context = makeContext()
        let item = makeItem(context, name: "Spülmittel", staple: true)
        item.preferredZone = .household
        buy(context, item, daysAgo: 30)
        buy(context, item, daysAgo: 20)
        buy(context, item, daysAgo: 10)

        XCTAssertFalse(suggest(context).isEmpty)
        let visible = Set(Zone.allCases).subtracting([.household])
        XCTAssertTrue(DefaultSuggestionEngine(visibleZones: visible).suggestions(context: context).isEmpty)
    }

    // MARK: - Stabile IDs

    func testSuggestionIDsAreStableAcrossRuns() {
        let context = makeContext()
        let item = makeItem(context, name: "Joghurt")
        stock(context, item, bestInDays: 1)
        let first = suggest(context).map(\.id)
        let second = suggest(context).map(\.id)
        XCTAssertEqual(first, second)
        XCTAssertFalse(first.isEmpty)
    }

    func testEmptyStockWithHistorySuggests() {
        let context = makeContext()
        let item = makeItem(context, name: "Eier", unit: "Packung")
        // Mindestens 3 Kauftage (`minBuyDaysForPrediction`), sonst keine Prognose.
        buy(context, item, daysAgo: 27)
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
        // Nur 2 Käufe → keine Intervall-Prognose; kein Vorrat → Grundnahrungsmittel-Regel greift.
        buy(context, item, daysAgo: 40)
        buy(context, item, daysAgo: 12)

        let kinds = suggest(context).filter { $0.item === item }.map(\.kind)
        XCTAssertEqual(kinds, [.outOfStockStaple])
    }

    func testAlmostEmptyStockLetsRunningOutBeatStaple() {
        let context = makeContext()
        let item = makeItem(context, name: "Butter", staple: true)
        buy(context, item, daysAgo: 52)
        buy(context, item, daysAgo: 26)
        buy(context, item, daysAgo: 12)
        stock(context, item, amount: 0.00001)   // faktisch leer, aber > 0 → Staple greift nicht

        // Reichweite winzig → runningOut; die Staple-Regel greift wegen vorhandenem Eintrag nicht.
        let kinds = suggest(context).filter { $0.item === item }.map(\.kind)
        XCTAssertEqual(kinds, [.runningOut])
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
        buy(context, item, amount: 2, daysAgo: 15)
        buy(context, item, amount: 2, daysAgo: 10)
        buy(context, item, amount: 2, daysAgo: 5)
        stock(context, item, amount: 0.9, bestInDays: 0)             // läuft heute ab

        let forItem = suggest(context).filter { $0.item === item }
        XCTAssertEqual(forItem.count, 1)
        XCTAssertEqual(forItem.first?.kind, .expiresSoon)          // dringender als runningOut
    }

    // MARK: - ItemStats

    func testItemStatsDoNotMixUnits() {
        let context = makeContext()
        let item = makeItem(context, name: "Zucker", unit: "kg")
        buy(context, item, amount: 1, unit: "kg", daysAgo: 30)
        buy(context, item, amount: 500, unit: "g", daysAgo: 20)
        buy(context, item, amount: 1.5, unit: "KG", daysAgo: 10)

        let stats = ItemStatsEngine.build(context: context)
        XCTAssertEqual(stats.count, 1)
        let stat = stats[0]
        // Jüngster Kauf in „KG“ → kg/g werden in Basiseinheit zusammengerechnet:
        // (1000 + 500 + 1500) / 3 = 1000 g = 1 kg pro Kauftag.
        XCTAssertEqual(stat.unit, "KG")
        XCTAssertEqual(stat.avgAmount, 1.0, accuracy: 0.001)
        XCTAssertEqual(stat.buyCount, 3)
        XCTAssertEqual(stat.avgIntervalDays ?? 0, 10, accuracy: 0.001)
    }

    func testItemStatsIgnoreOtherUnitGroupAndOldPurchases() {
        let context = makeContext()
        let item = makeItem(context, name: "Eier", unit: "Packung")
        buy(context, item, amount: 10, unit: "Stück", daysAgo: 300)   // außerhalb des Fensters
        buy(context, item, amount: 1, unit: "Packung", daysAgo: 30)
        buy(context, item, amount: 3, unit: "Packung", daysAgo: 20)
        buy(context, item, amount: 0, unit: "Packung", daysAgo: 15)   // Menge 0 ignoriert

        let stat = ItemStatsEngine.build(context: context).first
        XCTAssertEqual(stat?.unit, "Packung")
        XCTAssertEqual(stat?.buyCount, 2)
        XCTAssertEqual(stat?.avgAmount ?? 0, 2, accuracy: 0.001)
    }

    func testItemStatMatchesSuggestionInterval() {
        let context = makeContext()
        let item = makeItem(context, name: "Brot")
        buy(context, item, daysAgo: 20)
        buy(context, item, daysAgo: 14)
        buy(context, item, daysAgo: 8)

        let stat = ItemStatsEngine.build(context: context).first
        XCTAssertEqual(stat?.avgIntervalDays ?? 0, 6, accuracy: 0.001)
        let detail = suggest(context).first { $0.item === item }?.detail ?? ""
        XCTAssertTrue(detail.contains("etwa alle 6 Tage"), detail)
    }

    func testItemStatIDsAreStable() {
        let context = makeContext()
        let item = makeItem(context, name: "Brot")
        buy(context, item, daysAgo: 5)
        XCTAssertEqual(ItemStatsEngine.build(context: context).map(\.id),
                       ItemStatsEngine.build(context: context).map(\.id))
    }
}
