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

- **Artikel eintragen** – in „Vorrat“ und „Liste“ unten den Namen eingeben
  und mit der Eingabetaste oder einem Tipp auf einen Vorschlag hinzufügen.
  Das Reglersymbol öffnet die Details für Menge, Einheit und im Vorrat auch
  Lagerort und Haltbarkeit.
- **Vorrat verwalten** – Artikel mit Menge und Mindesthaltbarkeitsdatum
  in vier Lagerorten: Kühlschrank, Gefrierfach, Speisekammer,
  Haushalt & Bad. Ausgeblendete Orte sind im Vorrat und bei den
  Vorschlägen weg; Einträge der Einkaufsliste aus ausgeblendeten Orten
  erscheinen dort gesammelt unter „Weitere“.
- **Einkaufsliste** – Artikel abhaken, durch erneutes Tippen wieder öffnen
  oder Gekauftes direkt in den Vorrat übernehmen. „Liste leeren“ steht am
  Ende der Liste.
- **Schlaue Vorschläge** in drei Gruppen:
  - *Bald abgelaufen* – Artikel mit MHD in den nächsten 3 Tagen.
  - *Wird knapp* – die App kennt dein Kaufmuster (z. B. „etwa alle
    5 Tage gekauft") und rechnet vor, wann der Vorrat reicht.
  - *Nicht mehr im Haus* – Grundnahrungsmittel, die ganz leer sind.
  Ausgeblendete Vorschläge lassen sich unter „Mehr → Einstellungen“ wieder aktivieren.
- **Kauf-Statistik** – wie oft und in welchen Abständen du was kaufst.
- **Startkatalog** mit ~40 Klassikern und optionalen Beispieldaten,
  damit die App ab dem ersten Start etwas anfangen kann. Beispieldaten
  sind unter „Mehr → Demodaten entfernen" jederzeit wieder weg.
  Alles bleibt lokal auf dem iPhone – kein Konto, keine Cloud.

## Auf dem iPhone installieren (TestFlight)

1. `xcodegen generate` – erzeugt `Fuellhorn.xcodeproj` aus `project.yml`.
2. `Fuellhorn.xcodeproj` in Xcode öffnen (Xcode 26+, getestet mit 27.2 / iOS 27 SDK).
3. Target **Fuellhorn** → *Signing & Capabilities*: Team wählen
   (Bundle-ID `de.gho.Fuellhorn`).
4. Gerät als Ziel wählen → ▶ startet direkt auf dem iPhone.
5. Für TestFlight: **Product → Archive** → *Distribute App* →
   App Store Connect → dort Test-Tester (z. B. Mama) einladen.
