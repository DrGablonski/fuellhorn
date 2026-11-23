import Foundation
import SwiftData

/// Kauf-Statistik pro Artikel (für die Statistik-Ansicht).
struct ItemStat: Identifiable {
    let id = UUID()
    let itemName: String
    let symbol: String
    /// Wie oft gekauft insgesamt.
    let buyCount: Int
    /// Ø Tage zwischen Käufen, nil wenn < 2 verschiedene Kauftage.
    let avgIntervalDays: Double?
    /// Ø Menge pro Kauf.
    let avgAmount: Double
    let unit: String
    let lastPurchaseDate: Date?
}

enum ItemStatsEngine {
    /// Alle Artikel mit ≥ 1 Kauf, sortiert nach häufigsten Käufen, dann Name.
    static func build(context: ModelContext) -> [ItemStat] {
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
            guard let item = records.first?.item else { continue }
            let sorted = records.sorted { $0.date < $1.date }
            stats.append(ItemStat(
                itemName: item.name,
                symbol: item.systemSymbol,
                buyCount: records.count,
                avgIntervalDays: Prediction.medianIntervalDays(between: records.map(\.date)),
                avgAmount: records.reduce(0.0) { $0 + $1.amount } / Double(records.count),
                unit: sorted.last?.unit ?? item.defaultUnit,
                lastPurchaseDate: sorted.last?.date
            ))
        }
        return stats.sorted {
            if $0.buyCount != $1.buyCount { return $0.buyCount > $1.buyCount }
            return $0.itemName.localizedCaseInsensitiveCompare($1.itemName) == .orderedAscending
        }
    }
}
