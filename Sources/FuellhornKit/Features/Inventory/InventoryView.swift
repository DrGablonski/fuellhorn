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
                .padding(.horizontal, FH.pad)
                .padding(.bottom, FH.fabBottomPad)
            }
            .sheet(isPresented: $showQuickAdd) {
                QuickAddItemSheet(destination: .inventory(zone: selectedZone))
            }
            .searchable(text: $search, prompt: "Suchen …")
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
            .fhBottomScrollInset(88)
        } else {
            List {
                ForEach(zoneGroups(in: shown)) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            InvEntryRow(entry: entry)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        Stock.remove(entry, context: context)
                                    } label: {
                                        Label("Entfernen", systemImage: "trash")
                                    }
                                }
                                .sheet(isPresented: editBinding(for: entry)) {
                                    InvEntryEditSheet(entry: entry)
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
            .fhBottomScrollInset(88)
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
                guard visible.contains(entry.zone) else { return false }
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

    private func editBinding(for entry: InventoryEntry) -> Binding<Bool> {
        Binding(
            get: { editingID == entry.persistentModelID },
            set: { newValue in
                if newValue { editingID = entry.persistentModelID }
                else if editingID == entry.persistentModelID { editingID = nil }
            }
        )
    }

    @State private var editingID: PersistentIdentifier?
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

private struct InvEntryRow: View {
    var entry: InventoryEntry
    @Environment(\.modelContext) private var context

    var body: some View {
        let item = entry.item
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(FH.zoneColorSoft(entry.zone))
                    .frame(width: 44, height: 44)
                Image(systemName: item?.systemSymbol ?? "cart")
                    .font(.system(size: 20))
                    .foregroundStyle(FH.zoneColor(entry.zone))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName)
                    .font(.headline)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text("\(FHAmount.string(entry.amount)) \(entry.unit)")
                    if let bestText = FHDate.bestBeforeString(entry.bestBefore) {
                        Text("·")
                        Text(bestText)
                            .foregroundStyle(expiryColor)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(spacing: 4) {
                Button {
                    withAnimation(FH.anim) {
                        Stock.add(item: item, amount: 1, unit: entry.unit, zone: entry.zone, context: context)
                    }
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 26))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.fhPressable)
                .foregroundStyle(FH.accent)
                .disabled(item == nil)
                .accessibilityLabel("Eine Einheit mehr von \(entry.displayName)")

                Button {
                    withAnimation(FH.anim) {
                        Stock.consume(entry, amount: 1, context: context)
                    }
                } label: {
                    Image(systemName: "minus.circle")
                        .font(.system(size: 26))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.fhPressable)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Eine Einheit weniger von \(entry.displayName)")
            }
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    private var expiryColor: Color {
        guard let best = entry.bestBefore else { return .secondary }
        let d = FHDate.daysUntil(best)
        if d <= 1 { return FH.danger }
        if d <= 3 { return FH.warning }
        return .secondary
    }
}

// Erweiterung: Stock.add mit optionalem Item (Zeile ohne Artikel deaktivieren).
private extension Stock {
    static func add(item: Item?, amount: Double, unit: String, zone: Zone, context: ModelContext) {
        guard let item else { return }
        _ = Stock.add(item: item, amount: amount, unit: unit, zone: zone, context: context)
    }
}

// MARK: - Bearbeitungsblatt

private struct InvEntryEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @ObservedObject private var zoneManager = ZoneManager.shared

    var entry: InventoryEntry

    @State private var amount: Double = 1
    @State private var unit: String = "Stück"
    @State private var zone: Zone = .pantry
    @State private var hasBestBefore = false
    @State private var bestBefore = Date.now

    var body: some View {
        NavigationStack {
            Form {
                Section("Menge") {
                    AmountStepper(amount: $amount, unit: unit)
                    Picker("Einheit", selection: $unit) {
                        ForEach(UnitPresets.all, id: \.self) { Text($0).tag($0) }
                    }
                }

                Section("Lagerort") {
                    Picker("Zone", selection: $zone) {
                        ForEach(zoneManager.visibleZones) { z in
                            Label(z.displayName, systemImage: z.symbol).tag(z)
                        }
                    }
                    .pickerStyle(.menu)

                    Toggle("Haltbarkeitsdatum", isOn: $hasBestBefore)
                    if hasBestBefore {
                        DatePicker("MHD", selection: $bestBefore, displayedComponents: .date)
                    }
                }

                Section {
                    Button("Aus dem Vorrat entfernen", role: .destructive) {
                        Stock.remove(entry, context: context)
                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(entry.displayName)
            .fhTitleMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                amount = entry.amount
                unit = entry.unit
                zone = entry.zone
                hasBestBefore = entry.bestBefore != nil
                bestBefore = entry.bestBefore
                    ?? Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
            }
        }
    }

    private func save() {
        entry.unit = unit
        entry.zone = zone
        entry.bestBefore = hasBestBefore ? bestBefore : nil
        entry.updatedAt = .now
        Stock.setAmount(entry, amount: amount, context: context)
        context.fhSave()
        dismiss()
    }
}
