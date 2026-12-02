import Foundation
import SwiftData

// MARK: - Lagerzonen

/// Die vier (abschaltbaren) Lagerzonen der App.
/// Reihenfolge = Anzeigereihenfolge in der UI.
enum Zone: String, Codable, CaseIterable, Identifiable, Sendable {
    case fridge
    case freezer
    case pantry
    case household

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fridge: return "Kühlschrank"
        case .freezer: return "Gefrierfach"
        case .pantry: return "Speisekammer"
        case .household: return "Haushalt & Bad"
        }
    }

    /// SF Symbol für die Zone.
    var symbol: String {
        switch self {
        case .fridge: return "refrigerator.fill"
        case .freezer: return "snowflake"
        case .pantry: return "basket.fill"
        case .household: return "drop.fill"
        }
    }

    var emoji: String {
        switch self {
        case .fridge: return "🥛"
        case .freezer: return "🧊"
        case .pantry: return "🥫"
        case .household: return "🧴"
        }
    }
}

// MARK: - Modelle

/// Katalog-Artikel (z. B. "Milch"). Vorrats-, Listen- und Kauf-Einträge zeigen darauf.
@Model
final class Item {
    @Attribute(.unique) var name: String
    /// Weitere Namen, unter denen der Artikel bekannt ist (Autovervollständigung).
    var aliases: [String]
    var defaultUnit: String
    var preferredZone: Zone
    var systemSymbol: String
    /// Grundnahrungsmittel: wird vorgeschlagen, wenn gar nicht mehr im Haus.
    var isStaple: Bool
    /// Vom Nutzer abgewählt ("nicht mehr vorschlagen").
    var isMuted: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        name: String,
        aliases: [String] = [],
        defaultUnit: String = "Stück",
        preferredZone: Zone = .pantry,
        systemSymbol: String = "cart",
        isStaple: Bool = false,
        isMuted: Bool = false,
        createdAt: Date = .now
    ) {
        self.name = name
        self.aliases = aliases
        self.defaultUnit = defaultUnit
        self.preferredZone = preferredZone
        self.systemSymbol = systemSymbol
        self.isStaple = isStaple
        self.isMuted = isMuted
        self.createdAt = createdAt
        self.updatedAt = .now
    }
}

/// Konkreter Vorratsbestand eines Artikels in einer Zone.
@Model
final class InventoryEntry {
    var item: Item?
    var amount: Double
    var unit: String
    var zone: Zone
    var bestBefore: Date?
    var createdAt: Date
    var updatedAt: Date
    /// Nur Demo-Zwecke: Eintrag stammt aus „Demodaten laden“ und ist dort wieder löschbar.
    /// Optional als Spalte: Zeilen aus älteren App-Ständen sind in der Datenbank NULL;
    /// eine Pflicht-Spalte würde beim Migrieren bestehender Daten crashen.
    var isDemoData: Bool?

    init(
        item: Item?,
        amount: Double = 1,
        unit: String = "Stück",
        zone: Zone = .pantry,
        bestBefore: Date? = nil,
        createdAt: Date = .now,
        isDemoData: Bool = false
    ) {
        self.item = item
        self.amount = amount
        self.unit = unit
        self.zone = zone
        self.bestBefore = bestBefore
        self.createdAt = createdAt
        self.updatedAt = .now
        self.isDemoData = isDemoData
    }

    var displayName: String { item?.name ?? "Unbekannt" }
}

/// Ein Punkt auf der Einkaufsliste.
@Model
final class ShoppingEntry {
    var item: Item?
    var amount: Double
    var unit: String
    var addedAt: Date
    /// Abgehackt ("gekauft"), wartet noch darauf, ins Lager verschoben oder entfernt zu werden.
    var isBought: Bool
    /// Nur Demo-Zwecke: Eintrag stammt aus „Demodaten laden“ und ist dort wieder löschbar.
    /// Optional als Spalte (Migration älterer Datenbanken): NULL = kein Demo-Eintrag.
    var isDemoData: Bool?

    init(
        item: Item?,
        amount: Double = 1,
        unit: String = "Stück",
        addedAt: Date = .now,
        isBought: Bool = false,
        isDemoData: Bool = false
    ) {
        self.item = item
        self.amount = amount
        self.unit = unit
        self.addedAt = addedAt
        self.isBought = isBought
        self.isDemoData = isDemoData
    }

    var displayName: String { item?.name ?? "Unbekannt" }
    var zone: Zone { item?.preferredZone ?? .pantry }
}

/// Kaufhistorie – Grundlage für die Intervall-Prognose.
@Model
final class PurchaseRecord {
    var item: Item?
    var amount: Double
    var unit: String
    var zone: Zone
    var date: Date
    /// Nur Demo-Zwecke: Kauf stammt aus „Demodaten laden“ und ist dort wieder löschbar.
    /// Optional als Spalte (Migration älterer Datenbanken): NULL = kein Demo-Kauf.
    var isDemoData: Bool?

    init(
        item: Item?,
        amount: Double = 1,
        unit: String = "Stück",
        zone: Zone = .pantry,
        date: Date = .now,
        isDemoData: Bool = false
    ) {
        self.item = item
        self.amount = amount
        self.unit = unit
        self.zone = zone
        self.date = date
        self.isDemoData = isDemoData
    }
}

// MARK: - Schema & Versionierung
//
// ⚠️ REGELN FÜR SCHEMAÄNDERUNGEN – bei Verstoß gehen Nutzerdaten verloren:
// 1. Rohwerte von `Zone` (fridge/freezer/pantry/household) NIE ändern oder entfernen –
//    sie stehen so in der Datenbank. Neue Fälle nur anhängen.
// 2. Neue Properties an @Model-Klassen nur OPTIONAL oder mit Default-Wert direkt an
//    der Property-Deklaration (`var x: Bool = false`), nicht nur im init.
//    Dann migriert SwiftData leichtgewichtig.
// 3. Properties nicht umbenennen/entfernen/Typ ändern ohne neue Schemaversion.
// 4. Bei jeder Schemaänderung: `FuellhornSchemaV2` anlegen (Modelle dann als
//    Snapshots in V1 einfrieren, falls nötig) und im `FuellhornMigrationPlan`
//    eine `MigrationStage` (.lightweight oder .custom) von V1 nach V2 ergänzen.
// 5. Die Modellklassen bleiben auf Top-Level (nicht in das Enum verschieben) –
//    das würde die Typnamen und damit evtl. die Store-Entitäten ändern.

/// Version 1 des Schemas (Stand bei Einführung der Versionierung).
enum FuellhornSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [Item.self, InventoryEntry.self, ShoppingEntry.self, PurchaseRecord.self]
    }
}

/// Migrationsplan: neue Versionen hinten an `schemas` anhängen und je eine Stage ergänzen.
enum FuellhornMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [FuellhornSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// Das komplette (aktuelle) Schema – überall identisch verwenden.
enum FuellhornSchema {
    static var models: [any PersistentModel.Type] { FuellhornSchemaV1.models }
}
