import Foundation
import os
import SwiftData

/// Startdaten und Demo-Modus.
enum SeedData {
    /// Legt beim ersten Start den Artikelkatalog an (Grundnahrungsmittel, Haushaltsklassiker).
    /// Idempotent: macht nichts, wenn schon Artikel existieren. Ein FEHLGESCHLAGENER Fetch
    /// gilt nicht als „leer“ – sonst würde der Katalog doppelt angelegt bzw. per Unique-Upsert
    /// bestehende Artikel überschrieben.
    static func seedIfNeeded(context: ModelContext) {
        let existingCount: Int
        do {
            existingCount = try context.fetchCount(FetchDescriptor<Item>())
        } catch {
            fhStoreLog.error("Katalog-Prüfung fehlgeschlagen, Seed übersprungen: \(error, privacy: .public)")
            return
        }
        guard existingCount == 0 else { return }
        for seed in catalog {
            context.insert(makeItem(seed))
        }
        context.fhSave()
    }

    private static func makeItem(_ seed: SeedItem) -> Item {
        Item(
            name: seed.name,
            aliases: seed.aliases,
            defaultUnit: seed.unit,
            preferredZone: seed.zone,
            systemSymbol: seed.symbol,
            isStaple: seed.staple
        )
    }

    /// Fügt realistische Demo-Daten hinzu (Vorrat + Kaufhistorie + MHD-Fälle),
    /// damit die App sofort lebendig aussieht. Nur aus Onboarding/Einstellungen.
    /// Demo-Einträge sind immer eigene Einträge mit `isDemoData = true` (nie mit echten
    /// Mengen zusammengefasst), damit `removeDemoData` nur sie entfernt.
    /// Idempotent: macht nichts, wenn bereits Demodaten existieren – echte Käufe stören nicht.
    /// - Returns: `true`, wenn Demodaten angelegt und gespeichert wurden.
    @discardableResult
    static func addDemoData(context: ModelContext) -> Bool {
        guard !hasDemoData(context: context) else { return false }
        seedIfNeeded(context: context)

        // Katalog einmal laden; fehlt ein Demo-Artikel (vom Nutzer gelöscht/umbenannt),
        // wird er aus dem Seed-Katalog nachgelegt, damit der Button nie still nichts tut.
        // Fetch-Fehler NICHT als leeren Katalog werten (sonst Upsert über bestehende Artikel).
        var byName: [String: Item] = [:]
        do {
            for it in try context.fetch(FetchDescriptor<Item>()) {
                byName[it.name.lowercased()] = it
            }
        } catch {
            fhStoreLog.error("Demodaten: Katalog nicht lesbar: \(error, privacy: .public)")
            return false
        }
        func item(_ name: String) -> Item? {
            if let found = byName[name.lowercased()] { return found }
            guard let seed = catalog.first(where: { $0.name == name }) else { return nil }
            let created = makeItem(seed)
            context.insert(created)
            byName[name.lowercased()] = created
            return created
        }
        var inserted = false
        func buy(_ name: String, _ amount: Double, unitOverride: String? = nil, zoneOverride: Zone? = nil, daysAgo: Int) {
            guard let it = item(name) else { return }
            let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
            context.insert(PurchaseRecord(
                item: it,
                amount: amount,
                unit: unitOverride ?? it.defaultUnit,
                zone: zoneOverride ?? it.preferredZone,
                date: date,
                isDemoData: true
            ))
            inserted = true
        }
        func stock(_ name: String, _ amount: Double, bestInDays: Int? = nil, zoneOverride: Zone? = nil) {
            guard let it = item(name) else { return }
            let best = bestInDays.flatMap { Calendar.current.date(byAdding: .day, value: $0, to: .now) }
            context.insert(InventoryEntry(
                item: it,
                amount: amount,
                unit: it.defaultUnit,
                zone: zoneOverride ?? it.preferredZone,
                bestBefore: best,
                isDemoData: true
            ))
            inserted = true
        }

        // Kaufhistorie über die letzten ~90 Tage mit glaubwürdigen Intervallen.
        for d in stride(from: 88, through: 3, by: -5) { buy("Milch", 2, daysAgo: d) }
        for d in stride(from: 85, through: 4, by: -9) { buy("Eier", 1, daysAgo: d) }
        for d in stride(from: 84, through: 7, by: -14) { buy("Butter", 1, daysAgo: d) }
        for d in stride(from: 84, through: 2, by: -4) { buy("Toastbrot", 1, daysAgo: d) }
        for d in stride(from: 84, through: 2, by: -21) { buy("Kaffee", 1, daysAgo: d) }
        for d in stride(from: 80, through: 10, by: -35) { buy("Klopapier", 6, daysAgo: d) }
        for d in stride(from: 75, through: 15, by: -60) { buy("Waschmittel", 1, daysAgo: d) }
        for d in stride(from: 85, through: 25, by: -30) { buy("Nudeln", 3, daysAgo: d) }
        for d in stride(from: 84, through: 2, by: -6) { buy("Äpfel", 5, daysAgo: d) }
        for d in stride(from: 80, through: 8, by: -12) { buy("Käse", 1, daysAgo: d) }
        buy("Joghurt", 2, daysAgo: 6)
        buy("Joghurt", 2, daysAgo: 3)
        buy("Aufschnitt", 1, daysAgo: 8)

        // Passender aktueller Bestand – Milch fast leer, damit gleich etwas knapp wird.
        stock("Milch", 1, bestInDays: 4)
        stock("Eier", 1)
        stock("Butter", 1, bestInDays: 10)
        stock("Toastbrot", 1)
        stock("Kaffee", 1)
        stock("Klopapier", 6)
        stock("Waschmittel", 1)
        stock("Nudeln", 3)
        stock("Äpfel", 3)
        stock("Käse", 1, bestInDays: 12)
        stock("Joghurt", 1, bestInDays: 1)        // läuft morgen ab
        stock("Quark", 2, bestInDays: 3)
        stock("Aufschnitt", 1, bestInDays: 2)     // läuft übermorgen ab
        stock("TK-Pizza", 4, zoneOverride: .freezer)

        // Demo-Einkaufszettel, damit die Liste beim ersten Start nicht leer wirkt.
        for (name, amount) in [("Müllbeutel", 1.0), ("Küchenrolle", 2.0), ("Duschgel", 1.0)] {
            guard let it = item(name) else { continue }
            context.insert(ShoppingEntry(item: it, amount: amount, unit: it.defaultUnit, isDemoData: true))
            inserted = true
        }

        guard inserted else { return false }
        return context.fhSave()
    }

    /// Enthält der Datenspeicher noch Demodaten (Käufe, Vorrat oder Einkaufszettel)?
    /// Steuert den Demodaten-Button im „Mehr“-Tab.
    static func hasDemoData(context: ModelContext) -> Bool {
        let purchases = (try? context.fetch(FetchDescriptor<PurchaseRecord>())) ?? []
        if purchases.contains(where: { $0.isDemoData == true }) { return true }
        let inventory = (try? context.fetch(FetchDescriptor<InventoryEntry>())) ?? []
        if inventory.contains(where: { $0.isDemoData == true }) { return true }
        let shopping = (try? context.fetch(FetchDescriptor<ShoppingEntry>())) ?? []
        return shopping.contains(where: { $0.isDemoData == true })
    }

    /// Entfernt Demo-Käufe, Demo-Vorrat und Demo-Einkaufszettel wieder
    /// (z. B. nach dem Ausprobieren beim Onboarding). Der Artikel-Katalog bleibt erhalten.
    static func removeDemoData(context: ModelContext) {
        for record in (try? context.fetch(FetchDescriptor<PurchaseRecord>())) ?? [] where record.isDemoData == true {
            context.delete(record)
        }
        for entry in (try? context.fetch(FetchDescriptor<InventoryEntry>())) ?? [] where entry.isDemoData == true {
            context.delete(entry)
        }
        for entry in (try? context.fetch(FetchDescriptor<ShoppingEntry>())) ?? [] where entry.isDemoData == true {
            context.delete(entry)
        }
        context.fhSave()
    }

    // MARK: - Artikelkatalog

    private struct SeedItem {
        let name: String
        let aliases: [String]
        let unit: String
        let zone: Zone
        let symbol: String
        let staple: Bool
    }

    private static let catalog: [SeedItem] = [
        // Kühlschrank
        SeedItem(name: "Milch", aliases: ["h-milch", "vollmilch", "light-milch"], unit: "Flasche", zone: .fridge, symbol: "cup.and.saucer.fill", staple: true),
        SeedItem(name: "Eier", aliases: ["eier", "10er ei"], unit: "Packung", zone: .fridge, symbol: "capsule.fill", staple: true),
        SeedItem(name: "Butter", aliases: ["schlag Butter", "Rahmbutter"], unit: "Stück", zone: .fridge, symbol: "cube.fill", staple: true),
        SeedItem(name: "Margarine", aliases: ["Alsan"], unit: "Stück", zone: .fridge, symbol: "cube.fill", staple: false),
        SeedItem(name: "Joghurt", aliases: ["Skyr", "Naturjoghurt"], unit: "Stück", zone: .fridge, symbol: "takeoutbag.and.cup.and.straw.fill", staple: false),
        SeedItem(name: "Quark", aliases: ["magerquark"], unit: "Stück", zone: .fridge, symbol: "takeoutbag.and.cup.and.straw.fill", staple: false),
        SeedItem(name: "Schlagsahne", aliases: ["sahne", "kochsahne"], unit: "Becher", zone: .fridge, symbol: "cup.and.saucer.fill", staple: false),
        SeedItem(name: "Käse", aliases: ["gouda", "emmentaler", "goudakäse"], unit: "Packung", zone: .fridge, symbol: "triangle.fill", staple: true),
        SeedItem(name: "Aufschnitt", aliases: ["schnittwurst", "wurst"], unit: "Packung", zone: .fridge, symbol: "fork.knife", staple: false),

        // Gefrierfach
        SeedItem(name: "TK-Pizza", aliases: ["pizza", "tiefkühlpizza"], unit: "Stück", zone: .freezer, symbol: "flame", staple: false),
        SeedItem(name: "Speiseeis", aliases: ["eis", "eiscreme"], unit: "Packung", zone: .freezer, symbol: "snowflake", staple: false),
        SeedItem(name: "TK-Erbsen", aliases: ["erbsen"], unit: "Beutel", zone: .freezer, symbol: "snowflake", staple: false),
        SeedItem(name: "TK-Gemüse", aliases: ["tiefkühlgemüse", "gemüsemischung"], unit: "Beutel", zone: .freezer, symbol: "snowflake", staple: false),
        SeedItem(name: "TK-Beeren", aliases: ["beeren", "sammelobst"], unit: "Beutel", zone: .freezer, symbol: "snowflake", staple: false),

        // Speisekammer
        SeedItem(name: "Nudeln", aliases: ["pasta", "spaghetti", "penne"], unit: "Packung", zone: .pantry, symbol: "fork.knife", staple: true),
        SeedItem(name: "Reis", aliases: ["basmatireis", "rundkornreis"], unit: "Packung", zone: .pantry, symbol: "cylinder.fill", staple: true),
        SeedItem(name: "Mehl", aliases: ["weizenmehl", "type 405"], unit: "kg", zone: .pantry, symbol: "bag.fill", staple: true),
        SeedItem(name: "Zucker", aliases: ["weißzucker", "brauner zucker"], unit: "kg", zone: .pantry, symbol: "bag.fill", staple: false),
        SeedItem(name: "Haferflocken", aliases: ["kernige haferflocken", "müsli"], unit: "Beutel", zone: .pantry, symbol: "bag.fill", staple: false),
        SeedItem(name: "Kaffee", aliases: ["kaffeebohnen", "kaffee-pads", "pucks"], unit: "Packung", zone: .pantry, symbol: "mug.fill", staple: true),
        SeedItem(name: "Tee", aliases: ["teebeutel"], unit: "Packung", zone: .pantry, symbol: "mug.fill", staple: false),
        SeedItem(name: "Speiseöl", aliases: ["öl", "sonnenblumenöl", "olivenöl"], unit: "Flasche", zone: .pantry, symbol: "drop.fill", staple: false),
        SeedItem(name: "Dosentomaten", aliases: ["tomaten", "passata", "geschälte tomaten"], unit: "Dose", zone: .pantry, symbol: "cylinder.fill", staple: false),
        SeedItem(name: "Tomatensoße", aliases: ["pasta sauce", "soße", "neapolitana"], unit: "Glas", zone: .pantry, symbol: "cylinder.fill", staple: false),
        SeedItem(name: "Thunfisch", aliases: ["thunfisch in dose"], unit: "Dose", zone: .pantry, symbol: "fish.fill", staple: false),
        SeedItem(name: "Toastbrot", aliases: ["toast", "mischbrot"], unit: "Packung", zone: .pantry, symbol: "square.fill", staple: true),
        SeedItem(name: "Äpfel", aliases: ["apfel"], unit: "kg", zone: .pantry, symbol: "apple.logo", staple: true),
        SeedItem(name: "Bananen", aliases: ["banane"], unit: "Bund", zone: .pantry, symbol: "leaf.fill", staple: true),
        SeedItem(name: "Kartoffeln", aliases: ["kartoffel", "festkochend"], unit: "kg", zone: .pantry, symbol: "circle.grid.2x2.fill", staple: true),
        SeedItem(name: "Zwiebeln", aliases: ["zwiebel"], unit: "kg", zone: .pantry, symbol: "leaf.fill", staple: false),
        SeedItem(name: "Möhren", aliases: ["karotten", "möhre"], unit: "Bund", zone: .pantry, symbol: "carrot.fill", staple: false),

        // Haushalt & Bad
        SeedItem(name: "Waschmittel", aliases: ["vollwaschmittel", "feinwaschmittel"], unit: "Packung", zone: .household, symbol: "washer.fill", staple: true),
        SeedItem(name: "Spülmaschinen-Tabs", aliases: ["tabs", "spüli", "geschirrspülmittel"], unit: "Packung", zone: .household, symbol: "dishwasher.fill", staple: false),
        SeedItem(name: "Klopapier", aliases: ["toilettenpapier"], unit: "Rolle", zone: .household, symbol: "scroll.fill", staple: true),
        SeedItem(name: "Küchenrolle", aliases: ["küchenpapier", "wischtücher"], unit: "Rolle", zone: .household, symbol: "scroll.fill", staple: false),
        SeedItem(name: "Handseife", aliases: ["seife", "flüssigseife"], unit: "Flasche", zone: .household, symbol: "bubbles.and.sparkles.fill", staple: false),
        SeedItem(name: "Duschgel", aliases: ["duschbad", "brause"], unit: "Flasche", zone: .household, symbol: "shower.fill", staple: false),
        SeedItem(name: "Shampoo", aliases: ["haarshampoo"], unit: "Flasche", zone: .household, symbol: "shower.fill", staple: false),
        SeedItem(name: "Zahncreme", aliases: ["zahnpasta"], unit: "Stück", zone: .household, symbol: "pills.fill", staple: false),
        SeedItem(name: "Müllbeutel", aliases: ["müllsäcke"], unit: "Rolle", zone: .household, symbol: "trash.fill", staple: false),
    ]
}
