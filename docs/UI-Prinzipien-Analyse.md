# UI-Prinzipien-Analyse: Freundesliste vs. Füllhorn

Analyse der gesammelten UI-Regeln eines Freundes im Abgleich mit dem aktuellen
Stand der App (Stand: November 2026, SwiftUI + SwiftData, iOS 17+, 100 % lokal).
Die unter „Maßnahmenplan“ empfohlenen Punkte aus P1/P2 sind inzwischen
weitgehend umgesetzt – die Status unten spiegeln den aktuellen Code wider.

**Kontext, der die Bewertung prägt:** Füllhorn ist eine kleine, rein lokale
iOS-App ohne Netzwerkzugriffe, mit einer älteren Zielgruppe („müttertauglich“,
große Buttons, klare Sprache). Viele Regeln der Liste stammen implizit aus
Web-/SaaS-Dashboards und müssen für eine native, Offline-App gefiltert werden.

Das Wichtigste vorweg: **Die App ist nicht das „komplett von AI gemachte UI ohne
Gedanken“, als das sie befürchtet wurde.** Es gibt bereits ein Design-System
([DesignTokens.swift](../Sources/FuellhornKit/Core/DesignTokens.swift)),
gemeinsame Bausteine
([UIComponents.swift](../Sources/FuellhornKit/Core/UIComponents.swift)),
durchgängig SF Symbols, durchgängig Systemschrift und echte leere Zustände.
Etwa die Hälfte der Liste ist bereits erfüllt – oft ohne es zu wissen.

---

## Bewertung im Überblick

Legende: ✅ schon gut · 🔧 übernehmen (fehlt oder lückenhaft) · ➖ teilweise/anders · ❌ nicht übernehmen

### UX-Gesetze (der theoretische Teil der Liste)

| Prinzip | Status | Befund in Füllhorn |
|---|---|---|
| **Tesler's Law** (Komplexität verschieben, nicht entfernen) | ✅ | Vorbildlich umgesetzt: Die Vorschlags-Engine rechnet Kaufmuster und MHD-Risiken ab, der Nutzer tippt nur noch `+` ([SuggestionEngine.swift](../Sources/FuellhornKit/Logic/SuggestionEngine.swift)). Genau so meint Tesler das. |
| **Goal-Gradient-Effekt** (Progress zeigt Wirkung) | ✅ | Umgesetzt: dünne `ProgressView` (gekauft/gesamt) über der Liste in [ShoppingListView.swift](../Sources/FuellhornKit/Features/ShoppingList/ShoppingListView.swift) – die Liste wird sichtbar kleiner. |
| **Postel's Law** (Eingaben großzügig annehmen) | ✅ | Bereits umgesetzt: Autocomplete, `findOrCreateItem` legt Unbekanntes einfach an, Trim + Groß-/Kleinlosigkeit ([Store.swift](../Sources/FuellhornKit/Core/Store.swift)), `FHAmount` zeigt deutsche Zahlen mit maximal zwei Nachkommastellen („0,5“ statt „0,50“). Optionaler Feinschliff: Umlaute/ß normalisieren (sow → „Sö“ trifft heute nicht). |
| **Parkinson's Law** (Aufgaben fühlen sich schnell an) | ✅ | Ist ohnehin Baukasten-Philosophie: Schnelleingabe fest am unteren Listenrand (ein Feld, Fokus bleibt nach dem Hinzufügen erhalten), FAB überall, 1-Tipp-Verbrauch. Nichts zu tun. |
| **Hick's Law** (kurze Menüs) | ✅ | 4 Tabs, Kurzblätter mit 2–3 Sektionen, Filterleiste mit 5 Chips. Unaufgebläht. |
| **Fitts's Law** (groß + nah = gut) | ✅ | Grundsätzlich stark (56-pt-FAB, 30-pt-Stepper, 30-pt-Abhak-Kreis – passend zur Zielgruppe). Die +/-Knöpfe in den Vorrat-Zeilen sind jetzt 34-pt-Trefferflächen mit einheitgerechten Schritten (1 Stück, 50 g, ½ kg) und grauen an der Grenze deaktivierten Zuständen ([InventoryView.swift](../Sources/FuellhornKit/Features/Inventory/InventoryView.swift)). |
| **Jakob's Law** (vertraute Patterns) | ✅ | Durchgängig: Standard-TabView, insetGrouped-Listen, searchable, Swipe-Actions, Blätter mit Abbrechen/Speichern. Genau richtig für eine nicht-technische Zielgruppe – hier bitte nichts „Kluges“ erfinden. |
| **Miller's Law** (Gruppen ≤ 7) | ✅ | Listen nach Zonen gruppiert, Vorschläge in 3 Gruppen, Header-Zahlen als Chunk-Hilfe. |
| **Aesthetic-Usability-Effekt** (Polster wirkt bedienbar) | 🔧 | Die drei Makel sind behoben: (1) leere/falsche Icons (leere Kreise, Tassen-Joghurt) repariert `Catalog.repairSymbols` ([SymbolRepair.swift](../Sources/FuellhornKit/Core/SymbolRepair.swift)) idempotent beim Start; (2) der FAB liegt nicht mehr hinter der Tab-Leiste – `safeAreaInset`-Eingabezeile plus `FH.fabScrollClearance` halten die letzte Zeile frei; (3) harte Hex-Farben sind jetzt hell/dunkel-adaptert (s. o.). |

### Konkrete Gestaltungsregeln

| Regel der Liste | Status | Befund in Füllhorn |
|---|---|---|
| **One design system** | ✅ | `FH`-Tokens + gemeinsame Komponenten existieren und werden überall genutzt. Nicht neu erfinden – nur ergänzen (s. u.). |
| **Max. zwei Fonts / Mono nur für Code / keine zufälligen Kursivsetzungen** | ✅ | Nur Systemschrift, `monospacedDigit()` nur für Zahlen, null Italic. Trivial erfüllt. |
| **One icon style** | ✅ | Alles SF Symbols. |
| **One accent color** | ✅ | `FH.accent` (Grün) ist primär; die vier gesättigten Zonenfarben sind funktional (Informationsträger) – ok. Das Orange am Verbrauchs-Knopf ist weg: der −-Knopf in den Vorrat-Zeilen ist bewusst grau ([InventoryView.swift](../Sources/FuellhornKit/Features/Inventory/InventoryView.swift)). |
| **60-30-10-Regel** | ➖ | Web-Layout-Daumeregel. In einer nativen iOS-App stellt das System-Background die 60 % automatisch; der Akzent ist bereits dezent. Als Zahl überflüssig, als Stimmung erfüllt. |
| **No pure black or white** | ➖ | Flächen nutzen Systemfarben (off-white/dunkel, adaptiv) ✅. Einzig `.white` als Textfarbe auf ausgewählten Chips/FAB – kosmetisches Detail, Kontrast ist dort aber gewollt. |
| **Native Design-Branding** | ✅ | Umgesetzt: alle `FH`-Toks (Akzent, Zonen, Danger, Warning) laufen über `Color.fhDynamic(light:dark:)` ([DesignTokens.swift](../Sources/FuellhornKit/Core/DesignTokens.swift)) und sind damit Dark-Mode-adaptiv. |
| **Space, not boxes** | ➖❌ | Für diese App falsch: insetGrouped-Karten sind *die* iOS-Konvention (Jakob's Law). Die „Boxen weglassen“-Regel kommt vom Web. Boxen behalten, lieber Innenabstände und Luft vergrößern. |
| **Kill the decorations / cut labels no one reads / no fake badges** | ➖ | Fast alles echt (Tab-Badge = echte offene Anzahl ✅). Streichen-Kandidaten: der graue Stern für Grundnahrungsmittel im QuickAdd ([QuickAddItemSheet.swift:69](../Sources/FuellhornKit/Core/QuickAddItemSheet.swift)) – erklärt sich ohne Label nicht; Sektionskopf „Was?“ sagt nichts. |
| **Headlines that say something / awkward breaks** | ✅➖ | Titel sind aussagekräftig („Nichts vergessen!“ „Wird knapp“ ✅). Auf dem Screenshot brechen „läuft übermorgen ab“ und „noch 12 Tage haltbar“ hässlich um – Zeilenumbruch der Zweitzeile prüfen (`lineLimit(1)` + kürzere Formulierungen oder Mindestbreite). |
| **Make the main feature bigger** | ➖ | Tageskern ist vermutlich die **Einkaufsliste** (Schnelleingabe), sie liegt aber auf Tab 2 hinter „Vorrat“. Kurze Grundsatzfrage an uns: Was istFeature Nr. 1? Ggf. Tabs tauschen. |
| **Make buttons obvious** | ✅ | Klare Primary-Buttons (`.borderedProminent`), FAB eindeutig. |
| **Smaller inner corners** | ➖ | Relevant für verschachtelte Kacheln im Web; hier `.continuous` bereits korrekt, keine Nestung. Nichts zu tun. |
| **Button 97 % beim Drücken** | ✅ | Umgesetzt: `FHPressableStyle` in [DesignTokens.swift](../Sources/FuellhornKit/Core/DesignTokens.swift) (`scaleEffect` 0.97 + leichter Transparenz-Rückgang); als `.buttonStyle(.fhPressable)` überall im Einsatz (FAB, Chips, Zeilen- und Blattknöpfe). |
| **Nichts soll einfach so erscheinen / Animations schnell startend, auslaufend** | ✅ | Umgesetzt: Tokens `FH.anim` (ease-out 0,25 s), `FH.animMicro` (0,15 s) und `FH.animSpring` (Celebration) in [DesignTokens.swift](../Sources/FuellhornKit/Core/DesignTokens.swift); Vorschlagskarte, Zeilen-Einfüge/-Löschungen, leere Zustände und FAB laufen damit weich ein und aus. |
| **Skeleton Loader / Spinner (2–3 s)** | ❌ | Die App hat **keine** Ladezustände: kein Netzwerk, SwiftData lokal, Engine-Lauf im Millisekundenbereich. Skeleton/Spinner einzubauen wäre Theater. Einzige Ausnahme: Falls die Vorschlags-Engine bei großen Beständen mal spürbar rechnet, reicht ein kleiner Fortschritt – messen statt mutmaßen. Tesler lässt grüßen: keine Komplexität vortäuschen, die es nicht gibt. |
| **Loading/Success/Error/Empty States** | ✅ | Empty ✅ (4x `EmptyStateView` mit Action-Knopf), Success ✅ (Celebration beim letzten Abhaken), Loading ❌ bewusst (s. o.), **Error ✅**: `fhSave()` verwirft fehlgeschlagene Änderungen per `rollback()` und meldet sie über `FHErrorCenter` als Alert in `RootView` ([Store.swift](../Sources/FuellhornKit/Core/Store.swift), [Shell.swift](../Sources/FuellhornKit/Shell/Shell.swift)); „Alle Daten löschen“ und „Demodaten laden“ haben eigene Alerts. |
| **Actions in Empty States** | ✅ | Umgesetzt: `EmptyStateView` hat einen echten Action-Knopf (`actionTitle` + `action`, z. B. „Jetzt eintippen“ auf leeren Listen). |
| **Eine große celebration für den größten Moment** | ✅ | Umgesetzt: exakt *ein* Moment – erst wenn der letzte offene Eintrag abgehakt ist, erscheint die Erfolgs-Animation (`FH.animSpring`, kein Drittanbieter-Confetti) plus `sensoryFeedback(.success)` ([ShoppingListView.swift](../Sources/FuellhornKit/Features/ShoppingList/ShoppingListView.swift)). Löschen oder „Ins Lager“ löst sie bewusst nicht aus. |
| **Show before explaining** | ➖ | 3-Seiten-Onboarding erklärt vorab. Vertretbar, weil Seite 3 nie Daten verlangt und „Erst mit Beispieldaten ansehen“ existiert. Größerer Umbau (erst starten, später erklären) ist möglich, aber kein Selbstläufer – niedrige Priorität. |
| **Restorff-Effekt (Inselsein durch Kontrast)** | ➖ | Prinzip wirkt bereits: das Grün ist das Auffälligste. Sauberer wird es, wenn pro Bildschirm genau **ein** Akzentelement prominent ist und das Orange am −-Knopf verschwindet (heute wirkt „Verbrauch“ wie ein Warnzustand). |
| **Zeigarnik-Effekt (Offenes zieht)** | ✅ | Tab-Badge mit echter Zahl, „Noch 1 Artikel“, Gekauft-Reste als eigene Sektion – offene Aufgaben ziehen sichtbar. Weiter so. |

---

## Was wir davon brauchen – Maßnahmenplan

> **Umsetzungsstand:** Die Punkte 1–4 und 6–8 sind im Code umgesetzt
> (`FHPressableStyle`, Animations-Tokens, Empty-State-Buttons,
> FAB-Freiraum via `safeAreaInset`/`FH.fabScrollClearance`, dynamische
> Farben, Fortschrittsbalken + Celebration, Error-Alerts); Punkt 5
> (Icon-Makel) repariert `Catalog.repairSymbols` beim Start. Die P3-Punkte
> sind weiterhin offen.

### P1 – kleiner Aufwand, große Wirkung (alle im bestehenden Designsystem)

1. **`FHPressableStyle`** in [DesignTokens.swift](../Sources/FuellhornKit/Core/DesignTokens.swift):
   `scaleEffect(isPressed ? 0.97 : 1)` + kurze Spring; FAB, Chips, Zeilen- und
   Blattknöpfe umstellen. *(Regel: Button 97 %, Jakob-konform.)*
2. **Animations-Token** `FH.anim` (ease-out, ~0.25 s) + `transition` für
   Vorschlags-Dropdown, Zeilen-Einfüge/-Löschungen, Empty States.
   *(Regel: nichts erscheint aus dem Nichts; schnell starten, sanft auslaufen.)*
3. **Empty States mit Action-Button** (einmalig in `EmptyStateView` einbaubar,
   wirkt in allen 4 Listen). *(Regel: Actions in Empty States.)*
4. **FAB vom schwebenden Tab-Balken freisetzen** (größeres Boden-Padding bzw.
   `safeAreaInset`-Berücksichtigung).
5. **Icon-Makel beheben**: leere Artikel-Kreise und den Tassen-Joghurt im Katalog
   reparieren – leere Icons wirken kaputt (Aesthetic-Usability).

### P2 – ein Nachmittag, spürbar mehr „durchdacht“

6. **Dark Mode: dynamische Farben** für alle `FH`-Toks (Asset-Katalog oder
   Light/Dark-Varianten). Größter einzeler Polster-Gewinn.
7. **Fortschrittsbalken auf der Einkaufsliste** (gekauft/gesamt) + **eine**
  Celebration: SF-Symbol-Erfolgsanimation (+ Haptik), wenn die letzte Zeile abgehakt ist.
   *(Goal-Gradient + Celebration, genau ein Moment.)*
8. **Error-Feedback**: Speicher-/Löschen-Fehler dem Nutzer zeigen, nicht nur loggen ([SettingsView.swift:63](../Sources/FuellhornKit/Features/Settings/SettingsView.swift)).
9. **+/−-Knöpfe in Zeilen vergrößern/auseinanderziehen** (Fitts).

### P3 – Grundsatzentscheidungen (erst reden, dann bauen)

10. **Tab-Reihenfolge**: Ist die Liste das Hauptfeature → nach vorne?
11. **Onboarding**: „Show before explaining“ umbauen oder bewusst lassen?
12. **Deko entrümpeln**: Stern für Grundnahrungsmittel, Sektionskopf „Was?“ –
    behalten oder streichen?

### Bewusst **nicht** übernehmen

- **Skeleton Loader & Spinner** – diese App lädt nie; beides wäre Theater.
- **„space, not boxes“** – iOS-Konvention schlägt Web-Minimalismus (Jakob's Law).
- **60-30-10 als Zahl** – erfüllt sich im nativen Kontext von selbst.
- Drittanbieter-Confetti & Co. – hält die App abhängigkeitsfrei und würdig.

---

## Fazit

Von den ~30 Regeln der Liste treffen **~15 volle Punkte** zu, von denen die App
**~9 bereits erfüllt**. **6–7 Regeln sind echte, günstige Verbesserungen**
(Druck-Feedback, Animations-Härte, Empty-State-Buttons, Dark-Mode-Farben,
Fortschritt + eine Celebration, Error-Meldungen, FAB-Overlap). **4–5 Regeln sind
für eine lokale iOS-App irrelevant oder sogar kontraproduktiv** (Skeleton,
Spinner, No-Boxes, 60-30-10). Die Liste ist als Checkliste brauchbar – aber
mindestens ein Viertel davon ist Web-Welt-Denken, das einer Offline-SwiftUI-App
mit Seniorinnen- und Senioren-Zielgruppe nichts bringt.
