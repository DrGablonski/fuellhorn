import Foundation
import os
import SwiftUI
import SwiftData

/// Zentrale Schreib-Operationen. Alle Features nutzen NUR diese Funktionen,
/// damit Vorrat, Liste und Kaufhistorie konsistent bleiben.
/// ⚠️ Stabile API – Signaturen nicht ändern, nur erweitern.

/// Protokoll für fehlgeschlagene Schreibzugriffe (Datenverlust soll sichtbar bleiben).
let fhStoreLog = Logger(subsystem: "de.gho.Fuellhorn", category: "Store")

extension ModelContext {
    /// Speichert und protokolliert Fehlschläge, statt sie zu verschlucken.
    /// Verbot: `context.fhSave()` – das hat Datenverlust lautlos gemacht.
    func fhSave() {
        do { try save() } catch {
            fhStoreLog.error("Speichern fehlgeschlagen: \(error, privacy: .public)")
        }
    }
}

// MARK: - Katalog (Artikel finden/anlegen + Autovervollständigung)

enum Catalog {
    /// Findet einen Artikel (Groß-/Kleinschreibung & Aliase ignorieren) oder legt ihn an.
    @discardableResult
    static func findOrCreateItem(
        named rawName: String,
        unit: String? = nil,
        zone: Zone? = nil,
        symbol: String? = nil,
        isStaple: Bool = false,
        context: ModelContext
    ) -> Item {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = name.lowercased()
        let all: [Item]
        do { all = try context.fetch(FetchDescriptor<Item>()) } catch { all = [] }
        if let found = all.first(where: { item in
            item.name.lowercased() == lowered || item.aliases.contains { $0.lowercased() == lowered }
        }) {
            return found
        }
        let item = Item(
            name: name.isEmpty ? "Neuer Artikel" : name,
            defaultUnit: unit ?? "Stück",
            preferredZone: zone ?? .pantry,
            systemSymbol: symbol ?? defaultSymbol(for: name),
            isStaple: isStaple
        )
        context.insert(item)
        context.fhSave()
        return item
    }

    /// Vorschläge für die Schnelleingabe: Name oder Alias beginnt mit der Eingabe.
    static func autocomplete(_ query: String, context: ModelContext, limit: Int = 8) -> [Item] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count >= 1 else { return [] }
        let all: [Item]
        do { all = try context.fetch(FetchDescriptor<Item>()) } catch { return [] }
        let starts = all.filter { $0.name.lowercased().hasPrefix(q) }
        let contains = all.filter { item in
            !item.name.lowercased().hasPrefix(q)
                && (item.name.lowercased().contains(q)
                    || item.aliases.contains { $0.lowercased().contains(q) })
        }
        let sorted = (starts + contains).sorted {
            if $0.isStaple != $1.isStaple { return $0.isStaple }
            return $0.name < $1.name
        }
        return Array(sorted.prefix(limit))
    }

    /// Pragmatischer SF-Symbol-Default anhand des Namens.
    static func defaultSymbol(for name: String) -> String {
        let n = name.lowercased()
        let table: [(String, String)] = [
            ("milch", "cup.and.saucer.fill"), ("kaffee", "mug.fill"), ("tee", "mug.fill"),
            ("ei", "capsule.fill"), ("joghurt", "takeoutbag.and.cup.and.straw.fill"),
            ("quark", "takeoutbag.and.cup.and.straw.fill"),
            ("butter", "cube.fill"), ("käse", "triangle.fill"),
            ("brot", "square.fill"), ("toast", "square.fill"), ("nudel", "fork.knife"), ("pasta", "fork.knife"),
            ("reis", "cylinder.fill"), ("obst", "apple.logo"), ("apfel", "apple.logo"),
            ("banane", "leaf.fill"), ("gemüse", "carrot.fill"), ("tomate", "carrot.fill"),
            ("kartoffel", "circle.grid.2x2.fill"), ("pizza", "flame"), ("eis", "snowflake"),
            ("waschmittel", "washer.fill"), ("klopapier", "scroll.fill"),
            ("seife", "bubbles.and.sparkles.fill"), ("zahn", "pills.fill"), ("duschgel", "shower.fill"),
        ]
        for (key, sym) in table where n.contains(key) { return sym }
        return "cart"
    }
}

// MARK: - Vorrat (Lager)

enum Stock {
    /// Erhöht den Bestand; fasst vorhandenen Eintrag (gleicher Artikel+Zone+Einheit) zusammen.
    @discardableResult
    static func add(
        item: Item,
        amount: Double,
        unit: String,
        zone: Zone,
        bestBefore: Date? = nil,
        context: ModelContext
    ) -> InventoryEntry {
        let existing: [InventoryEntry] = (try? context.fetch(
            FetchDescriptor<InventoryEntry>(predicate: #Predicate { $0.zone == zone })
        )) ?? []
        if let entry = existing.first(where: { $0.item === item && $0.unit == unit }) {
            entry.amount += amount
            entry.updatedAt = .now
            if let bestBefore { entry.bestBefore = bestBefore }
            context.fhSave()
            return entry
        }
        let entry = InventoryEntry(item: item, amount: amount, unit: unit, zone: zone, bestBefore: bestBefore)
        context.insert(entry)
        context.fhSave()
        return entry
    }

    static func setAmount(_ entry: InventoryEntry, amount: Double, context: ModelContext) {
        if amount <= 0.0001 {
            remove(entry, context: context)
        } else {
            entry.amount = amount
            entry.updatedAt = .now
            context.fhSave()
        }
    }

    /// Verbraucht (z. B. "eine Milch weg"); bei <= 0 wird der Eintrag gelöscht.
    static func consume(_ entry: InventoryEntry, amount: Double = 1, context: ModelContext) {
        setAmount(entry, amount: ((entry.amount - amount) * 1000).rounded() / 1000, context: context)
    }

    static func remove(_ entry: InventoryEntry, context: ModelContext) {
        context.delete(entry)
        context.fhSave()
    }
}

// MARK: - Einkaufsliste

enum ListOps {
    /// Setzt auf die Einkaufsliste; fasst vorhandene Einträge (gleicher Artikel, ungekauft) zusammen.
    @discardableResult
    static func add(
        item: Item,
        amount: Double,
        unit: String,
        context: ModelContext
    ) -> ShoppingEntry {
        let open: [ShoppingEntry] = (try? context.fetch(
            FetchDescriptor<ShoppingEntry>(predicate: #Predicate { !$0.isBought })
        )) ?? []
        if let existing = open.first(where: { $0.item === item && $0.unit == unit }) {
            existing.amount += amount
            context.fhSave()
            return existing
        }
        let entry = ShoppingEntry(item: item, amount: amount, unit: unit)
        context.insert(entry)
        context.fhSave()
        return entry
    }

    static func setBought(_ entry: ShoppingEntry, _ bought: Bool, context: ModelContext) {
        entry.isBought = bought
        context.fhSave()
    }

    /// "Ins Lager": gekauftes/listiges Item wandert mit Menge/Einheit in den Vorrat
    /// und wird in der Kaufhistorie vermerkt; der Listeneintrag verschwindet.
    static func stockIn(_ entry: ShoppingEntry, to zone: Zone? = nil, context: ModelContext) {
        guard let item = entry.item else { return }
        let targetZone = zone ?? item.preferredZone
        _ = Stock.add(item: item, amount: entry.amount, unit: entry.unit, zone: targetZone, context: context)
        context.insert(PurchaseRecord(item: item, amount: entry.amount, unit: entry.unit, zone: targetZone))
        context.delete(entry)
        context.fhSave()
    }

    static func remove(_ entry: ShoppingEntry, context: ModelContext) {
        context.delete(entry)
        context.fhSave()
    }
}

// MARK: - Zonen ein-/ausblenden (Einstellungen)

/// Welcher Nutzer die Zonen sichtbar hat. Single Source of Truth für alle Features.
final class ZoneManager: ObservableObject {
    static let shared = ZoneManager()

    @AppStorage("fhHiddenZonesRaw") private var hiddenRaw: String = ""

    var visibleZones: [Zone] { Zone.allCases.filter { isVisible($0) } }

    func isVisible(_ zone: Zone) -> Bool {
        hiddenRaw.split(separator: ",").map(String.init).contains(zone.rawValue) == false
    }

    func toggle(_ zone: Zone) {
        var hidden = hiddenRaw.split(separator: ",").map(String.init)
        if let idx = hidden.firstIndex(of: zone.rawValue) {
            hidden.remove(at: idx)
        } else {
            hidden.append(zone.rawValue)
        }
        hiddenRaw = hidden.joined(separator: ",")
    }
}
