import Foundation
import SwiftData

/// Reine, gut testbare Helfer für die Intervall-Prognose.
enum Prediction {
    /// Median der Tages-Abstände zwischen Kauftagen (Mehrfachkäufe am selben Tag
    /// zählen als ein Tag). nil, wenn weniger als 2 verschiedene Kauftage.
    static func medianIntervalDays(between dates: [Date]) -> Double? {
        let cal = Calendar.current
        let days = Set(dates.map { cal.startOfDay(for: $0) }).sorted()
        guard days.count >= 2 else { return nil }
        var intervals: [Double] = []
        for i in 1 ..< days.count {
            let gap = cal.dateComponents([.day], from: days[i - 1], to: days[i]).day ?? 0
            if gap > 0 { intervals.append(Double(gap)) }
        }
        guard !intervals.isEmpty else { return nil }
        intervals.sort()
        let n = intervals.count
        if n % 2 == 1 { return intervals[n / 2] }
        return (intervals[n / 2 - 1] + intervals[n / 2]) / 2
    }

    /// Ø Menge pro Kauf aus den Kaufdaten (Mehrfachkäufe am Tag werden zusammengezählt).
    static func averageAmountPerBuyDay(_ records: [(date: Date, amount: Double)]) -> Double? {
        let cal = Calendar.current
        let perDay = Dictionary(grouping: records) { cal.startOfDay(for: $0.date) }
            .map { $0.value.reduce(0.0) { $0 + $1.amount } }
        guard !perDay.isEmpty else { return nil }
        return perDay.reduce(0, +) / Double(perDay.count)
    }

    /// Wie lange der aktuelle Vorrat bei gelernter Verbrauchsrate noch reicht (Tage).
    static func projectedDaysLeft(stock: Double, averageAmountPerBuy: Double, intervalDays: Double) -> Double? {
        guard intervalDays > 0, averageAmountPerBuy > 0 else { return nil }
        let rate = averageAmountPerBuy / intervalDays
        guard rate > 0 else { return nil }
        return max(0, stock / rate)
    }
}

/// Vorschlags-Engine: erkennt knapp werdende Artikel, ablaufende Ware und
/// vergessene Grundnahrungsmittel anhand von Kaufhistorie + Vorrat.
/// Liest nur – verändert nie etwas am Datenspeicher.
struct DefaultSuggestionEngine: SuggestionProviding {
    init() {}

    /// Rückblickfenster für die Kaufhistorie (~8 Monate): Ältere Käufe verwässern
    /// gelernte Verbrauchsmuster (Saisonalität, Umzüge, alte Gewohnheiten).
    static let purchaseLookback: TimeInterval = 240 * 86400
    /// Starthilfe: ein Grundnahrungsmittel aus dem Startkatalog ohne jede Historie
    /// wird nur in den ersten 3 Wochen vorgeschlagen – danach meldet es sich nur
    /// noch, wenn es nachweislich schon mal gekauft wurde.
    static let stapleGracePeriod: TimeInterval = 21 * 86400

    /// Dringlichkeits-Skala (0…1, höhere Werte sortieren weiter oben). Das sind
    /// reine UI-Reihenfolge-Werte, keine Wahrscheinlichkeiten.
    enum Urgency {
        static let expired = 1.0                 // abgelaufen oder heute fällig
        static let dueTomorrow = 0.95
        static let dueIn2Days = 0.8
        static let dueIn3Days = 0.6
        static let emptyWithHistory = 0.9        // „Wird knapp“, Vorrat schon leer
        static let knownStaple = 0.5             // Grundnahrungsmittel, leer, mit Historie
        static let freshStapleWithoutHistory = 0.45 // bleibt knapp hinter dem bekannten Klassiker
        static let dynamicFloor = 0.3            // „Wird knapp“ mit vollem Puffer (Obergrenze)
        static let dynamicCeiling = 0.9          // „Wird knapp“ kurz vor knapp
    }

    /// Alarm-Schwelle für „Wird knapp“ in Tagen: die Hälfte des gelernten Kauf-
    /// intervalls, aber mindestens 1,5 und nie mehr als 5 Tage. So warnt die App
    /// bei der Wochen-Milch früh, ohne bei Monatsartikeln sechs Wochen zu poltern.
    static func runningOutAlertThreshold(interval: Double) -> Double {
        min(interval, min(5, max(1.5, interval * 0.5)))
    }

    func suggestions(context: ModelContext) -> [Suggestion] {
        let items = (try? context.fetch(FetchDescriptor<Item>())) ?? []
        let inventory = (try? context.fetch(FetchDescriptor<InventoryEntry>())) ?? []
        let shopping = (try? context.fetch(FetchDescriptor<ShoppingEntry>())) ?? []
        let purchases = (try? context.fetch(FetchDescriptor<PurchaseRecord>())) ?? []
        let now = Date.now

        let onList = Set(shopping.compactMap { $0.item.map(ObjectIdentifier.init) })
        let stockByItem = Dictionary(
            grouping: inventory.compactMap { e -> (ObjectIdentifier, InventoryEntry)? in
                guard let item = e.item else { return nil }
                return (ObjectIdentifier(item), e)
            },
            by: { $0.0 }
        ).mapValues { $0.map(\.1) }
        let purchasesByItem = Dictionary(
            grouping: purchases.compactMap { p -> (ObjectIdentifier, PurchaseRecord)? in
                guard let item = p.item else { return nil }
                return (ObjectIdentifier(item), p)
            },
            by: { $0.0 }
        ).mapValues { $0.map(\.1) }

        var bestPerItem: [ObjectIdentifier: Suggestion] = [:]
        func add(_ suggestion: Suggestion) {
            let key = ObjectIdentifier(suggestion.item)
            if let existing = bestPerItem[key], existing.urgency >= suggestion.urgency { return }
            bestPerItem[key] = suggestion
        }

        for item in items {
            let id = ObjectIdentifier(item)
            // Stummgeschaltete und Artikel, die schon auf der Liste stehen (offen oder gekauft), nie vorschlagen.
            if item.isMuted || onList.contains(id) { continue }

            let stock = stockByItem[id] ?? []
            let buys = purchasesByItem[id] ?? []
            let recentBuys = buys.filter { now.timeIntervalSince($0.date) < Self.purchaseLookback }

            addExpirySuggestion(for: item, stock: stock, add: add, now: now)
            addRunningOutSuggestions(for: item, buys: recentBuys, stock: stock, add: add, now: now)
            addStapleSuggestion(for: item, stock: stock, hasPurchases: !buys.isEmpty, add: add, now: now)
        }

        return bestPerItem.values
            .sorted {
                if $0.urgency != $1.urgency { return $0.urgency > $1.urgency }
                return $0.item.name.localizedCaseInsensitiveCompare($1.item.name) == .orderedAscending
            }
            // UI-Obergrenze, keine Logik-Grenze: weil vorher nach Dringlichkeit sortiert
            // wurde, fallen nie die dringendsten Artikel unten raus.
            .prefix(30)
            .map { $0 }
    }

    // MARK: - Art 1: Läuft bald ab

    private func addExpirySuggestion(
        for item: Item,
        stock: [InventoryEntry],
        add: (Suggestion) -> Void,
        now: Date
    ) {
        let dated = stock.compactMap { entry -> (Int, InventoryEntry)? in
            guard let bestBefore = entry.bestBefore else { return nil }
            return (FHDate.daysUntil(bestBefore, from: now), entry)
        }
        guard let (days, entry) = dated.min(by: { $0.0 < $1.0 }) else { return }
        guard days <= 3 else { return }

        let urgency: Double
        switch days {
        case ..<1: urgency = Urgency.expired      // abgelaufen oder heute
        case 1: urgency = Urgency.dueTomorrow
        case 2: urgency = Urgency.dueIn2Days
        default: urgency = Urgency.dueIn3Days     // in 3 Tagen
        }
        add(Suggestion(
            item: item,
            kind: .expiresSoon,
            detail: FHDate.bestBeforeString(entry.bestBefore, from: now) ?? "Bald abgelaufen",
            urgency: urgency,
            suggestedAmount: max(1, entry.amount),
            suggestedUnit: entry.unit
        ))
    }

    // MARK: - Art 2: Wird knapp (Intervall-Prognose)

    private func addRunningOutSuggestions(
        for item: Item,
        buys: [PurchaseRecord],
        stock: [InventoryEntry],
        add: (Suggestion) -> Void,
        now: Date
    ) {
        let groupsByUnit = Dictionary(grouping: buys, by: { $0.unit })
        let stockByUnit = Dictionary(grouping: stock, by: { $0.unit })
            .mapValues { entries in entries.reduce(0.0) { $0 + $1.amount } }

        for (unit, records) in groupsByUnit {
            guard records.count >= 2 else { continue }
            guard let interval = Prediction.medianIntervalDays(between: records.map(\.date)), interval > 0 else { continue }
            let avgPerBuy = Prediction.averageAmountPerBuyDay(records.map { ($0.date, $0.amount) }) ?? 0
            guard avgPerBuy > 0 else { continue }

            let stockForUnit = stockByUnit[unit] ?? 0
            let projected = Prediction.projectedDaysLeft(
                stock: stockForUnit,
                averageAmountPerBuy: avgPerBuy,
                intervalDays: interval
            )

            // Alarm-Schwelle: spätestens die Hälfte des Lernintervalls, aber nie länger als 5 Tage.
            let threshold = Self.runningOutAlertThreshold(interval: interval)
            let daysLeft: Double
            if stockForUnit <= 0 {
                daysLeft = 0
            } else {
                guard let p = projected else { continue }
                daysLeft = p
                guard daysLeft <= threshold else { continue }
            }

            let lastBuy = records.map(\.date).max()
            let since = FHDate.sinceString(lastBuy, from: now) ?? "vor langer Zeit"
            let detail: String
            let urgency: Double
            if daysLeft <= 0 {
                detail = "Ø alle \(Self.roundDays(interval)) Tage gekauft, zuletzt \(since) – nichts mehr im Haus"
                urgency = Urgency.emptyWithHistory
            } else {
                let wholeDays = max(1, Int(daysLeft.rounded()))
                let dayWord = wholeDays == 1 ? "Tag" : "Tagen"
                detail = "Ø alle \(Self.roundDays(interval)) Tage gekauft, zuletzt \(since) – Vorrat reicht ca. \(wholeDays) \(dayWord)"
                urgency = min(Urgency.dynamicCeiling, max(Urgency.dynamicFloor, 1.0 - daysLeft / threshold))
            }
            add(Suggestion(
                item: item,
                kind: .runningOut,
                detail: detail,
                urgency: urgency,
                suggestedAmount: max(1, (avgPerBuy).rounded(.up)),
                suggestedUnit: unit
            ))
        }
    }

    // MARK: - Art 3: Grundnahrungsmittel nicht mehr im Haus

    private func addStapleSuggestion(
        for item: Item,
        stock: [InventoryEntry],
        hasPurchases: Bool,
        add: (Suggestion) -> Void,
        now: Date
    ) {
        guard item.isStaple, stock.isEmpty else { return }
        if hasPurchases {
            add(Suggestion(
                item: item,
                kind: .outOfStockStaple,
                detail: "Grundnahrungsmittel nicht mehr im Haus",
                urgency: Urgency.knownStaple,
                suggestedAmount: 1,
                suggestedUnit: item.defaultUnit
            ))
        } else if now.timeIntervalSince(item.createdAt) < Self.stapleGracePeriod {
            // Frisch angelegter Klassiker ohne jede Historie: als Starthilfe vorschlagen.
            add(Suggestion(
                item: item,
                kind: .outOfStockStaple,
                detail: "Grundnahrungsmittel nicht mehr im Haus",
                urgency: Urgency.freshStapleWithoutHistory,
                suggestedAmount: 1,
                suggestedUnit: item.defaultUnit
            ))
        }
    }

    private static func roundDays(_ value: Double) -> Int {
        max(1, Int(value.rounded()))
    }
}
