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
- Tests: `swift test` (läuft auf macOS, 69 logikbasierte Tests) – die CI
  führt es vor dem iOS-Build aus. Xcode-Projekt-Erzeugung in der CI ist auf
  XcodeGen 2.42.0 gepinnt.
- E2E-UI-Tests: `Tests/FuellhornUITests` (XCUITest, Target `FuellhornUITests`
  nur in `project.yml`, **nicht** im SwiftPM-Paket). CI-Workflow
  `.github/workflows/e2e.yml` im iOS-Simulator; lokaler Compile-Check unter
  Linux per `scripts/xtool-check.sh`. Details im README unter „Tests“.
  Neue UI-Elemente, die ein Test anfasst, bekommen einen stabilen
  `accessibilityIdentifier` (`bereich.element[.Name]`, z. B. `inventory.add`,
  `shoppingList.toggle.Milch`) – Labels/Texte dürfen sich dann frei ändern.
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
  `FuellhornSchema.models` (Kurzform von `FuellhornSchemaV1.models`) sowie
  `FuellhornSchemaV1` + `FuellhornMigrationPlan` (Versionierung, s. u.).
  `InventoryEntry`, `ShoppingEntry` und `PurchaseRecord` tragen `isDemoData`
  als `Bool?` – NULL bedeutet „kein Demo“ (bewusst kein Default `false`,
  damit kommende Schemaänderungen leichtgewichtig migrieren).
- **Schreiboperationen** (`Core/Store.swift`) – NUR so wird geschrieben:
  - `Catalog.findOrCreateItem(named:unit:zone:symbol:isStaple:context:)` /
    `Catalog.autocomplete(_:context:limit:)` – der Ersatzname „Neuer Artikel“
    wird **vor** der Suche eingesetzt, sonst legt ein leerer Text einen
    neuen Artikel an und überschreibt per `@Attribute(.unique)` einen
    bestehenden.
  - `Stock.add(...)` → `InventoryEntry?` (`amount <= 0` → `nil`, Save-Fehler →
    `nil`; `recordPurchase: true` schreibt zusätzlich einen `PurchaseRecord` –
    so wird auch QuickAdd direkt in den Vorrat Teil der Kaufhistorie).
    Zusammengefasst wird nur bei passendem Kandidaten (`canMerge`: gleicher
    Artikel/Einheit/Zone, nie mit Demo-Einträgen, MHD-kompatibel – bevorzugt
    der Eintrag ohne MHD, sonst der älteste), sonst entsteht ein neuer
    Eintrag. `Stock.addWithoutSaving(...)` ist die Save-freie Variante für
    zusammengesetzte Operationen.
  - `Stock.update(_:amount:unit:zone:bestBefore:context:)` fürs
    Bearbeiten-Blatt (`amount <= 0` löscht den Eintrag; passt danach ein
    anderer Eintrag, wird die Menge dorthin geführt), dazu
    `Stock.setAmount(_:amount:context:)` / `Stock.consume(_:amount:context:)`
    / `Stock.remove(_:context:)`
  - `ListOps.add(...)` → `ShoppingEntry?` (fasst nur mit offenen,
    Nicht-Demo-Einträgen gleichen Artikels + Einheit zusammen),
    `ListOps.setBought(_:_:context:)` / `ListOps.remove(_:context:)` /
    `ListOps.stockIn(_:to:context:)` – atomar mit genau **einem** Save am
    Ende; Zielzone ist die angegebene Zone oder die (sichtbare)
    Lieblingszone via `ZoneManager.resolve`.
  - `ZoneManager.shared` → `visibleZones`, `isVisible(_:)`, `toggle(_:)`,
    `resolve(_:)` (ausgeblendete Zone → erste sichtbare Zone), `reset()`
    (alle wieder einblenden); ausgeblendete Zonen persistieren in
    UserDefaults (`fhHiddenZonesRaw`).
  - `FHErrorCenter.shared` → `report(_:)` / `reportFromAnyContext(_:)`:
    nutzersichtbare Fehler (z. B. fehlgeschlagenes Speichern) erscheinen als
    Alert in `RootView`.
- **Demodaten** (`Logic/SeedData.swift`): `addDemoData` (gibt `Bool` zurück),
  `hasDemoData`, `removeDemoData` (entfernt nur markierte Demo-Einträge,
  Katalog bleibt).

## Konventionen

- **Schreiben:** Saves laufen ausschließlich über `context.fhSave()`
  (Core/Store.swift). Es gibt `Bool` zurück: bei Erfolg `true`; bei Fehler
  werden die Änderungen per `rollback()` verworfen, der Fehlschlag via
  `os.Logger` protokolliert (`de.gho.Fuellhorn/Store`) und über
  `FHErrorCenter` als Alert in `RootView` sichtbar – `try? context.save()`
  ist tabu, es hat Datenverlust lautlos gemacht. Zusammengesetzte
  Operationen (z. B. `ListOps.stockIn`) nutzen `Stock.addWithoutSaving`
  und speichern am Ende genau einmal. Lesende Fetches dürfen `try?`
  bleiben (leeres Ergebnis ist ein legitimer Zustand).
- **Engine nicht im `body`:** Vorschläge (`DefaultSuggestionEngine`) und
  Statistik (`ItemStatsEngine`) niemals direkt im View-`body` berechnen –
  Ergebnis in `@State` cachen und bei `.task` (erstmalig) plus
  `ModelContext.didSave`-Notification neu berechnen
  (Muster: `SuggestionsView`, `StatsView`).
- **QA-Hooks** (Launch-Arguments `-fhRunDemo`, `-fhStartTab`,
  `-fhOnboardPage`, `-fhUITest`) sind hinter `#if DEBUG` versteckt; das
  Release-/TestFlight-Binary kennt sie nicht. `-fhUITest YES`
  (`Shell/UITestSupport.swift`) liefert in `makeContainer()` einen
  In-Memory-Container und löscht vorher die gespeicherten UserDefaults der App.
- **Schema versionieren** (`Models/Models.swift`): `FuellhornSchemaV1`
  (Version 1.0.0) + `FuellhornMigrationPlan`; `FuellhornSchema` zeigt auf V1.
  Regeln für künftige Änderungen – bei Verstoß gehen Nutzerdaten verloren:
  1. Rohwerte von `Zone` (fridge/freezer/pantry/household) NIE ändern oder
     entfernen, neue Fälle nur anhängen – sie stehen so in der Datenbank.
  2. Neue Properties an `@Model`-Klassen nur OPTIONAL oder mit Default
     direkt an der Deklaration (`var x: Bool = false`), nicht nur im `init` –
     dann migriert SwiftData leichtgewichtig.
  3. Properties nicht umbenennen/entfernen/Typ ändern ohne neue Schemaversion.
  4. Bei jeder Schemaänderung: `FuellhornSchemaV2` anlegen und im
     `FuellhornMigrationPlan` eine `MigrationStage` (`.lightweight` oder
     `.custom`) von V1 nach V2 ergänzen.
  5. Modellklassen auf Top-Level lassen (nicht ins Enum verschieben) –
     sonst ändern sich Typnamen und evtl. Store-Entitäten.
- **Datenspeicher-Start** (`Shell/Shell.swift`): `makeContainer()` nutzt das
  versionierte Schema mit `FuellhornMigrationPlan` und kein `fatalError`
  mehr bei Ladefehlern: als Fallback gibt es einen In-Memory-Container
  (App bleibt benutzbar, nichts wird dauerhaft gespeichert) plus einmaligen
  Hinweis in `RootView` (`takeStartupProblem()`). Die Store-Dateien werden
  dabei NIE verschoben oder gelöscht – ein vorübergehender Fehler darf
  keine Daten kosten. `fatalError` bleibt nur, wenn nicht einmal
  In-Memory klappt.
- **Vorschlags- & Statistikregeln** (`Logic/SuggestionEngine.swift`,
  `Logic/ItemStats.swift`): Beide rechnen auf gemeinsamer Grundlage
  (`PurchasePattern`) im selben 240-Tage-Rückblickfenster – Statistik und
  Vorschlagstext zeigen dieselben Zahlen. Maßgeblich ist nur die
  Einheit(-sgruppe) des jüngsten Kaufs, dabei werden kg↔g und L↔ml
  normalisiert (`UnitPresets.normalized`/`unitKey`). Käufe werden zu
  „Kauftagen“ zusammengefasst (gleicher Kalendertag und Käufe am direkt
  folgenden Tag), Mengen ≤ 0 ignoriert. „Wird knapp“ braucht mindestens
  3 Kauftage (= 2 Intervalle); ist der letzte Kauf länger als das 3-Fache
  des Intervalls her, gilt das Muster als aufgegeben und es gibt keinen
  Vorschlag. Vorrat in ausgeblendeten Zonen wird ignoriert, Artikel mit
  ausgeblendeter Lieblingszone nie vorgeschlagen. Der Text nennt das
  Median-Intervall („etwa alle N Tage gekauft …“).
- **Plattformkompatibilität** (`Core/PlatformCompat.swift`): Der macOS-Zweig
  dient **nur** dem Unit-Test-Host, es ist kein macOS-Port. Einige Helfer
  sind dort bewusst No-ops (`fhTitleMode`, `fhPageStyle`).

## Module

| Bereich | Pfad | Inhalt |
|---|---|---|
| Modelle | `Sources/FuellhornKit/Models/` | SwiftData-@Model-Klassen + `FuellhornSchema`/`FuellhornSchemaV1`/`FuellhornMigrationPlan` |
| Core | `Sources/FuellhornKit/Core/` | `Store` (fhSave, Schreib-APIs, ZoneManager, `FHErrorCenter`), DesignTokens (`FH`), QuickAdd, Suggestion-Typ, UIComponents, Formatting (`UnitPresets`), SymbolRepair, PlatformCompat |
| Logik | `Sources/FuellhornKit/Logic/` | `SuggestionEngine` (Intervall-Prognose, `PurchasePattern`, `runningOutAlertThreshold`), `ItemStats`, `SeedData` |
| Features | `Sources/FuellhornKit/Features/` | Inventory, ShoppingList, Suggestions, Stats, Settings, More, Onboarding |
| Shell | `Sources/FuellhornKit/Shell/` | `FuellhornStore` (Container-Fabrik), `RootView`, `MainTabView` |
| App-Entry | `Sources/FuellhornApp/` | `@main`-App, nur Weiterleitung ans Kit |
| Tests | `Tests/FuellhornKitTests/`, `Tests/FuellhornUITests/` | Unit-Tests (Engine, Statistik, Store, Seed-/Demodaten) und E2E-UI-Tests (XCUITest) |
