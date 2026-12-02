import Foundation
import SwiftData

/// Kauf-Statistik pro Artikel (für die Statistik-Ansicht).
struct ItemStat: Identifiable {
    /// Stabil über Neuberechnungen: abgeleitet vom Artikel.
    let id: PersistentIdentifier
    let itemName: String
    let symbol: String
    /// Wie oft gekauft (im Rückblickfenster, in der Einheit(-sgruppe) des jüngsten Kaufs).
    let buyCount: Int
    /// Typischer Abstand zwischen Käufen in Tagen (Median), nil wenn < 2 Kauftage.
    let avgIntervalDays: Double?
    /// Ø Menge pro Kauftag.
    let avgAmount: Double
    let unit: String
    let lastPurchaseDate: Date?
}

enum ItemStatsEngine {
    /// Alle Artikel mit ≥ 1 Kauf im Rückblickfenster (`DefaultSuggestionEngine.purchaseLookback`),
    /// sortiert nach häufigsten Käufen, dann Name. Gerechnet wird – exakt wie in der
    /// Vorschlags-Engine – nur in der Einheit(-sgruppe) des jüngsten Kaufs, damit
    /// Statistik und Vorschlagstext dieselben Zahlen zeigen.
    static func build(context: ModelContext, now: Date = .now) -> [ItemStat] {
        let purchases = (try? context.fetch(FetchDescriptor<PurchaseRecord>())) ?? []
        let byItem = Dictionary(
            grouping: purchases.compactMap { p -> (ObjectIdentifier, PurchaseRecord)? in
                guard let item = p.item else { return nil }
                return (ObjectIdentifier(item), p)
            },
            by: { $0.0 }
        ).mapValues { $0.map(\.1) }

        var stats: [ItemStat] = []
        for records in byItem.values {
            guard let item = records.first?.item,
                  let pattern = PurchasePattern.make(from: records, now: now) else { continue }
            stats.append(ItemStat(
                id: item.persistentModelID,
                itemName: item.name,
                symbol: item.systemSymbol,
                buyCount: pattern.recordCount,
                avgIntervalDays: pattern.intervalDays,
                avgAmount: pattern.averagePerBuyDayDisplay,
                unit: pattern.displayUnit,
                lastPurchaseDate: pattern.lastBuy
            ))
        }
        return stats.sorted {
            if $0.buyCount != $1.buyCount { return $0.buyCount > $1.buyCount }
            return $0.itemName.localizedCaseInsensitiveCompare($1.itemName) == .orderedAscending
        }
    }
}
