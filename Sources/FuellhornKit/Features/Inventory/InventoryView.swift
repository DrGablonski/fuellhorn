import SwiftUI
import SwiftData

/// Tab „Vorrat“: der komplette Lagerbestand, nach Zonen sortiert,
/// mit sofortigen −/+-Knöpfchen und MHD-Warnung.
struct InventoryView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [InventoryEntry]
    @ObservedObject private var zoneManager = ZoneManager.shared

    /// nil = „Alle Zonen“
    @State private var selectedZone: Zone?
    @State private var search = ""
    @State private var showQuickAdd = false
    /// Eintrag, dessen Bearbeitungsblatt offen ist – EIN Blatt für die ganze Liste.
    @State private var editingEntry: InventoryEntry?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                InvZoneFilterBar(selected: $selectedZone, visible: zoneManager.visibleZones)
                headerLine
                content
            }
            .navigationTitle("Vorrat")
            .overlay(alignment: .bottomTrailing) {
                FabButton(accessibilityLabel: "Etwas in den Vorrat legen") {
                    showQuickAdd = true
                }
                .accessibilityIdentifier("inventory.add")
                .padding(.horizontal, FH.pad)
                .padding(.bottom, FH.fabBottomPad)
            }
            .sheet(isPresented: $showQuickAdd) {
                QuickAddItemSheet(destination: .inventory(zone: selectedZone))
            }
            .sheet(item: $editingEntry) { entry in
                InvEntryEditSheet(entry: entry)
            }
            .searchable(text: $search, prompt: "Suchen …")
            // Filter auf eine inzwischen ausgeblendete Zone zurücksetzen –
            // sonst bliebe die Liste leer, ohne sichtbaren Chip zum Abwählen.
            .onChange(of: zoneManager.visibleZones) { _, visible in
                if let selectedZone, !visible.contains(selectedZone) { self.selectedZone = nil }
            }
        }
    }

    // MARK: - Inhalt

    @ViewBuilder private var content: some View {
        let shown = filteredEntries
        if shown.isEmpty {
            List {
                Section {
                    if search.isEmpty {
                        EmptyStateView(
                            symbol: "archivebox",
                            title: "Noch nichts im Vorrat",
                            subtitle: "Milch, Klopapier, Obst – was du zu Hause hast, kommt hier hin.",
                            actionTitle: "Etwas einräumen"
                        ) { showQuickAdd = true }
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    } else {
                        EmptyStateView(
                            symbol: "magnifyingglass",
                            title: "Nichts gefunden",
                            subtitle: "Für „\(search)“ gibt es keinen Treffer im Vorrat.",
                            actionTitle: "Trotzdem etwas einräumen"
                        ) { showQuickAdd = true }
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .fhInsetStyle()
            .fhBottomScrollInset(FH.fabScrollClearance + FH.pad)
        } else {
            List {
                ForEach(zoneGroups(in: shown)) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            InvEntryRow(
                                entry: entry,
                                onIncrease: { change(entry, by: +1) },
                                onDecrease: { change(entry, by: -1) },
                                onEdit: { editingEntry = entry }
                            )
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    withAnimation(FH.anim) {
                                        Stock.remove(entry, context: context)
                                    }
                                } label: {
                                    Label("Entfernen", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        HStack {
                            ZoneBadge(zone: group.zone, showName: true)
                            Spacer()
                            Text("\(group.entries.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .fhInsetStyle()
            .animation(FH.anim, value: shown.map(\.persistentModelID))
            .fhBottomScrollInset(FH.fabScrollClearance + FH.pad)
        }
    }

    /// Kopfzeile: „12 Artikel · 3 laufen bald ab“
    private var headerLine: some View {
        let all = filteredEntries
        let soon = all.filter { entry in
            guard let best = entry.bestBefore else { return false }
            let d = FHDate.daysUntil(best)
            return d >= 0 && d <= 3
        }.count
        return HStack {
            Text("\(all.count) \(all.count == 1 ? "Artikel" : "Artikel")")
                .foregroundStyle(.secondary)
            if soon > 0 {
                Text("· \(soon) \(soon == 1 ? "läuft" : "laufen") bald ab")
                    .foregroundStyle(FH.warning)
            }
            Spacer()
        }
        .font(.subheadline)
        .padding(.horizontal, FH.pad)
        .padding(.vertical, 6)
    }

    // MARK: - Filterung

    private var filteredEntries: [InventoryEntry] {
        let visible = Set(zoneManager.visibleZones)
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return entries
            .filter { entry in
                // Gerade gelöschte Objekte nicht mehr anfassen (SwiftData-Absturzgefahr).
                guard entry.fhIsAlive, visible.contains(entry.zone) else { return false }
                if let selectedZone, entry.zone != selectedZone { return false }
                if !q.isEmpty {
                    let name = entry.displayName.lowercased()
                    let aliases = entry.item?.aliases ?? []
                    if !name.contains(q), !aliases.contains(where: { $0.lowercased().contains(q) }) {
                        return false
                    }
                }
                return true
            }
            .sorted { a, b in
                let na = a.displayName.localizedCaseInsensitiveCompare(b.displayName)
                if na != .orderedSame { return na == .orderedAscending }
                return a.createdAt < b.createdAt
            }
    }

    private struct InvZoneGroup: Identifiable {
        var id: Zone { zone }
        let zone: Zone
        let entries: [InventoryEntry]
    }

    private func zoneGroups(in list: [InventoryEntry]) -> [InvZoneGroup] {
        zoneManager.visibleZones.compactMap { zone in
            let items = list.filter { $0.zone == zone }
            return items.isEmpty ? nil : InvZoneGroup(zone: zone, entries: items)
        }
    }

    /// ± in der Zeile: eine Schrittweite der Einheit (1 Stück, 50 g, 1/2 kg).
    /// Ändert genau DIESEN Eintrag (nicht `Stock.add`, das bei abweichendem MHD
    /// oder Demo-Einträgen einen neuen Eintrag anlegen würde).
    /// Alle Werte werden vor dem Schreiben gelesen – nach einem Löschen fasst
    /// diese Funktion das Objekt nicht mehr an.
    private func change(_ entry: InventoryEntry, by direction: Double) {
        guard entry.fhIsAlive else { return }
        let step = UnitPresets.step(for: entry.unit)
        let newAmount = ((entry.amount + direction * step) * 1000).rounded() / 1000
        withAnimation(FH.anim) {
            Stock.setAmount(entry, amount: newAmount, context: context)
        }
    }
}

// MARK: - Zonen-Filterleiste

private struct InvZoneFilterBar: View {
    @Binding var selected: Zone?
    var visible: [Zone]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: FH.padSM) {
                chip(title: "Alle", symbol: "square.grid.2x2", zone: nil)
                ForEach(visible) { zone in
                    chip(title: zone.displayName, symbol: zone.symbol, zone: zone)
                }
            }
            .padding(.horizontal, FH.pad)
            .padding(.vertical, 8)
        }
    }

    private func chip(title: String, symbol: String, zone: Zone?) -> some View {
        let isSelected = selected == zone
        let color = zone.map { FH.zoneColor($0) } ?? FH.accent
        return Button {
            selected = zone
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isSelected ? color : color.opacity(0.12), in: Capsule())
                .foregroundStyle(isSelected ? .white : color)
        }
        .buttonStyle(.fhPressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Zeile

/// Reine Anzeige-Zeile: alle Werte werden beim Erzeugen aus dem Modell kopiert,
/// der `body` liest das (evtl. gleich gelöschte) SwiftData-Objekt nie selbst.
private struct InvEntryRow: View {
    let name: String
    let amountText: String
    let bestText: String?
    let expiryColor: Color
    let symbol: String
    let zone: Zone
    let stepText: String
    let onIncrease: () -> Void
    let onDecrease: () -> Void
    let onEdit: () -> Void

    init(
        entry: InventoryEntry,
        onIncrease: @escaping () -> Void,
        onDecrease: @escaping () -> Void,
        onEdit: @escaping () -> Void
    ) {
        name = entry.displayName
        amountText = "\(FHAmount.string(entry.amount)) \(entry.unit)"
        bestText = FHDate.bestBeforeString(entry.bestBefore)
        expiryColor = InvEntryRow.color(forBestBefore: entry.bestBefore)
        symbol = entry.item?.systemSymbol ?? "cart"
        zone = entry.zone
        stepText = "\(FHAmount.string(UnitPresets.step(for: entry.unit))) \(entry.unit)"
        self.onIncrease = onIncrease
        self.onDecrease = onDecrease
        self.onEdit = onEdit
    }

    var body: some View {
        HStack(spacing: 12) {
            // Antippen von Symbol/Name öffnet das Bearbeiten-Blatt; ± bleiben eigene Knöpfe.
            Button(action: onEdit) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(FH.zoneColorSoft(zone))
                            .frame(width: 44, height: 44)
                        Image(systemName: symbol)
                            .font(.system(size: 20))
                            .foregroundStyle(FH.zoneColor(zone))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                        HStack(spacing: 6) {
                            Text(amountText)
                            if let bestText {
                                Text("·")
                                Text(bestText)
                                    .foregroundStyle(expiryColor)
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.fhPressable)
            .accessibilityHint("Öffnet die Bearbeitung")
            .accessibilityIdentifier("inventory.row.\(name)")

            VStack(spacing: 4) {
                Button(action: onIncrease) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 26))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.fhPressable)
                .foregroundStyle(FH.accent)
                .accessibilityLabel("\(stepText) mehr von \(name)")
                .accessibilityIdentifier("inventory.increase.\(name)")

                Button(action: onDecrease) {
                    Image(systemName: "minus.circle")
                        .font(.system(size: 26))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.fhPressable)
                .foregroundStyle(.secondary)
                .accessibilityLabel("\(stepText) weniger von \(name)")
                .accessibilityIdentifier("inventory.decrease.\(name)")
            }
        }
        .padding(.vertical, 4)
    }

    private static func color(forBestBefore bestBefore: Date?) -> Color {
        guard let best = bestBefore else { return .secondary }
        let d = FHDate.daysUntil(best)
        if d <= 1 { return FH.danger }
        if d <= 3 { return FH.warning }
        return .secondary
    }
}

// MARK: - Bearbeitungsblatt

/// Menge, Einheit, Lagerort und MHD eines Vorratseintrags ändern.
/// Startwerte werden im `init` kopiert; der `body` liest `entry` nie, denn
/// `Stock.update` kann den Eintrag beim Zusammenfassen löschen.
private struct InvEntryEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @ObservedObject private var zoneManager = ZoneManager.shared

    let entry: InventoryEntry
    private let title: String
    private let originalUnit: String

    @State private var amount: Double
    @State private var unit: String
    @State private var zone: Zone
    @State private var hasBestBefore: Bool
    @State private var bestBefore: Date

    init(entry: InventoryEntry) {
        self.entry = entry
        let alive = entry.fhIsAlive
        let best = alive ? entry.bestBefore : nil
        title = alive ? entry.displayName : ""
        originalUnit = alive ? entry.unit : "Stück"
        _amount = State(initialValue: alive ? entry.amount : 1)
        _unit = State(initialValue: alive ? entry.unit : "Stück")
        _zone = State(initialValue: ZoneManager.shared.resolve(alive ? entry.zone : .pantry))
        _hasBestBefore = State(initialValue: best != nil)
        _bestBefore = State(initialValue: best
            ?? Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Menge") {
                    AmountStepper(amount: $amount, unit: unit)
                    UnitPicker(selection: $unit, keeping: originalUnit)
                }

                Section("Lagerort") {
                    Picker("Zone", selection: $zone) {
                        ForEach(zoneManager.visibleZones) { z in
                            Label(z.displayName, systemImage: z.symbol).tag(z)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section {
                    Toggle("Haltbarkeitsdatum", isOn: $hasBestBefore)
                    if hasBestBefore {
                        DatePicker("MHD", selection: $bestBefore, displayedComponents: .date)
                    }
                } footer: {
                    Text("Schalter aus = kein Haltbarkeitsdatum.")
                }

                Section {
                    Button("Aus dem Vorrat entfernen", role: .destructive) {
                        dismiss()
                        guard entry.fhIsAlive else { return }
                        withAnimation(FH.anim) {
                            Stock.remove(entry, context: context)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("inventoryEdit.delete")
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
                        .accessibilityIdentifier("inventoryEdit.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .fontWeight(.semibold)
                        .disabled(amount <= 0)
                        .accessibilityIdentifier("inventoryEdit.save")
                }
            }
        }
    }

    private func save() {
        dismiss()
        guard entry.fhIsAlive else { return }
        withAnimation(FH.anim) {
            _ = Stock.update(
                entry,
                amount: amount,
                unit: unit,
                zone: zone,
                bestBefore: hasBestBefore ? bestBefore : nil,
                context: context
            )
        }
    }
}
