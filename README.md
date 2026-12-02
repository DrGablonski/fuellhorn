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

### Tests laufen lassen

```bash
swift test        # 69 Tests, rein logikbasiert (macOS) – laufen auch in der CI vor dem iOS-Build
```

Oder in Xcode: Schema **Fuellhorn** → ⌘U.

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
`-fhOnboardPage 1/2` (Onboarding-Kapitel direkt anzeigen).
