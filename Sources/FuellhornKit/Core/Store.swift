import Foundation
import os
import SwiftUI
import SwiftData

/// Zentrale Schreib-Operationen. Alle Features nutzen NUR diese Funktionen,
/// damit Vorrat, Liste und Kaufhistorie konsistent bleiben.
/// ⚠️ Stabile API – Signaturen nicht ändern, nur erweitern.

/// Protokoll für fehlgeschlagene Schreibzugriffe (Datenverlust soll sichtbar bleiben).
let fhStoreLog = Logger(subsystem: "de.gho.Fuellhorn", category: "Store")

/// Sammelt Fehler, die der Nutzer sehen soll (z. B. fehlgeschlagenes Speichern).
/// `RootView` zeigt `message` als Alert an.
@MainActor
final class FHErrorCenter: ObservableObject {
    /// `nonisolated`, damit auch Property-Initialisierer von Views (nicht
    /// MainActor-isoliert) und Nicht-MainActor-Code die Instanz greifen können.
    /// Die Klasse ist als MainActor-Klasse implizit `Sendable`.
    nonisolated static let shared = FHErrorCenter()

    @Published var message: String?

    nonisolated init() {}

    func report(_ msg: String) {
        message = msg
    }

    /// Von beliebigem Thread aus melden: auf dem Main-Thread sofort, sonst asynchron.
    nonisolated static func reportFromAnyContext(_ msg: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { FHErrorCenter.shared.report(msg) }
        } else {
            Task { @MainActor in FHErrorCenter.shared.report(msg) }
        }
    }
}

extension ModelContext {
    /// Speichert und protokolliert Fehlschläge, statt sie zu verschlucken.
    /// Bei Fehler: Änderungen verwerfen (`rollback()`), Nutzer informieren, `false` zurückgeben.
    /// Verbot: `try? context.save()` – das hat Datenverlust lautlos gemacht.
    @discardableResult
    func fhSave() -> Bool {
        do {
            try save()
            return true
        } catch {
            fhStoreLog.error("Speichern fehlgeschlagen: \(error, privacy: .public)")
            rollback()
            FHErrorCenter.reportFromAnyContext(
                "Speichern fehlgeschlagen – die letzte Änderung wurde nicht übernommen. Bitte versuche es noch einmal."
            )
            return false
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
        saveImmediately: Bool = true,
        context: ModelContext
    ) -> Item {
        // Ersatzname VOR der Suche einsetzen: sonst würde ein leerer Name nichts finden,
        // ein neues „Neuer Artikel“ anlegen und wegen `@Attribute(.unique)` einen
        // bestehenden gleichnamigen Artikel überschreiben (Upsert).
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "Neuer Artikel" : trimmed
        let all: [Item]
        do { all = try context.fetch(FetchDescriptor<Item>()) } catch { all = [] }
        if let found = all.first(where: { item in
            matchesExactly(item, query: name)
        }) {
            return found
        }
        let item = Item(
            name: name,
            defaultUnit: unit ?? "Stück",
            preferredZone: zone ?? .pantry,
            systemSymbol: symbol ?? defaultSymbol(for: name),
            isStaple: isStaple
        )
        context.insert(item)
        // Bei der Schnelleingabe übernimmt der erste Eintrag den gemeinsamen Save.
        if saveImmediately { context.fhSave() }
        return item
    }

    static func matchesExactly(_ item: Item, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return item.name.lowercased() == q || item.aliases.contains { $0.lowercased() == q }
    }

    /// Exakte Namen und Aliase bleiben auch bei begrenzter Trefferzahl sichtbar.
    static func autocomplete(_ query: String, context: ModelContext, limit: Int = 8) -> [Item] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard q.count >= 1 else { return [] }
        let all: [Item]
        do { all = try context.fetch(FetchDescriptor<Item>()) } catch { return [] }
        let sorted = all.filter { item in
            item.name.lowercased().contains(q) || item.aliases.contains { $0.lowercased().contains(q) }
        }.sorted {
            let lhs = matchesExactly($0, query: q)
            let rhs = matchesExactly($1, query: q)
            if lhs != rhs { return lhs }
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
    /// Erhöht den Bestand. Fasst nur mit einem passenden Eintrag zusammen
    /// (siehe `canMerge`), sonst entsteht ein neuer Eintrag.
    /// - `amount <= 0` → `nil`, es passiert nichts.
    /// - `recordPurchase: true` → zusätzlich ein `PurchaseRecord` (z. B. QuickAdd direkt in den Vorrat).
    /// - Genau ein Save am Ende; schlägt er fehl, wird `nil` geliefert.
    @discardableResult
    static func add(
        item: Item,
        amount: Double,
        unit: String,
        zone: Zone,
        bestBefore: Date? = nil,
        recordPurchase: Bool = false,
        context: ModelContext
    ) -> InventoryEntry? {
        guard let entry = addWithoutSaving(
            item: item,
            amount: amount,
            unit: unit,
            zone: zone,
            bestBefore: bestBefore,
            recordPurchase: recordPurchase,
            context: context
        ) else { return nil }
        return context.fhSave() ? entry : nil
    }

    /// Wie `add`, aber OHNE Save – für zusammengesetzte Operationen (z. B. `ListOps.stockIn`),
    /// die am Ende genau einmal speichern.
    @discardableResult
    static func addWithoutSaving(
        item: Item,
        amount: Double,
        unit: String,
        zone: Zone,
        bestBefore: Date? = nil,
        recordPurchase: Bool = false,
        context: ModelContext
    ) -> InventoryEntry? {
        guard amount > 0 else { return nil }

        // Bewusst KEIN #Predicate auf dem Enum `zone` (kann unter iOS 17 scheitern):
        // alles laden und im Speicher filtern. Bestände sind klein.
        let all: [InventoryEntry] = (try? context.fetch(FetchDescriptor<InventoryEntry>())) ?? []
        let today = Calendar.current.startOfDay(for: .now)
        let candidates = all.filter { candidate in
            canMerge(candidate, item: item, unit: unit, zone: zone,
                     bestBefore: bestBefore, allowNilIntoFresh: true, today: today)
        }
        // Bevorzugt den Eintrag ohne MHD, danach den ältesten.
        let target: InventoryEntry? = candidates.first(where: { $0.bestBefore == nil })
            ?? candidates.min(by: { $0.createdAt < $1.createdAt })

        let result: InventoryEntry
        if let target {
            target.amount += amount
            target.updatedAt = .now
            if let bestBefore { target.bestBefore = bestBefore }
            result = target
        } else {
            let entry = InventoryEntry(item: item, amount: amount, unit: unit, zone: zone, bestBefore: bestBefore)
            context.insert(entry)
            result = entry
        }
        if recordPurchase {
            context.insert(PurchaseRecord(item: item, amount: amount, unit: unit, zone: zone))
        }
        return result
    }

    /// Bearbeiten-Blatt: setzt alle Werte eines Eintrags.
    /// - `amount <= 0` → Eintrag wird gelöscht.
    /// - Passt danach ein ANDERER Eintrag (gleicher Artikel/Einheit/Zone, kein Demo-Eintrag,
    ///   MHD gleicher Tag bzw. beide ohne MHD), wird die Menge dorthin addiert und `entry` gelöscht.
    /// Genau ein Save. Liefert den Eintrag, der die Menge nun trägt (oder `nil`).
    @discardableResult
    static func update(
        _ entry: InventoryEntry,
        amount: Double,
        unit: String,
        zone: Zone,
        bestBefore: Date?,
        context: ModelContext
    ) -> InventoryEntry? {
        if amount <= 0 {
            context.delete(entry)
            context.fhSave()
            return nil
        }
        entry.amount = amount
        entry.unit = unit
        entry.zone = zone
        entry.bestBefore = bestBefore
        entry.updatedAt = .now

        var result = entry
        if entry.isDemoData != true, let item = entry.item {
            let all: [InventoryEntry] = (try? context.fetch(FetchDescriptor<InventoryEntry>())) ?? []
            let today = Calendar.current.startOfDay(for: .now)
            if let other = all.first(where: { candidate in
                candidate !== entry
                    && canMerge(candidate, item: item, unit: unit, zone: zone,
                                bestBefore: bestBefore, allowNilIntoFresh: false, today: today)
            }) {
                other.amount += amount
                other.updatedAt = .now
                context.delete(entry)
                result = other
            }
        }
        return context.fhSave() ? result : nil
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

    /// Darf neue Menge in `candidate` einfließen?
    /// Gleicher Artikel (`===`), gleiche Einheit, gleiche Zone, kein Demo-Eintrag und MHD-kompatibel:
    /// - neues MHD gesetzt → Kandidat muss ein MHD am selben Kalendertag haben;
    /// - neues MHD nil → Kandidat ohne MHD, oder (nur bei `allowNilIntoFresh`) mit noch nicht
    ///   abgelaufenem MHD (>= Tagesbeginn heute). So erbt ein frischer Einkauf nie ein abgelaufenes MHD.
    static func canMerge(
        _ candidate: InventoryEntry,
        item: Item,
        unit: String,
        zone: Zone,
        bestBefore: Date?,
        allowNilIntoFresh: Bool,
        today: Date
    ) -> Bool {
        guard candidate.item === item,
              candidate.unit == unit,
              candidate.zone == zone,
              candidate.isDemoData != true
        else { return false }
        if let bestBefore {
            guard let existing = candidate.bestBefore else { return false }
            return Calendar.current.isDate(existing, inSameDayAs: bestBefore)
        }
        guard let existing = candidate.bestBefore else { return true }
        return allowNilIntoFresh && existing >= today
    }
}

// MARK: - Einkaufsliste

enum ListOps {
    /// Setzt auf die Einkaufsliste; fasst nur mit offenen (ungekauften) Nicht-Demo-Einträgen
    /// desselben Artikels und derselben Einheit zusammen.
    /// `amount <= 0` → `nil`, es passiert nichts. Schlägt der Save fehl → `nil`.
    @discardableResult
    static func add(
        item: Item,
        amount: Double,
        unit: String,
        context: ModelContext
    ) -> ShoppingEntry? {
        guard amount > 0 else { return nil }
        let open: [ShoppingEntry] = (try? context.fetch(
            FetchDescriptor<ShoppingEntry>(predicate: #Predicate { !$0.isBought })
        )) ?? []
        if let existing = open.first(where: {
            $0.item === item && $0.unit == unit && $0.isDemoData != true
        }) {
            existing.amount += amount
            return context.fhSave() ? existing : nil
        }
        let entry = ShoppingEntry(item: item, amount: amount, unit: unit)
        context.insert(entry)
        return context.fhSave() ? entry : nil
    }

    static func setBought(_ entry: ShoppingEntry, _ bought: Bool, context: ModelContext) {
        entry.isBought = bought
        context.fhSave()
    }

    /// "In den Vorrat": Artikel wandert mit Menge und Einheit in den Vorrat
    /// und wird in der Kaufhistorie vermerkt; der Listeneintrag verschwindet.
    /// Atomar: genau EIN Save. Zielzone = `zone` oder die (sichtbare) Lieblingszone des Artikels.
    /// Menge <= 0 oder Eintrag ohne Artikel → Listeneintrag wird nur gelöscht.
    static func stockIn(_ entry: ShoppingEntry, to zone: Zone? = nil, context: ModelContext) {
        if let item = entry.item, entry.amount > 0 {
            let targetZone = zone ?? ZoneManager.shared.resolve(item.preferredZone)
            Stock.addWithoutSaving(
                item: item,
                amount: entry.amount,
                unit: entry.unit,
                zone: targetZone,
                recordPurchase: true,
                context: context
            )
        }
        context.delete(entry)
        context.fhSave()
    }

    static func remove(_ entry: ShoppingEntry, context: ModelContext) {
        removeAll([entry], context: context)
    }

    /// Die ganze Auswahl gemeinsam speichern, damit bei Fehlern keine Teillöschung bleibt.
    static func removeAll(_ entries: [ShoppingEntry], context: ModelContext) {
        for entry in entries { context.delete(entry) }
        context.fhSave()
    }
}

// MARK: - Zonen ein-/ausblenden (Einstellungen)

/// Welche Zonen der Nutzer sichtbar hat. Single Source of Truth für alle Features.
/// Persistiert in UserDefaults (Key „fhHiddenZonesRaw“, kommagetrennte Rohwerte).
final class ZoneManager: ObservableObject {
    static let shared = ZoneManager()

    private static let defaultsKey = "fhHiddenZonesRaw"
    private let defaults: UserDefaults

    @Published private(set) var hiddenRaw: String {
        didSet { defaults.set(hiddenRaw, forKey: Self.defaultsKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hiddenRaw = defaults.string(forKey: Self.defaultsKey) ?? ""
    }

    private var hiddenSet: [String] {
        hiddenRaw.split(separator: ",").map(String.init)
    }

    var visibleZones: [Zone] { Zone.allCases.filter { isVisible($0) } }

    func isVisible(_ zone: Zone) -> Bool {
        hiddenSet.contains(zone.rawValue) == false
    }

    func toggle(_ zone: Zone) {
        var hidden = hiddenSet
        if let idx = hidden.firstIndex(of: zone.rawValue) {
            hidden.remove(at: idx)
        } else {
            hidden.append(zone.rawValue)
        }
        hiddenRaw = hidden.joined(separator: ",")
    }

    /// Liefert `zone`, wenn sichtbar, sonst die erste sichtbare Zone, sonst `zone`.
    func resolve(_ zone: Zone) -> Zone {
        if isVisible(zone) { return zone }
        return visibleZones.first ?? zone
    }

    /// Blendet alle Zonen wieder ein.
    func reset() {
        hiddenRaw = ""
    }
}
