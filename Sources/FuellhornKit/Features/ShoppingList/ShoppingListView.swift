import SwiftUI
import SwiftData

/// Tab „Einkaufsliste“: nach Lagerzonen sortierte Punkte mit Abhaken, „Ins Lager“
/// und Gekauft-Resten. Unten am Rand sitzt dauerhaft die Eingabezeile: antippen,
/// eintippen, Enter – und gleich der nächste Artikel. Einträge, deren Zone
/// ausgeblendet ist, stehen in der letzten Gruppe „Weitere“.
struct ShoppingListView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [ShoppingEntry]
    @ObservedObject private var zoneManager = ZoneManager.shared

    private static let defaultUnit = "Stück"

    @State private var quickText = ""
    @State private var suggestions: [Item] = []
    @State private var showQuickAdd = false
    @State private var showClearConfirm = false
    /// Eintrag, dessen Bearbeitungsblatt offen ist – EIN Blatt für die ganze Liste.
    @State private var editingEntry: ShoppingEntry?
    /// Feiert den Moment, in dem der letzte offene Eintrag abgehakt wird.
    @State private var celebrate = false
    /// Dauerhafte Eingabezeile am unteren Rand.
    @FocusState private var addFocused: Bool
    @State private var quickUnit = ShoppingListView.defaultUnit
    /// true, sobald die Einheit bewusst gewählt wurde (sonst gilt die Katalog-Standardeinheit).
    @State private var unitTouched = false
    /// Kurzes Erfolg-Beben für jeden schnell hinzugefügten Artikel.
    @State private var addedPulse = 0

    /// Nur Einträge, die noch existieren – gerade gelöschte Objekte nicht mehr anfassen.
    private var liveEntries: [ShoppingEntry] { entries.filter { $0.fhIsAlive } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                headerLine
                if liveEntries.count > 1 {
                    progressBar
                }
                content
            }
            // Der FAB hängt am Inhalt (vor dem safeAreaInset) und sitzt damit
            // automatisch knapp über der Eingabezeile – ohne festen Versatz.
            .overlay(alignment: .bottomTrailing) {
                if !addFocused {
                    FabButton(accessibilityLabel: "Neuer Artikel") {
                        showQuickAdd = true
                    }
                    .accessibilityIdentifier("shoppingList.add")
                    .padding(.horizontal, FH.pad)
                    .padding(.bottom, FH.fabBottomPad)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
            .animation(FH.anim, value: addFocused)
            // EINE Eingabezeile für leere und gefüllte Liste: gleiche Identität,
            // der Fokus bleibt beim ersten Artikel erhalten.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                adderBar
            }
            .overlay {
                if celebrate {
                    celebration
                        .allowsHitTesting(false)
                }
            }
            .navigationTitle("Einkaufsliste")
            .toolbar {
                ToolbarItem(placement: .fhLeading) {
                    Menu {
                        Button("Liste leeren", role: .destructive) {
                            showClearConfirm = true
                        }
                        .disabled(liveEntries.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Mehr")
                }
            }
            .sheet(isPresented: $showQuickAdd) {
                QuickAddItemSheet(destination: .shoppingList)
            }
            .sheet(item: $editingEntry) { entry in
                ListEntryEditSheet(entry: entry)
            }
            .confirmationDialog(
                "Wirklich die ganze Liste löschen?",
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button("Liste leeren", role: .destructive) { clearList() }
                Button("Abbrechen", role: .cancel) {}
            }
            // Nur beim Übergang auf true – nicht noch einmal beim Ausblenden.
            .sensoryFeedback(.success, trigger: celebrate) { old, new in !old && new }
        }
    }

    // MARK: - Schnelleingabe am unteren Rand

    /// Vorschläge (falls vorhanden) direkt über der Eingabekarte.
    private var adderBar: some View {
        VStack(spacing: FH.padSM) {
            if !suggestions.isEmpty, !quickText.isEmpty {
                suggestionCard
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            adderCard
        }
        .padding(.horizontal, FH.pad)
        .padding(.vertical, FH.padSM)
        .background(Color.fhGroupedBackground)
        .animation(FH.anim, value: suggestions.map(\.persistentModelID))
    }

    /// Sieht aus wie ein Listeintrag, nur leer: antippen, eintippen, Enter –
    /// der Artikel ist drin und das Feld sofort wieder bereit für den nächsten.
    private var adderCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 26))
                .foregroundStyle(FH.accent)
                .symbolEffect(.bounce, value: addedPulse)
                .accessibilityHidden(true)
            TextField("Nächsten Artikel eintippen …", text: $quickText)
                .font(.body.weight(.medium))
                .focused($addFocused)
                .submitLabel(.done)
                .onSubmit(quickAdd)
                .onChange(of: quickText) { _, new in
                    suggestions = Catalog.autocomplete(new, context: context, limit: 4)
                }
                .accessibilityLabel("Nächsten Artikel eintippen")
                .accessibilityIdentifier("shoppingList.input")
            if !quickText.isEmpty {
                Button {
                    quickText = ""
                    suggestions = []
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.fhPressable)
                .accessibilityLabel("Eingabe leeren")
            }
            unitMenu
        }
        .padding(12)
        .background(FH.cardBackground, in: RoundedRectangle(cornerRadius: FH.cardRadius, style: .continuous))
        .sensoryFeedback(.success, trigger: addedPulse)
    }

    /// Picker-Auswahl zählt als „bewusst gewählt“ – das programmatische
    /// Zurücksetzen nach dem Hinzufügen dagegen nicht (kein onChange).
    private var quickUnitSelection: Binding<String> {
        Binding(
            get: { quickUnit },
            set: { newValue in
                quickUnit = newValue
                unitTouched = true
            }
        )
    }

    /// Mini-Auswahl für Stück/Einheit – wird nur übernommen, wenn man sie bewusst antippt.
    private var unitMenu: some View {
        Menu {
            Picker("Einheit", selection: quickUnitSelection) {
                ForEach(fhUnitOptions(including: [quickUnit]), id: \.self) { unit in
                    Text(unit).tag(unit)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 3) {
                Text(quickUnit)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(unitTouched ? FH.accent : Color.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(unitTouched ? FH.accent.opacity(0.14) : Color.secondary.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Einheit wählen, aktuell \(quickUnit)")
    }

    /// Katalogvorschläge als kleine Karte über der Eingabezeile.
    private var suggestionCard: some View {
        VStack(spacing: 0) {
            ForEach(suggestions) { item in
                if item.persistentModelID != suggestions.first?.persistentModelID {
                    Divider()
                        .padding(.leading, 12)
                }
                Button {
                    pickSuggestion(item)
                } label: {
                    HStack {
                        Label(item.name, systemImage: item.systemSymbol)
                            .foregroundStyle(.primary)
                        Spacer()
                        ZoneBadge(zone: item.preferredZone)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.fhPressable)
            }
        }
        .background(FH.cardBackground, in: RoundedRectangle(cornerRadius: FH.cardRadius, style: .continuous))
    }

    /// Enter: Text als Artikel übernehmen (exakter Treffer oder neu anlegen).
    private func quickAdd() {
        let text = quickText.trimmingCharacters(in: .whitespacesAndNewlines)
        // Leeres Enter: nichts tun – die Tastatur darf sich dann schließen.
        guard !text.isEmpty else { return }
        let item = suggestions.first(where: { $0.name.lowercased() == text.lowercased() })
            ?? Catalog.findOrCreateItem(named: text, context: context)
        addToList(item)
        finishQuickAdd()
    }

    /// Vorschlag antippen: gleicher Weg wie Enter.
    private func pickSuggestion(_ item: Item) {
        addToList(item)
        finishQuickAdd()
    }

    private func addToList(_ item: Item) {
        let unit = unitTouched ? quickUnit : item.defaultUnit
        // Eine sinnvolle Startmenge: 1 Stück, aber 50 g statt 1 g.
        let amount = max(1, UnitPresets.step(for: unit))
        withAnimation(FH.anim) {
            _ = ListOps.add(item: item, amount: amount, unit: unit, context: context)
        }
    }

    /// Gemeinsamer Abschluss für Enter und Vorschlag: Feld leeren, Einheit
    /// zurück auf Standard (ohne sie als „bewusst gewählt“ zu markieren), Fokus halten.
    private func finishQuickAdd() {
        quickText = ""
        suggestions = []
        quickUnit = ShoppingListView.defaultUnit
        unitTouched = false
        addedPulse += 1
        addFocused = true
        // Enter gibt den Fokus beim TextField ab – im nächsten Durchlauf zurückholen.
        Task { @MainActor in
            addFocused = true
        }
    }

    // MARK: - Kopfzeile

    private var headerLine: some View {
        let live = liveEntries
        let open = live.filter { !$0.isBought }.count
        let bought = live.filter(\.isBought).count
        return HStack {
            Text(open == 1 ? "Noch 1 Artikel" : "Noch \(open) Artikel")
                .font(.headline)
                .accessibilityIdentifier("shoppingList.openCount")
            Spacer()
            if bought > 0 {
                Text("\(bought) gekauft")
                    .font(.subheadline)
                    .foregroundStyle(FH.accent)
            }
        }
        .padding(.horizontal, FH.pad)
        .padding(.vertical, 8)
    }

    /// Dezenter Fortschrittsbalken: die Liste soll sichtbar kleiner werden.
    private var progressBar: some View {
        let live = liveEntries
        let total = live.count
        let bought = live.filter(\.isBought).count
        return VStack(spacing: FH.padXS) {
            ProgressView(value: Double(bought), total: Double(total))
                .tint(FH.accent)
            Text("\(bought) von \(total) gekauft")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, FH.pad)
        .padding(.vertical, FH.padXS)
    }

    // MARK: - Celebration

    /// Der eine Freudenmoment, wenn alles eingekauft ist. Blockiert keine Taps.
    private var celebration: some View {
        ZStack {
            Color.black.opacity(0.12)
                .ignoresSafeArea()
            VStack(spacing: FH.padSM) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(FH.accent)
                    .symbolEffect(.bounce, options: .repeat(2), value: celebrate)
                Text("Alles eingekauft!")
                    .font(.headline)
                Text("Nur noch ins Lager damit.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, FH.pad * 2)
            .padding(.vertical, FH.pad * 1.5)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    /// Abhaken. Nur wenn damit der LETZTE offene Eintrag erledigt ist, wird gefeiert –
    /// Löschen oder „Ins Lager“ per Wischen lösen nichts aus.
    private func markBought(_ entry: ShoppingEntry) {
        guard entry.fhIsAlive else { return }
        let id = entry.persistentModelID
        let othersOpen = liveEntries.contains { !$0.isBought && $0.persistentModelID != id }
        withAnimation(FH.anim) {
            ListOps.setBought(entry, true, context: context)
        }
        if !othersOpen {
            startCelebration()
        }
    }

    private func startCelebration() {
        guard !celebrate else { return }
        withAnimation(FH.animSpring) { celebrate = true }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(FH.anim) { celebrate = false }
        }
    }

    // MARK: - Inhalt

    @ViewBuilder private var content: some View {
        if liveEntries.isEmpty {
            // Leere Liste: Hinweis mittig. Scrollbar, damit er auf kleinen Geräten
            // mit offener Tastatur nicht abgeschnitten wird.
            GeometryReader { proxy in
                ScrollView {
                    EmptyStateView(
                        symbol: "cart",
                        title: "Liste ist leer",
                        subtitle: "Einfach unten den nächsten Artikel eintippen.",
                        actionTitle: addFocused ? nil : "Jetzt eintippen",
                        action: { addFocused = true }
                    )
                    .padding(.horizontal, FH.pad)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
            .background(Color.fhGroupedBackground)
        } else {
            List {
                ForEach(openZoneGroups) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            ListOpenRow(
                                entry: entry,
                                onToggle: { markBought(entry) },
                                onEdit: { editingEntry = entry }
                            )
                            .swipeActions(edge: .leading) {
                                Button {
                                    stockIn(entry)
                                } label: {
                                    Label("Ins Lager", systemImage: "archivebox")
                                }
                                .tint(FH.accent)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    remove(entry)
                                } label: {
                                    Label("Löschen", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        if let zone = group.zone {
                            ZoneBadge(zone: zone, showName: true)
                        } else {
                            otherZonesBadge
                        }
                    }
                }

                let bought = liveEntries.filter(\.isBought).sorted { $0.addedAt < $1.addedAt }
                if !bought.isEmpty {
                    Section("Gekauft – noch ins Lager") {
                        ForEach(bought) { entry in
                            ListBoughtRow(
                                entry: entry,
                                onStockIn: { stockIn(entry) },
                                onDelete: { remove(entry) },
                                onEdit: { editingEntry = entry }
                            )
                        }
                        if bought.count > 1 {
                            Button {
                                stockInAll(bought)
                            } label: {
                                Label("Gekauftes komplett ins Lager", systemImage: "archivebox.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                            }
                            .buttonStyle(.borderedProminent)
                            .listRowInsets(EdgeInsets())
                        }
                    }
                }
            }
            .fhInsetStyle()
            .scrollDismissesKeyboard(.interactively)
            // Eingabezeile rechnet der safeAreaInset ein; hier nur Platz für den FAB.
            .fhBottomScrollInset(FH.fabScrollClearance)
        }
    }

    /// Kopf der letzten Gruppe: Einträge aus ausgeblendeten Lagerorten.
    private var otherZonesBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "tray")
            Text("Weitere")
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.secondary.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Weitere, aus ausgeblendeten Lagerorten")
    }

    // MARK: - Datenzugriff

    private struct ZoneGroup: Identifiable {
        /// nil = Sammelgruppe „Weitere“ (ausgeblendete Zonen).
        let zone: Zone?
        let entries: [ShoppingEntry]
        var id: String { zone?.rawValue ?? "weitere" }
    }

    /// Offene Einträge nach sichtbaren Zonen; alles aus ausgeblendeten Zonen kommt
    /// in eine letzte Gruppe – Anzeige, Kopfzeile, Badge und „Liste leeren“ stimmen überein.
    private var openZoneGroups: [ZoneGroup] {
        let visible = zoneManager.visibleZones
        let open = liveEntries
            .filter { !$0.isBought }
            .sorted { $0.addedAt < $1.addedAt }
        var groups: [ZoneGroup] = visible.compactMap { zone in
            let items = open.filter { $0.zone == zone }
            return items.isEmpty ? nil : ZoneGroup(zone: zone, entries: items)
        }
        let others = open.filter { !visible.contains($0.zone) }
        if !others.isEmpty {
            groups.append(ZoneGroup(zone: nil, entries: others))
        }
        return groups
    }

    private func stockIn(_ entry: ShoppingEntry) {
        guard entry.fhIsAlive else { return }
        withAnimation(FH.anim) {
            ListOps.stockIn(entry, context: context)
        }
    }

    private func remove(_ entry: ShoppingEntry) {
        guard entry.fhIsAlive else { return }
        withAnimation(FH.anim) {
            ListOps.remove(entry, context: context)
        }
    }

    private func clearList() {
        let all = liveEntries
        withAnimation(FH.anim) {
            for entry in all {
                ListOps.remove(entry, context: context)
            }
        }
    }

    private func stockInAll(_ bought: [ShoppingEntry]) {
        withAnimation(FH.anim) {
            for entry in bought where entry.fhIsAlive {
                ListOps.stockIn(entry, context: context)
            }
        }
    }
}

// MARK: - Offene Zeile

/// Reine Anzeige-Zeile: Werte werden beim Erzeugen kopiert, der `body` liest das
/// SwiftData-Objekt nie (es kann während der Lösch-Animation schon weg sein).
private struct ListOpenRow: View {
    let name: String
    let amountText: String
    let symbol: String
    let onToggle: () -> Void
    let onEdit: () -> Void

    init(entry: ShoppingEntry, onToggle: @escaping () -> Void, onEdit: @escaping () -> Void) {
        name = entry.displayName
        amountText = "\(FHAmount.string(entry.amount)) \(entry.unit)"
        symbol = entry.item?.systemSymbol ?? "cart"
        self.onToggle = onToggle
        self.onEdit = onEdit
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: "circle")
                    .font(.system(size: 30, weight: .thin))
                    .foregroundStyle(FH.accent.opacity(0.8))
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("\(name) abhaken")
            .accessibilityIdentifier("shoppingList.toggle.\(name)")

            // Antippen des Textes öffnet das Bearbeiten-Blatt.
            Button(action: onEdit) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                        HStack(spacing: 4) {
                            Text(amountText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Image(systemName: symbol)
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("\(name), \(amountText)")
            .accessibilityHint("Öffnet die Bearbeitung")
            .accessibilityIdentifier("shoppingList.row.\(name)")
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Gekaufte Zeile

private struct ListBoughtRow: View {
    let name: String
    let amountText: String
    let onStockIn: () -> Void
    let onDelete: () -> Void
    let onEdit: () -> Void

    init(
        entry: ShoppingEntry,
        onStockIn: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        onEdit: @escaping () -> Void
    ) {
        name = entry.displayName
        amountText = "\(FHAmount.string(entry.amount)) \(entry.unit)"
        self.onStockIn = onStockIn
        self.onDelete = onDelete
        self.onEdit = onEdit
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onEdit) {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(FH.accent)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .strikethrough()
                            .lineLimit(2)
                        Text(amountText)
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("\(name), \(amountText), gekauft")
            .accessibilityHint("Öffnet die Bearbeitung")
            .accessibilityIdentifier("shoppingList.boughtRow.\(name)")

            Button(action: onStockIn) {
                Text("Ins Lager")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(FH.accent.opacity(0.12), in: Capsule())
                    .foregroundStyle(FH.accent)
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("\(name) ins Lager legen")
            .accessibilityIdentifier("shoppingList.stockIn.\(name)")

            Button(action: onDelete) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("\(name) löschen")
            .accessibilityIdentifier("shoppingList.delete.\(name)")
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Bearbeitungsblatt

/// Menge/Einheit eines Listeneintrags ändern, ins Lager legen oder löschen.
/// Startwerte werden im `init` kopiert; der `body` liest `entry` nie, denn
/// „Ins Lager“/„Löschen“ entfernen das Objekt, während das Blatt noch ausblendet.
private struct ListEntryEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let entry: ShoppingEntry
    private let title: String
    private let originalUnit: String

    @State private var amount: Double
    @State private var unit: String

    init(entry: ShoppingEntry) {
        self.entry = entry
        let alive = entry.fhIsAlive
        title = alive ? entry.displayName : ""
        originalUnit = alive ? entry.unit : "Stück"
        _amount = State(initialValue: alive ? entry.amount : 1)
        _unit = State(initialValue: alive ? entry.unit : "Stück")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Menge") {
                    AmountStepper(amount: $amount, unit: unit)
                    UnitPicker(selection: $unit, keeping: originalUnit)
                }

                Section {
                    Button {
                        dismiss()
                        guard entry.fhIsAlive else { return }
                        applyChanges()
                        withAnimation(FH.anim) {
                            ListOps.stockIn(entry, context: context)
                        }
                    } label: {
                        Label("Ins Lager legen", systemImage: "archivebox.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())

                    Button("Löschen", role: .destructive) {
                        dismiss()
                        guard entry.fhIsAlive else { return }
                        withAnimation(FH.anim) {
                            ListOps.remove(entry, context: context)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .onChange(of: unit) { _, newUnit in
                amount = AmountStepper.clamped(amount, unit: newUnit)
            }
            .navigationTitle(title)
            .fhTitleMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        dismiss()
                        guard entry.fhIsAlive else { return }
                        applyChanges()
                        context.fhSave()
                    }
                    .fontWeight(.semibold)
                    .disabled(amount <= 0)
                }
            }
        }
    }

    /// Menge/Einheit übernehmen (ohne Save – der folgende Aufruf speichert).
    private func applyChanges() {
        guard amount > 0 else { return }
        entry.amount = amount
        entry.unit = unit
    }
}
