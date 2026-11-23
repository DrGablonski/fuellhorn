# Füllhorn – Architektur

> Stand: **Solo-Projekt.** Die frühere parallele Agenten-Arbeitsweise
> (Datei-Besitz „heilig“, kein git, geteiltes DerivedData) ist seit der
> Fertigstellung ausgedient. Build, Tests und git sind frei nutzbar.
> Zur App-Nutzung siehe [README.md](README.md).

iOS-App (SwiftUI, SwiftData, iOS 17+, Swift 5-Language-Mode) für Einkaufsliste
**und** Vorratsverwaltung mit Vorschlags-Engine. UI-Sprache: **Deutsch**.
Keine externen Abhängigkeiten.

## Build & Paket

- SwiftPM-Paket: `FuellhornKit` (Bibliothek: alles außer App-Entry) +
  `FuellhornApp` (Executable, nur `Sources/FuellhornApp/`) + `FuellhornKitTests`.
- **Neue Dateien einfach ins richtige Verzeichnis legen** – Package.swift
  sammelt sie automatisch ein, nichts registrieren.
- Xcode-Projekt: `xcodegen generate` erzeugt `Fuellhorn.xcodeproj` aus
  `project.yml`. Das generierte Projekt liegt **nicht** im Git –
  `project.yml` ist die einzige Quelle.
- Tests: `swift test` (läuft auf macOS, 26 logikbasierte Tests).
- iOS-Typcheck ohne Xcode-Öffnen:
  ```bash
  xcrun -sdk iphonesimulator swiftc -typecheck -swift-version 5 \
    -target arm64-apple-ios17.0-simulator \
    $(find Sources/FuellhornKit -name '*.swift')
  ```

### SwiftData-Host-Falle (Tests)

In XCTest-Hosts muss der `ModelContainer` in einem Property festgehalten
werden (in einem `containers`-Array genügt), sonst crasht SwiftData beim
nächsten Context-Zugriff mit `EXC_BREAKPOINT`. Alle Testklassen machen das
über ihren `makeContext()`-Helfer.

## Stabile APIs (bereits implementiert, einfach benutzen)

- **Modelle** (`Models/Models.swift`): `Item`, `InventoryEntry`,
  `ShoppingEntry`, `PurchaseRecord`, `Zone`
  (fridge/freezer/pantry/household, `displayName`/`symbol`/`emoji`),
  `FuellhornSchema.models`. `InventoryEntry`, `ShoppingEntry` und
  `PurchaseRecord` tragen `isDemoData` (Demodaten-Markierung, Default `false`).
- **Schreiboperationen** (`Core/Store.swift`) – NUR so wird geschrieben:
  - `Catalog.findOrCreateItem(named:unit:zone:symbol:isStaple:context:)` / `Catalog.autocomplete(_:context:limit:)`
  - `Stock.add(...)` / `Stock.setAmount(_:amount:context:)` / `Stock.consume(_:amount:context:)` / `Stock.remove(_:context:)`
  - `ListOps.add(...)` / `ListOps.setBought(_:_:context:)` / `ListOps.stockIn(_:to:context:)` / `ListOps.remove(_:context:)`
  - `ZoneManager.shared` → `visibleZones`, `isVisible(_:)`, `toggle(_:)`
- **Demodaten** (`Logic/SeedData.swift`): `addDemoData`, `hasDemoData`,
  `removeDemoData` (entfernt nur markierte Demo-Einträge, Katalog bleibt).

## Konventionen

- **Schreiben:** Saves laufen ausschließlich über `context.fhSave()`
  (Core/Store.swift). Das protokolliert Fehlschläge via `os.Logger`
  (`de.gho.Fuellhorn/Store`) – `try? context.save()` ist tabu, es hat
  Datenverlust lautlos gemacht. Lesende Fetches dürfen `try?` bleiben
  (leeres Ergebnis ist ein legitimer Zustand).
- **Engine nicht im `body`:** Vorschläge (`DefaultSuggestionEngine`) und
  Statistik (`ItemStatsEngine`) niemals direkt im View-`body` berechnen –
  Ergebnis in `@State` cachen und bei `.task` (erstmalig) plus
  `ModelContext.didSave`-Notification neu berechnen
  (Muster: `SuggestionsView`, `StatsView`).
- **QA-Hooks** (Launch-Arguments `-fhRunDemo`, `-fhStartTab`,
  `-fhOnboardPage`) sind hinter `#if DEBUG` versteckt; das Release-/
  TestFlight-Binary kennt sie nicht.
- **Schema erweitern:** neue Eigenschaften an `@Model`-Klassen immer mit
  Default-Wert – dann migriert SwiftData leichtgewichtig automatisch.
- **Plattformkompatibilität** (`Core/PlatformCompat.swift`): Der macOS-Zweig
  dient **nur** dem Unit-Test-Host, es ist kein macOS-Port. Einige Helfer
  sind dort bewusst No-ops (`fhTitleMode`, `fhPageStyle`).

## Module

| Bereich | Pfad | Inhalt |
|---|---|---|
| Modelle | `Sources/FuellhornKit/Models/` | SwiftData-@Model-Klassen + `FuellhornSchema` |
| Core | `Sources/FuellhornKit/Core/` | `Store` (fhSave, Schreib-APIs, ZoneManager), DesignTokens (`FH`), QuickAdd, Suggestion-Typ, UIComponents, Formatting, PlatformCompat |
| Logik | `Sources/FuellhornKit/Logic/` | `SuggestionEngine` (Intervall-Prognose, `runningOutAlertThreshold`), `ItemStats`, `SeedData` |
| Features | `Sources/FuellhornKit/Features/` | Inventory, ShoppingList, Suggestions, Stats, Settings, More, Onboarding |
| Shell | `Sources/FuellhornKit/Shell/` | `FuellhornStore` (Container-Fabrik), `RootView`, `MainTabView` |
| App-Entry | `Sources/FuellhornApp/` | `@main`-App, nur Weiterleitung ans Kit |
| Tests | `Tests/FuellhornKitTests/` | 26 Unit-Tests (Engine, Statistik, Seed-/Demodaten) |
