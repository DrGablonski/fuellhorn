import Foundation
import SwiftData

/// Repariert SF-Symbolnamen in Artikelbeständen älterer App-Stände. Läuft beim
/// Start und ist idempotent. Zwei Fälle:
/// 1. Symbol existiert auf diesem System nicht → führte zu leeren Kreisen im UI.
/// 2. Eingeführte Fehlzuordnung (Joghurt/Quark mit Kaffeetasse) → Einkaufsbecher.
extension Catalog {
    static func repairSymbols(context: ModelContext) {
        let all: [Item]
        do { all = try context.fetch(FetchDescriptor<Item>()) } catch { return }
        var changed = false
        for item in all {
            if !fhSymbolExists(item.systemSymbol) {
                item.systemSymbol = defaultSymbol(for: item.name)
            } else if item.systemSymbol == "mug.fill",
                      item.name.lowercased().contains("joghurt") || item.name.lowercased().contains("quark") {
                item.systemSymbol = "takeoutbag.and.cup.and.straw.fill"
            } else {
                continue
            }
            item.updatedAt = .now
            changed = true
        }
        if changed { context.fhSave() }
    }
}
