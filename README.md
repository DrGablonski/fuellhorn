# Füllhorn 🧺

**Einkaufsliste und Vorrat im Blick** – eine native iOS-App für den Alltag:
sie merkt sich, was gebraucht wird, was im Haus ist und wann etwas
wieder knapp oder bald abgelaufen ist. Große Buttons, klare Sprache,
ohne Schnickschnack – gebaut für Menschen, die kein Technik-Handbuch
brauchen möchten.

| Vorrat | Vorschläge |
|---|---|
| ![Vorrat](docs/screenshots/vorrat.png) | ![Vorschläge](docs/screenshots/vorschlaege.png) |

## Was die App kann

- **Vorrat verwalten** – Artikel mit Menge und Mindesthaltbarkeitsdatum
  in vier Lagerorten: Kühlschrank, Gefrierfach, Speisekammer,
  Haushalt & Bad. Ausgeblendete Orte sind im Vorrat und bei den
  Vorschlägen weg; Einträge der Einkaufsliste aus ausgeblendeten Orten
  erscheinen dort gesammelt unter „Weitere“.
- **Einkaufsliste** – in Sekunden abgehakt, mit Eingabezeile unten am Rand
  und eigenen Artikeln; Gekauft wandert auf Wunsch direkt in den Vorrat.
- **Schlaue Vorschläge** in drei Gruppen:
  - *Bald abgelaufen* – Artikel mit MHD in den nächsten 3 Tagen.
  - *Wird knapp* – die App kennt dein Kaufmuster (z. B. „etwa alle
    5 Tage gekauft") und rechnet vor, wann der Vorrat reicht.
  - *Nicht mehr im Haus* – Grundnahrungsmittel, die ganz leer sind.
- **Kauf-Statistik** – wie oft und in welchen Abständen du was kaufst.
- **Startkatalog** mit ~40 Klassikern und optionalen Beispieldaten,
  damit die App ab dem ersten Start etwas anfangen kann. Beispieldaten
  sind unter „Mehr → Demodaten entfernen" jederzeit wieder weg.
  Alles bleibt lokal auf dem iPhone – kein Konto, keine Cloud.

## Technik

- SwiftUI + SwiftData, iOS 17+, Swift 5-Language-Modus, keine externen
  Abhängigkeiten. Die App ist ein reines iPhone-Programm (`TARGETED_DEVICE_FAMILY: "1"`)
  und vollständig auf Deutsch.
- SwiftPM-Paket (`Sources/FuellhornKit` = Bibliothek mit allen
  Funktionen, `Sources/FuellhornApp` = App-Einstieg). Das Xcode-Projekt
  wird generiert: `xcodegen generate` erzeugt `Fuellhorn.xcodeproj` aus
  `project.yml` ([XcodeGen](https://github.com/yonaskolb/XcodeGen));
  das generierte Projekt liegt bewusst nicht im Git (die CI nutzt
  XcodeGen 2.42.0).
- Logik (Vorschlags-Engine, Statistik, Demo-Daten) steckt in
  `Sources/FuellhornKit/Logic/` und ist mit 69 Unit-Tests abgedeckt.

### Tests

Zwei Ebenen, beide laufen automatisch bei jedem Push:

| Ebene | Wo | Was |
|---|---|---|
| **Unit-Tests** (`Tests/FuellhornKitTests`) | `swift test` auf macOS; CI-Workflow *iOS-Build* | 69 logikbasierte Tests: Vorschlags-Engine, Statistik, Store, Demodaten |
| **E2E-UI-Tests** (`Tests/FuellhornUITests`) | iOS-Simulator (Xcode bzw. CI-Workflow *E2E-Tests*) | echte App per XCUITest bedienen – siehe unten |

```bash
swift test        # Unit-Tests (macOS)
```

**E2E-Tests lokal (Mac mit Xcode):** `xcodegen generate`, dann in Xcode Schema
**Fuellhorn** mit einem iPhone-Simulator → ⌘U (führt Unit- und UI-Tests aus) –
oder nur die UI-Tests im Terminal:

```bash
xcodegen generate
xcodebuild test -project Fuellhorn.xcodeproj -scheme Fuellhorn \
  -destination "id=$(scripts/pick-simulator.py)" -only-testing:FuellhornUITests
```

Abgedeckte Flows (bewusst wenige, robuste Tests):

- **Begrüßung** durchlaufen → leerer Vorrat.
- **Beispieldaten** aus der Begrüßung → Vorrat gefüllt, „Bald abgelaufen“
  (Joghurt) bei den Vorschlägen → *Mehr → Demodaten entfernen* → alles wieder leer.
- **Einkaufsliste:** „Milch“ eintippen → abhaken → ins Lager → steht mit
  „1 Flasche“ im Vorrat.
- **Vorrat:** eigenen Artikel anlegen, mit + und im Bearbeiten-Blatt ändern,
  über das Blatt löschen.
- **Navigation:** alle Tabs, Kauf-Statistik und Einstellungen.

Die App startet in den UI-Tests mit dem Launch-Argument `-fhUITest YES`
(nur Debug-Builds): frischer In-Memory-Speicher mit Startkatalog, gespeicherte
Einstellungen gelöscht – jeder Test ist unabhängig vom vorherigen. Die Tests
finden Elemente über stabile `accessibilityIdentifier` (z. B. `inventory.add`,
`shoppingList.toggle.<Name>`), nicht über Bildschirmpositionen.

**CI** (`.github/workflows/e2e.yml`, macOS-26-Runner): XcodeGen → neueste
installierte iOS-Runtime und passendes iPhone werden dynamisch gewählt
(`scripts/pick-simulator.py`) → `build-for-testing` → `test-without-building`
mit Result-Bundle. Unter *Artifacts* liegen immer die Screenshots der Flows und das Test-Log,
bei Fehlern zusätzlich das komplette `E2E.xcresult` (in Xcode öffnen).

**Compile-Check unter Linux mit xtool** (ohne Mac):

```bash
scripts/xtool-check.sh            # Kit + App + Unit-Tests für iOS bauen, UI-Tests typchecken
scripts/xtool-check.sh uitests    # nur UI-Tests typchecken (~20 s)
```

Das Skript nutzt das Darwin-SDK, das [xtool](https://github.com/xtool-org/xtool)
aus Xcode installiert (`xtool setup`): `swift build --swift-sdk arm64-apple-ios`
für das SwiftPM-Paket und `swiftc -typecheck` gegen iPhoneOS-SDK +
XCTest/XCUIAutomation für die UI-Tests (die gehören bewusst nicht ins
SwiftPM-Paket, sonst wollte `swift test` sie auf macOS ausführen). Pfade zu
Toolchain, SDK und Makro-Plugins lassen sich per Umgebungsvariable setzen (siehe
Skriptkopf). Warum nur Compile-Check: Tests *ausführen* braucht einen
iOS-Simulator und damit macOS. `xtool dev build` passt nicht zum Paketaufbau
(es erwartet `@main` im Bibliotheksprodukt, Füllhorn hat ein eigenes
App-Executable) und kann die nötigen SwiftData-Makro-Plugins nicht
durchreichen – Apple liefert `SwiftDataMacros` nur mit Xcode aus. Aus demselben
Grund gibt es keinen Linux-CI-Job: Das SDK lässt sich nur mit Apple-Konto aus
Xcode extrahieren und die Makro-Plugins sind Eigenbau.

## Auf dem iPhone installieren (TestFlight)

1. `xcodegen generate` – erzeugt `Fuellhorn.xcodeproj` aus `project.yml`.
2. `Fuellhorn.xcodeproj` in Xcode öffnen (Xcode 26+, getestet mit 27.2 / iOS 27 SDK).
3. Target **Fuellhorn** → *Signing & Capabilities*: Team wählen
   (Bundle-ID `de.gho.Fuellhorn`).
4. Gerät als Ziel wählen → ▶ startet direkt auf dem iPhone.
5. Für TestFlight: **Product → Archive** → *Distribute App* →
   App Store Connect → dort Test-Tester (z. B. Mama) einladen.

## QA-Hooks (nur Debug-Builds)

Launch-Argumente fürs Simulator-Schnellprüfen: `-fhOnboarded YES`
(Onboarding überspringen), `-fhStartTab 0…5` (Tab bzw. Statistik/
Einstellungen direkt öffnen), `-fhRunDemo YES` (Beispieldaten anlegen),
`-fhOnboardPage 1/2` (Onboarding-Kapitel direkt anzeigen), `-fhUITest YES`
(frischer In-Memory-Speicher ohne gespeicherte Einstellungen – für die UI-Tests).
