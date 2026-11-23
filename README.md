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
  Haushalt & Bad. Ausgeblendete Orte verschwinden überall aus der App.
- **Einkaufsliste** – in Sekunden abgehakt, mit Schnellsuche und
  eigenen Artikeln; Gekauft wandert auf Wunsch direkt in den Vorrat.
- **Schlaue Vorschläge** in drei Gruppen:
  - *Bald abgelaufen* – Artikel mit MHD in den nächsten 3 Tagen.
  - *Wird knapp* – die App kennt dein Kaufmuster (z. B. „Milch alle
    5 Tage") und rechnet vor, wann der Vorrat reicht.
  - *Nicht mehr im Haus* – Grundnahrungsmittel, die ganz leer sind.
- **Kauf-Statistik** – wie oft und in welchen Abständen du was kaufst.
- **Startkatalog** mit ~40 Klassikern und optionalen Beispieldaten,
  damit die App ab dem ersten Start etwas anfangen kann. Beispieldaten
  sind unter „Mehr → Demodaten entfernen" jederzeit wieder weg.
  Alles bleibt lokal auf dem iPhone – kein Konto, keine Cloud.

## Technik

- SwiftUI + SwiftData, iOS 17+, Swift 5-Language-Modus, keine externen
  Abhängigkeiten.
- SwiftPM-Paket (`Sources/FuellhornKit` = Bibliothek mit allen
  Funktionen, `Sources/FuellhornApp` = App-Einstieg). Das Xcode-Projekt
  wird generiert: `xcodegen generate` erzeugt `Fuellhorn.xcodeproj` aus
  `project.yml` ([XcodeGen](https://github.com/yonaskolb/XcodeGen));
  das generierte Projekt liegt bewusst nicht im Git.
- Logik (Vorschlags-Engine, Statistik, Demo-Daten) steckt in
  `Sources/FuellhornKit/Logic/` und ist mit 26 Unit-Tests abgedeckt.

### Tests laufen lassen

```bash
swift test        # 26 Tests, rein logikbasiert (macOS)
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
