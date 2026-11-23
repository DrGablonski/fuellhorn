# Füllhorn – Architektur & Arbeitsverträge

> **Status: Fertig (Solo-Ausbau).** Die parallele Team-Arbeitsweise ist
> beendet; Build/Tests/git sind wieder frei nutzbar. Für die App-Nutzung
> siehe [README.md](README.md).
>
> Hinweis Testausführung: `swift test` läuft auf macOS (deshalb
> `PlatformCompat.swift`). In XCTest-Hosts muss der `ModelContainer`
> am Leben erhalten werden (in einem Property), sonst crasht SwiftData
> beim nächsten Context-Zugriff mit EXC_BREAKPOINT.

iOS-App (SwiftUI, SwiftData, iOS 17+, Swift 5-Language-Mode) für Einkaufsliste **und** Vorratsverwaltung mit schlauen Vorschlägen. UI-Sprache: **Deutsch**. Keine externen Abhängigkeiten.

## Build & Paket

- SwiftPM-Paket: `FuellhornKit` (Bibliothek: alles außer App-Entry) + `FuellhornApp` (Executable, nur `Sources/FuellhornApp/`) + `FuellhornKitTests`.
- **Neue Dateien einfach ins richtige Verzeichnis legen** – Package.swift einsammelt automatisch, nichts registrieren.
- ⚠️ **Kein `xcodebuild`, kein `swift build`, kein `git` ausführen** (parallele Teams, geteiltes DerivedData/Index).
- Syntax-/Typ-Check der Kit (parallel sicher):
  ```bash
  cd /Users/gho/Einkaufliste-App
  xcrun -sdk iphonesimulator swiftc -typecheck -swift-version 5 \
    -target arm64-apple-ios17.0-simulator \
    $(find Sources/FuellhornKit -name '*.swift')
  ```
  Fehler in Dateien, die NICHT dir gehören (andere Teams schreiben gerade dran) ignorieren; deine eigenen Dateien müssen fehlerfrei sein.

## Datei-Besitz (heilig!)

| Bereich | Pfad | Besitzer |
|---|---|---|
| Modelle | `Sources/FuellhornKit/Models/**` | Grundgerüst (unveränderlich) |
| Core (Store, Tokens, QuickAdd, Suggestion, UIComponents, Formatting) | `Sources/FuellhornKit/Core/**` | Grundgerüst (unveränderlich) |
| Logik | `Sources/FuellhornKit/Logic/**` | **Agent A** |
| Vorrat-UI | `Sources/FuellhornKit/Features/Inventory/**` | **Agent B** |
| Listen-UI | `Sources/FuellhornKit/Features/ShoppingList/**` | **Agent C** |
| Vorschläge/Statistik/Einstellungen/Onboarding | `Sources/FuellhornKit/Features/{Suggestions,Stats,Settings,More,Onboarding}/**` | **Agent D** |
| App-Entry, RootView, MainTabView, Shell | `Sources/FuellhornApp/**`, `Sources/FuellhornKit/Shell/**` | Grundgerüst |
| Tests | `Tests/**` | **Agent A** |

Änderungswunsch an fremdem Code? Nicht ändern – am Ende des Reports begründet melden.

## Stabile APIs (bereits implementiert, einfach benutzen)

- **Modelle** (`Models/Models.swift`): `Item`, `InventoryEntry`, `ShoppingEntry`, `PurchaseRecord`, `Zone` (fridge/freezer/pantry/household, `displayName`/`symbol`/`emoji`), `FuellhornSchema.models`.
- **Schreiboperationen** (`Core/Store.swift`) – NUR so wird geschrieben:
  - `Catalog.findOrCreateItem(named:unit:zone:symbol:isStaple:context:)` / `Catalog.autocomplete(_:context:limit:)`
  - `Stock.add(...)` / `Stock.setAmount(_:amount:context:)` / `Stock.consume(_:amount:context:)` / `Stock.remove(_:context:)`
  - `ListOps.add(...)` / `ListOps.setBought(_:_:context:)` / `ListOps.stockIn(_:to:context:)` / `ListOps.remove(_:context:)`
  - `ZoneManager.shared` → `visibleZones`, `isVisible(_:)`, `toggle(_:)`
- **Design** (`Core/DesignTokens.swift`): `FH.zoneColor(_:)`, `FH.accent/.danger/.warning`, `FH.pad/.padSM/.padXS`, `.fhCard()`-Modifier.
- **Text/Formate** (`Core/Formatting.swift`): `FHDate.bestBeforeString(_:)` ("läuft morgen ab" …), `FHDate.daysUntil(_:)`, `FHDate.sinceString(_:)`, `FHDate.shortDate(_:)`, `FHAmount.string(_:)`, `UnitPresets.all`.
- **Komponenten** (`Core/UIComponents.swift`): `EmptyStateView(symbol:title:subtitle:)`, `ZoneBadge(zone:showName:)`, `AmountStepper(amount:unit:step:range:)`.
- **Schnell-Add-Blatt** (`Core/QuickAddItemSheet.swift`): `QuickAddItemSheet(destination: .inventory(zone: nil))` bzw. `.shoppingList`.
- **Vorschläge** (`Core/Suggestion.swift`): `Suggestion`, `SuggestionKind`, `protocol SuggestionProviding`; Engine-Aufruf: `DefaultSuggestionEngine().suggestions(context:)`.

## Design-Leitplanken (für alle UI-Teams)

- Zielgruppe: liebevoll für die Mutter gebaut → **groß, klar, wenig Text, große Touch-Ziele**, alles selbsterklärend; Dynamic Type beachten (kein fixes `.font()` ohne Grund, Layouts skalieren).
- Natives iOS-Gefühl: `List`/`Form` in grouped-Stil, NavigationStack, standardmäßige Swipe-Aktionen & Context Menus, SF Symbols.
- Farbcodierung über Zonen (`FH.zoneColor`), Sparsamkeit sonst; Leerzustände immer mit `EmptyStateView` undHandlungs-Aufforderung.
- Alle Nutzer sichtbaren Texte auf Deutsch, korrekte Groß-/Kleinschreibung, "Du"-Ansprache nicht nötig (sachlich-freundlich).
- Helper-Views/Dateinamen mit Feature-Präfix benennen (`Inv…`, `List…`, `Sug…`, `More…`, `Stat…`), um Kollisionen zu vermeiden. Öffentlich sichtbare Typ-Namen stehen in den Team-Aufträgen und sind gesetzt.
- Kein UIKit, keine Fremdpakete, keine `fatalError` zur Laufzeit, keine `try!` (außer Tests).

## Git

Grundgerüst-Team committet. Agenten führen **keine** git-Kommandos aus.
