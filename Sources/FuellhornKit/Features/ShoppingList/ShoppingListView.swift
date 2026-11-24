import SwiftUI
import SwiftData

/// Tab „Einkaufsliste“: oben schnell eintippen, darunter nach Lagerzonen
/// sortierte Punkte mit Anhaken, „Ins Lager“ und gelöschten Gekauft-Resten.
struct ShoppingListView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [ShoppingEntry]
    @ObservedObject private var zoneManager = ZoneManager.shared

    @State private var quickText = ""
    @State private var suggestions: [Item] = []
    @State private var showQuickAdd = false
    @State private var showClearConfirm = false
    @State private var editingID: PersistentIdentifier?
    /// Feiert den Moment, in dem der letzte offene Eintrag abgehakt wird.
    @State private var celebrate = false
    /// Dauerhafte Eingabezeile am Ende der Liste.
    @FocusState private var addFocused: Bool
    @State private var quickUnit = "Stück"
    /// true, sobald die Einheit bewusst gewählt wurde (sonst gilt die Katalog-Standardmenge).
    @State private var unitTouched = false
    /// Kurzes Erfolg-Beben für jeden schnell hinzugefügten Artikel.
    @State private var addedPulse = 0

    /// Anzahl der noch nicht gekauften Einträge – Trigger für die Celebration.
    private var openCount: Int { entries.filter { !$0.isBought }.count }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                headerLine
                if entries.count > 1 {
                    progressBar
                }
                content
            }
            .overlay {
                if celebrate {
                    celebration
                }
            }
            .navigationTitle("Einkaufsliste")
            .overlay(alignment: .bottomTrailing) {
                FabButton(accessibilityLabel: "Neuer Artikel") {
                    showQuickAdd = true
                }
                .padding(.horizontal, FH.pad)
                // Leere Liste: die Eingabekarte sitzt am unteren Rand – der Knopf knapp darüber.
                .padding(.bottom, entries.isEmpty ? FH.fabBottomPad + 64 : FH.fabBottomPad)
            }
            .toolbar {
                ToolbarItem(placement: .fhLeading) {
                    Menu {
                        Button("Liste leeren", role: .destructive) {
                            showClearConfirm = true
                        }
                        .disabled(entries.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Mehr")
                }
            }
            .sheet(isPresented: $showQuickAdd) {
                QuickAddItemSheet(destination: .shoppingList)
            }
            .confirmationDialog(
                "Wirklich die ganze Liste löschen?",
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button("Liste leeren", role: .destructive) { clearList() }
                Button("Abbrechen", role: .cancel) {}
            }
            .onChange(of: openCount) { old, new in
                // Genau ein Moment: der letzte offene Eintrag wurde abgehakt.
                guard old > 0, new == 0, !entries.isEmpty, !celebrate else { return }
                withAnimation(FH.animSpring) { celebrate = true }
                Task {
                    try? await Task.sleep(for: .seconds(1.8))
                    withAnimation(FH.anim) { celebrate = false }
                }
            }
            .sensoryFeedback(.success, trigger: celebrate)
        }
    }

    // MARK: - Schnelleingabe als dauerhafte Liste-Zeile

    /// Sieht aus wie ein Listeintrag, nur leer: antippen, eintippen, Enter –
    /// der Artikel ist drin und das Feld sofort wieder bereit für den nächsten.
    private var adderRowContent: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 26))
                .foregroundStyle(FH.accent)
                .symbolEffect(.bounce, value: addedPulse)
                .accessibilityHidden(true)
            TextField("Nächsten Artikel eintippen …", text: $quickText)
                .font(.system(size: 17, weight: .medium))
                .focused($addFocused)
                .submitLabel(.done)
                .onSubmit(quickAdd)
                .onChange(of: quickText) { _, new in
                    suggestions = Catalog.autocomplete(new, context: context, limit: 4)
                }
                .accessibilityLabel("Nächsten Artikel eintippen")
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
        .contentShape(Rectangle())
        .sensoryFeedback(.success, trigger: addedPulse)
    }

    /// Als letzte Zeile in der Listen-Karte.
    private var adderRow: some View {
        adderRowContent
            .padding(.vertical, 4)
    }

    /// Dieselbe Zeile als frei stehende Karte – unter dem leeren Zustand.
    private var adderCard: some View {
        adderRowContent
            .padding(12)
            .background(FH.cardBackground, in: RoundedRectangle(cornerRadius: FH.cardRadius, style: .continuous))
    }

    /// Mini-Auswahl für Stück/Einheit – wird nur übernommen, wenn man sie bewusst antippt.
    private var unitMenu: some View {
        Menu {
            Picker("Einheit", selection: $quickUnit) {
                ForEach(UnitPresets.all, id: \.self) { unit in
                    Text(unit).tag(unit)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 3) {
                Text(quickUnit)
                    .font(.system(size: 13, weight: .semibold))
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
        .onChange(of: quickUnit) { _, _ in unitTouched = true }
        .accessibilityLabel("Einheit wählen, aktuell \(quickUnit)")
    }

    /// Katalogvorschläge direkt über der Eingabezeile.
    @ViewBuilder
    private var suggestionRows: some View {
        if !suggestions.isEmpty, !quickText.isEmpty {
            ForEach(suggestions) { item in
                Button {
                    addToList(item, amount: 1, unit: unitTouched ? quickUnit : item.defaultUnit)
                    quickText = ""
                    suggestions = []
                    addedPulse += 1
                    addFocused = true
                } label: {
                    HStack {
                        Label(item.name, systemImage: item.systemSymbol)
                            .foregroundStyle(.primary)
                        Spacer()
                        ZoneBadge(zone: item.preferredZone)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.fhPressable)
                .transition(.opacity)
            }
        }
    }

    /// Kein Treffer ausgewählt: Text als neuen Artikel anlegen und sofort ab in die Zone.
    private func quickAdd() {
        let text = quickText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let exact = suggestions.first(where: { $0.name.lowercased() == text.lowercased() }) {
            addToList(exact, amount: 1, unit: unitTouched ? quickUnit : exact.defaultUnit)
        } else {
            let item = Catalog.findOrCreateItem(named: text, context: context)
            addToList(item, amount: 1, unit: unitTouched ? quickUnit : item.defaultUnit)
        }
        quickText = ""
        suggestions = []
        unitTouched = false
        quickUnit = "Stück"
        addedPulse += 1
        addFocused = true
    }

    // MARK: - Kopfzeile

    private var headerLine: some View {
        let open = entries.filter { !$0.isBought }.count
        let bought = entries.filter(\.isBought).count
        return HStack {
            Text(open == 1 ? "Noch 1 Artikel" : "Noch \(open) Artikel")
                .font(.headline)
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
        let total = entries.count
        let bought = entries.filter(\.isBought).count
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

    /// Der eine Freudenmoment, wenn alles eingekauft ist.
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

    // MARK: - Inhalt

    @ViewBuilder private var content: some View {
        if entries.isEmpty {
            // Leere Liste: Hinweis mittig, die Eingabekarte fest am unteren Rand –
            // nicht halbhoch über dem Bildschirm verteilt.
            VStack(spacing: 0) {
                Spacer(minLength: 24)
                EmptyStateView(
                    symbol: "cart",
                    title: "Liste ist leer",
                    subtitle: "Einfach unten den nächsten Artikel eintippen.",
                    actionTitle: "Jetzt eintippen",
                    action: { addFocused = true }
                )
                Spacer(minLength: 24)
                adderCard
                    .padding(.horizontal, FH.pad)
                    .padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.fhGroupedBackground)
        } else {
            List {
                ForEach(openZoneGroups) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            ListOpenRow(entry: entry)
                                .swipeActions(edge: .leading) {
                                    Button {
                                        withAnimation(FH.anim) {
                                            ListOps.stockIn(entry, context: context)
                                        }
                                    } label: {
                                        Label("Ins Lager", systemImage: "archivebox")
                                    }
                                    .tint(FH.accent)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        withAnimation(FH.anim) {
                                            ListOps.remove(entry, context: context)
                                        }
                                    } label: {
                                        Label("Löschen", systemImage: "trash")
                                    }
                                }
                                .sheet(isPresented: editBinding(for: entry)) {
                                    ListEntryEditSheet(entry: entry)
                                }
                        }
                    } header: {
                        ZoneBadge(zone: group.zone, showName: true)
                    }
                }

                let bought = entries.filter(\.isBought).sorted { $0.addedAt < $1.addedAt }
                if !bought.isEmpty {
                    Section("Gekauft – noch ins Lager") {
                        ForEach(bought) { entry in
                            ListBoughtRow(entry: entry)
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

                Section {
                    suggestionRows
                    adderRow
                }
            }
            .fhInsetStyle()
            .fhBottomScrollInset(FH.fabBottomPad + 72)
            .animation(FH.anim, value: suggestions)
            .animation(FH.anim, value: quickText)
        }
    }

    // MARK: - Datenzugriff

    private struct ZoneGroup: Identifiable {
        var id: Zone { zone }
        let zone: Zone
        let entries: [ShoppingEntry]
    }

    private var openZoneGroups: [ZoneGroup] {
        let visible = zoneManager.visibleZones
        let open = entries
            .filter { !$0.isBought }
            .sorted { $0.addedAt < $1.addedAt }
        return visible.compactMap { zone in
            let items = open.filter { $0.zone == zone }
            return items.isEmpty ? nil : ZoneGroup(zone: zone, entries: items)
        }
    }

    private func addToList(_ item: Item, amount: Double, unit: String) {
        withAnimation(FH.anim) {
            _ = ListOps.add(item: item, amount: amount, unit: unit, context: context)
        }
    }

    private func clearList() {
        withAnimation(FH.anim) {
            for entry in entries {
                ListOps.remove(entry, context: context)
            }
        }
    }

    private func stockInAll(_ bought: [ShoppingEntry]) {
        withAnimation(FH.anim) {
            for entry in bought {
                ListOps.stockIn(entry, context: context)
            }
            context.fhSave()
        }
    }

    private func editBinding(for entry: ShoppingEntry) -> Binding<Bool> {
        Binding(
            get: { editingID == entry.persistentModelID },
            set: { newValue in
                if newValue { editingID = entry.persistentModelID }
                else if editingID == entry.persistentModelID { editingID = nil }
            }
        )
    }
}

// MARK: - Offene Zeile

private struct ListOpenRow: View {
    var entry: ShoppingEntry
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(FH.anim) {
                    ListOps.setBought(entry, !entry.isBought, context: context)
                }
            } label: {
                Image(systemName: "circle")
                    .font(.system(size: 30, weight: .thin))
                    .foregroundStyle(FH.accent.opacity(0.8))
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("\(entry.displayName) abhaken")

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName)
                    .font(.headline)
                    .lineLimit(2)
                HStack(spacing: 4) {
                    Text("\(FHAmount.string(entry.amount)) \(entry.unit)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Image(systemName: entry.item?.systemSymbol ?? "cart")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }
}

// MARK: - Gekaufte Zeile

private struct ListBoughtRow: View {
    var entry: ShoppingEntry
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 26))
                .foregroundStyle(FH.accent)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .strikethrough()
                    .lineLimit(2)
                Text("\(FHAmount.string(entry.amount)) \(entry.unit)")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 8)

            Button {
                withAnimation(FH.anim) {
                    ListOps.stockIn(entry, context: context)
                }
            } label: {
                Text("Ins Lager")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(FH.accent.opacity(0.12), in: Capsule())
                    .foregroundStyle(FH.accent)
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("\(entry.displayName) ins Lager legen")

            Button {
                withAnimation(FH.anim) {
                    ListOps.remove(entry, context: context)
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("\(entry.displayName) löschen")
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Bearbeitungsblatt

private struct ListEntryEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var entry: ShoppingEntry

    @State private var amount: Double = 1
    @State private var unit: String = "Stück"

    var body: some View {
        NavigationStack {
            Form {
                Section("Menge") {
                    AmountStepper(amount: $amount, unit: unit)
                    Picker("Einheit", selection: $unit) {
                        ForEach(UnitPresets.all, id: \.self) { Text($0).tag($0) }
                    }
                }

                Section {
                    Button {
                        entry.amount = amount
                        entry.unit = unit
                        context.fhSave()
                        withAnimation(FH.anim) {
                            ListOps.stockIn(entry, context: context)
                        }
                        dismiss()
                    } label: {
                        Label("Ins Lager legen", systemImage: "archivebox.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())

                    Button("Löschen", role: .destructive) {
                        withAnimation(FH.anim) {
                            ListOps.remove(entry, context: context)
                        }
                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(entry.displayName)
            .fhTitleMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") {
                        entry.amount = amount
                        entry.unit = unit
                        context.fhSave()
                        dismiss()
                    }
                }
            }
            .onAppear {
                amount = entry.amount
                unit = entry.unit
            }
        }
    }
}
