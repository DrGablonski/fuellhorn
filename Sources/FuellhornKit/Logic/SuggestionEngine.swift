import Foundation
import SwiftData

/// Reine, gut testbare Helfer für die Intervall-Prognose.
enum Prediction {
    /// Fasst Käufe zu „Kauftagen“ zusammen: Käufe am selben Kalendertag werden
    /// summiert, und ein Kauf am direkt folgenden Tag gehört zum selben Kauftag
    /// (Nachkauf/Vergessenes – kein echter Rhythmus von 1 Tag). Ein Kauftag liegt
    /// auf dem ersten Tag der Gruppe; Mengen <= 0 werden ignoriert. Aufsteigend sortiert.
    /// Folge: Abstände zwischen Kauftagen sind immer >= 2 Tage.
    static func buyDays(_ records: [(date: Date, amount: Double)]) -> [(date: Date, amount: Double)] {
        let cal = Calendar.current
        let perDay = Dictionary(grouping: records.filter { $0.amount > 0 }) { cal.startOfDay(for: $0.date) }
        var result: [(date: Date, amount: Double)] = []
        for day in perDay.keys.sorted() {
            let amount = (perDay[day] ?? []).reduce(0.0) { $0 + $1.amount }
            if let last = result.last, (cal.dateComponents([.day], from: last.date, to: day).day ?? 0) <= 1 {
                result[result.count - 1] = (last.date, last.amount + amount)
            } else {
                result.append((day, amount))
            }
        }
        return result
    }

    /// Median der Tages-Abstände zwischen Kauftagen (siehe `buyDays`). nil, wenn
    /// weniger als 2 Kauftage. Das Ergebnis ist durch die Zusammenfassung >= 2 Tage.
    static func medianIntervalDays(between dates: [Date]) -> Double? {
        let cal = Calendar.current
        let days = buyDays(dates.map { (date: $0, amount: 1.0) }).map(\.date)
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

    /// Ø Menge pro Kauftag aus den Kaufdaten (Mehrfachkäufe am Tag werden zusammengezählt,
    /// Mengen <= 0 ignoriert).
    static func averageAmountPerBuyDay(_ records: [(date: Date, amount: Double)]) -> Double? {
        let perDay = buyDays(records).map(\.amount)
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

/// Kaufmuster eines Artikels in genau EINER Einheit(-sgruppe): der des jüngsten Kaufs
/// im Rückblickfenster. Gemeinsame Grundlage für Vorschläge und Statistik.
struct PurchasePattern {
    /// Vergleichsschlüssel der Einheit (siehe `UnitPresets.unitKey`).
    let unitKey: String
    /// Einheit des jüngsten Kaufs, wie der Nutzer sie eingegeben hat.
    let displayUnit: String
    /// Faktor Anzeigeeinheit → Basiseinheit (kg: 1000).
    let factor: Double
    /// Anzahl gültiger Käufe (Menge > 0) im Fenster in dieser Einheitsgruppe.
    let recordCount: Int
    /// Anzahl Kauftage (zusammengefasst, siehe `Prediction.buyDays`).
    let buyDayCount: Int
    let lastBuy: Date
    /// Median-Intervall in Tagen, nil bei < 2 Kauftagen.
    let intervalDays: Double?
    /// Ø Menge pro Kauftag in Basiseinheit.
    let averagePerBuyDay: Double

    /// Ø Menge pro Kauftag in der Anzeigeeinheit.
    var averagePerBuyDayDisplay: Double { averagePerBuyDay / factor }

    static func make(
        from purchases: [PurchaseRecord],
        now: Date = .now,
        lookback: TimeInterval = DefaultSuggestionEngine.purchaseLookback
    ) -> PurchasePattern? {
        let recent = purchases.filter { $0.amount > 0 && now.timeIntervalSince($0.date) < lookback }
        guard let latest = recent.max(by: { $0.date < $1.date }) else { return nil }
        let key = UnitPresets.unitKey(latest.unit)
        let same = recent.filter { UnitPresets.unitKey($0.unit) == key }
        let samples = same.map {
            (date: $0.date, amount: UnitPresets.normalized(amount: $0.amount, unit: $0.unit).amount)
        }
        return PurchasePattern(
            unitKey: key,
            displayUnit: latest.unit.trimmingCharacters(in: .whitespacesAndNewlines),
            factor: UnitPresets.baseFactor(of: latest.unit),
            recordCount: same.count,
            buyDayCount: Prediction.buyDays(samples).count,
            lastBuy: latest.date,
            intervalDays: Prediction.medianIntervalDays(between: same.map(\.date)),
            averagePerBuyDay: Prediction.averageAmountPerBuyDay(samples) ?? 0
        )
    }
}

/// Vorschlags-Engine: erkennt knapp werdende Artikel, ablaufende Ware und
/// vergessene Grundnahrungsmittel anhand von Kaufhistorie + Vorrat.
/// Liest nur – verändert nie etwas am Datenspeicher.
struct DefaultSuggestionEngine: SuggestionProviding {
    /// Zonen, die der Nutzer eingeblendet hat. Vorrat in ausgeblendeten Zonen wird
    /// ignoriert, Artikel mit ausgeblendeter Standardzone nicht vorgeschlagen.
    let visibleZones: Set<Zone>

    init(visibleZones: Set<Zone> = Set(Zone.allCases)) {
        self.visibleZones = visibleZones
    }

    /// Mindestanzahl Kauftage (= 2 Intervalle), bevor „Wird knapp“ greift.
    static let minBuyDaysForPrediction = 3
    /// Leerer Vorrat, aber letzter Kauf länger als das N-fache Intervall her:
    /// Artikel wird offenbar nicht mehr regelmäßig gekauft → nicht mehr vorschlagen.
    static let staleIntervalFactor = 3.0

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

            // Nur Vorrat, der wirklich da ist (Menge > 0) und in einer sichtbaren Zone liegt.
            let stock = (stockByItem[id] ?? []).filter { $0.amount > 0 && visibleZones.contains($0.zone) }
            let validBuys = (purchasesByItem[id] ?? []).filter { $0.amount > 0 }
            let zoneVisible = visibleZones.contains(item.preferredZone)

            addExpirySuggestion(for: item, stock: stock, add: add, now: now)
            if zoneVisible {
                addRunningOutSuggestions(for: item, buys: validBuys, stock: stock, add: add, now: now)
                addStapleSuggestion(for: item, stock: stock, hasPurchases: !validBuys.isEmpty, add: add, now: now)
            }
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
            suggestedUnit: entry.unit,
            entryID: entry.persistentModelID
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
        // Nur die Einheit(-sgruppe) des jüngsten Kaufs im Rückblickfenster auswerten.
        guard let pattern = PurchasePattern.make(from: buys, now: now) else { return }
        // Mindestens 3 Kauftage (= 2 Intervalle), sonst ist die Prognose Zufall.
        guard pattern.buyDayCount >= Self.minBuyDaysForPrediction,
              let interval = pattern.intervalDays, interval > 0,
              pattern.averagePerBuyDay > 0 else { return }

        // Vorrat in vergleichbarer Einheit aufsummieren; Vorrat in anderer Einheit
        // (z. B. „Stück“ statt „kg“) lässt sich nicht verrechnen.
        var stockSame = 0.0
        var hasIncomparableStock = false
        for entry in stock {
            if UnitPresets.unitKey(entry.unit) == pattern.unitKey {
                stockSame += UnitPresets.normalized(amount: entry.amount, unit: entry.unit).amount
            } else {
                hasIncomparableStock = true
            }
        }

        let threshold = Self.runningOutAlertThreshold(interval: interval)
        let lastBuyDays = max(0, FHDate.daysUntil(now, from: pattern.lastBuy))
        let daysLeft: Double
        if stockSame <= 0 {
            // Etwas im Haus, nur in anderer Einheit: nicht als „leer“ werten.
            if hasIncomparableStock { return }
            // Seit mehr als 3 Intervallen nichts mehr gekauft: Gewohnheit offenbar vorbei.
            if Double(lastBuyDays) > Self.staleIntervalFactor * interval { return }
            daysLeft = 0
        } else {
            guard let p = Prediction.projectedDaysLeft(
                stock: stockSame,
                averageAmountPerBuy: pattern.averagePerBuyDay,
                intervalDays: interval
            ) else { return }
            daysLeft = p
            guard daysLeft <= threshold else { return }
        }

        let since = FHDate.sinceString(pattern.lastBuy, from: now) ?? "vor langer Zeit"
        let detail: String
        let urgency: Double
        if daysLeft <= 0 {
            detail = "etwa alle \(Self.roundDays(interval)) Tage gekauft, zuletzt \(since) – nichts mehr im Haus"
            urgency = Urgency.emptyWithHistory
        } else {
            let wholeDays = max(1, Int(daysLeft.rounded()))
            let dayWord = wholeDays == 1 ? "Tag" : "Tagen"
            detail = "etwa alle \(Self.roundDays(interval)) Tage gekauft, zuletzt \(since) – Vorrat reicht ca. \(wholeDays) \(dayWord)"
            urgency = min(Urgency.dynamicCeiling, max(Urgency.dynamicFloor, 1.0 - daysLeft / threshold))
        }
        add(Suggestion(
            item: item,
            kind: .runningOut,
            detail: detail,
            urgency: urgency,
            suggestedAmount: max(1, pattern.averagePerBuyDayDisplay.rounded(.up)),
            suggestedUnit: pattern.displayUnit.isEmpty ? item.defaultUnit : pattern.displayUnit
        ))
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
