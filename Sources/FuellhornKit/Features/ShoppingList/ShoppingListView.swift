import SwiftUI
import SwiftData

/// Tab „Einkaufsliste“: nach Lagerzonen sortierte Punkte mit Abhaken, „In den Vorrat“
/// und Gekauft-Resten. Unten am Rand sitzt dauerhaft die Eingabezeile: antippen,
/// eintippen, Enter – und gleich der nächste Artikel. Einträge, deren Zone
/// ausgeblendet ist, stehen in der letzten Gruppe „Weitere“.
struct ShoppingListView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [ShoppingEntry]
    @ObservedObject private var zoneManager = ZoneManager.shared

    @State private var showClearConfirm = false
    /// Eintrag, dessen Bearbeitungsblatt offen ist – EIN Blatt für die ganze Liste.
    @State private var editingEntry: ShoppingEntry?
    /// Feiert den Moment, in dem der letzte offene Eintrag abgehakt wird.
    @State private var celebrate = false
    /// Nur Einträge, die noch existieren – gerade gelöschte Objekte nicht mehr anfassen.
    private var liveEntries: [ShoppingEntry] { entries.filter { $0.fhIsAlive } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !liveEntries.isEmpty {
                    headerLine
                }
                content
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ItemInputBar(destination: .shoppingList)
            }
            .overlay {
                if celebrate {
                    celebration
                        .allowsHitTesting(false)
                }
            }
            .navigationTitle("Einkaufsliste")
            .sheet(item: $editingEntry) { entry in
                ListEntryEditSheet(entry: entry)
            }
            // Nur beim Übergang auf true – nicht noch einmal beim Ausblenden.
            .sensoryFeedback(.success, trigger: celebrate) { old, new in !old && new }
        }
    }

    private var headerLine: some View {
        let total = liveEntries.count
        let bought = liveEntries.filter(\.isBought).count
        return VStack(spacing: FH.padSM) {
            HStack {
                Text(total == bought ? "Alles gekauft" : "Noch \(total - bought) Artikel")
                    .font(.headline)
                    .accessibilityIdentifier("shoppingList.openCount")
                Spacer()
                if bought > 0 && bought < total {
                    Text("\(bought) gekauft")
                        .font(.subheadline)
                        .foregroundStyle(FH.accent)
                }
            }
            if total > 1 {
                ProgressView(value: Double(bought), total: Double(total))
                    .accessibilityLabel("Einkaufsfortschritt")
            }
        }
        .padding(.horizontal, FH.pad)
        .padding(.vertical, FH.padSM)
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
                Text("Nur noch in den Vorrat damit.")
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
    /// Löschen oder „In den Vorrat“ per Wischen lösen nichts aus.
    private func markBought(_ entry: ShoppingEntry) {
        guard entry.fhIsAlive else { return }
        let id = entry.persistentModelID
        let othersOpen = liveEntries.contains { !$0.isBought && $0.persistentModelID != id }
        withAnimation(FH.anim) {
            ListOps.setBought(entry, true, context: context)
        }
        if !othersOpen && entry.isBought {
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
            EmptyStateView(
                symbol: "cart",
                title: "Liste ist leer",
                subtitle: "Tippe unten ein, was du einkaufen möchtest."
            )
        } else {
            List {
                ForEach(openZoneGroups) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            row(entry)
                                .swipeActions(edge: .leading) {
                                    Button {
                                        stockIn(entry)
                                    } label: {
                                        Label("In den Vorrat", systemImage: "archivebox")
                                    }
                                    .tint(FH.accent)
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
                    Section("Gekauft") {
                        ForEach(bought) { entry in
                            row(entry)
                        }
                        if bought.count > 1 {
                            Button {
                                stockInAll(bought)
                            } label: {
                                Label("Alles in den Vorrat", systemImage: "archivebox.fill")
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
                    Button("Liste leeren", role: .destructive) {
                        showClearConfirm = true
                    }
                    .accessibilityIdentifier("shoppingList.clear")
                    .alert(
                        "Alle Artikel von der Einkaufsliste entfernen?",
                        isPresented: $showClearConfirm
                    ) {
                        Button("Alle entfernen", role: .destructive) { clearList() }
                        Button("Abbrechen", role: .cancel) {}
                    }
                }
            }
            .fhInsetStyle()
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func row(_ entry: ShoppingEntry) -> some View {
        ShoppingRow(
            entry: entry,
            onToggle: {
                guard entry.fhIsAlive else { return }
                if entry.isBought {
                    withAnimation(FH.anim) {
                        celebrate = false
                        ListOps.setBought(entry, false, context: context)
                    }
                } else {
                    markBought(entry)
                }
            },
            onEdit: { editingEntry = entry },
            onStockIn: { stockIn(entry) }
        )
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                remove(entry)
            } label: {
                Label("Entfernen", systemImage: "trash")
            }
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
            ListOps.removeAll(all, context: context)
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

// MARK: - Offene und gekaufte Artikel

/// Nur Anzeigewerte kopieren, damit die Zeile während einer Löschanimation sicher bleibt.
private struct ShoppingRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let name: String
    let amountText: String
    let bought: Bool
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onStockIn: () -> Void

    init(entry: ShoppingEntry, onToggle: @escaping () -> Void, onEdit: @escaping () -> Void,
         onStockIn: @escaping () -> Void) {
        name = entry.displayName
        amountText = "\(FHAmount.string(entry.amount)) \(entry.unit)"
        bought = entry.isBought
        self.onToggle = onToggle
        self.onEdit = onEdit
        self.onStockIn = onStockIn
    }

    var body: some View {
        HStack(spacing: FH.padSM) {
            Button(action: onToggle) {
                Image(systemName: bought ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 28))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .foregroundStyle(FH.accent)
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel(bought ? "\(name) wieder öffnen" : "\(name) abhaken")
            .accessibilityIdentifier("shoppingList.toggle.\(name)")
            .accessibilityAddTraits(bought ? .isSelected : [])

            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: FH.padSM))
                : AnyLayout(HStackLayout(spacing: FH.padSM))
            layout {
                if bought {
                    details.accessibilityIdentifier("shoppingList.boughtRow.\(name)")
                    Button("In den Vorrat", action: onStockIn)
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .accessibilityLabel("\(name) in den Vorrat legen")
                        .accessibilityIdentifier("shoppingList.stockIn.\(name)")
                } else {
                    details.accessibilityIdentifier("shoppingList.row.\(name)")
                }
            }
        }
        .padding(.vertical, FH.padXS)
    }

    private var details: some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.headline)
                    .foregroundStyle(bought ? Color.secondary : Color.primary)
                    .strikethrough(bought)
                    .lineLimit(2)
                Text(amountText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.fhPressable)
        .accessibilityLabel(bought ? "\(name), \(amountText), gekauft" : "\(name), \(amountText)")
        .accessibilityHint("Öffnet die Bearbeitung")
    }
}

// MARK: - Bearbeitungsblatt

/// Menge/Einheit eines Listeneintrags ändern, in den Vorrat legen oder löschen.
/// Startwerte werden im `init` kopiert; der `body` liest `entry` nie, denn
/// „In den Vorrat“/„Von der Liste entfernen“ entfernen das Objekt, während das Blatt noch ausblendet.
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
                        Label("In den Vorrat legen", systemImage: "archivebox.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())

                    Button("Von der Liste entfernen", role: .destructive) {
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
                        .accessibilityIdentifier("shoppingEdit.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        dismiss()
                        guard entry.fhIsAlive else { return }
                        applyChanges()
                        context.fhSave()
                    }
                    .fontWeight(.semibold)
                    .disabled(amount <= 0)
                    .accessibilityIdentifier("shoppingEdit.save")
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
