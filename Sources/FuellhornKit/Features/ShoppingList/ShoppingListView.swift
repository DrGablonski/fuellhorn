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

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                quickInput
                headerLine
                content
            }
            .navigationTitle("Einkaufsliste")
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
                ToolbarItem(placement: .fhTrailing) {
                    Button {
                        showQuickAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Neuer Artikel")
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
        }
    }

    // MARK: - Schnelleingabe

    private var quickInput: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Was brauchst du?", text: $quickText)
                    .font(.body)
                    .submitLabel(.done)
                    .onSubmit { commitTyped() }
                if !quickText.isEmpty {
                    Button {
                        quickText = ""
                        suggestions = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(FH.cardBackground, in: RoundedRectangle(cornerRadius: FH.cardRadius, style: .continuous))
            .padding(.horizontal, FH.pad)
            .padding(.top, 6)
            .onChange(of: quickText) { _, new in
                suggestions = Catalog.autocomplete(new, context: context, limit: 4)
            }

            if !suggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(suggestions) { item in
                        Button {
                            addToList(item, amount: 1, unit: item.defaultUnit)
                            quickText = ""
                            suggestions = []
                        } label: {
                            HStack {
                                Label(item.name, systemImage: item.systemSymbol)
                                    .foregroundStyle(.primary)
                                Spacer()
                                ZoneBadge(zone: item.preferredZone)
                            }
                            .padding(.horizontal, FH.pad)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if item != suggestions.last {
                            Divider().padding(.leading, FH.pad)
                        }
                    }
                }
                .background(FH.cardBackground, in: RoundedRectangle(cornerRadius: FH.cardRadius, style: .continuous))
                .padding(.horizontal, FH.pad)
                .padding(.top, 6)
                .transition(.opacity)
            }
        }
        .animation(.default, value: suggestions)
    }

    /// Kein Treffer ausgewählt: Text als neuen Artikel anlegen.
    private func commitTyped() {
        let text = quickText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let exact = suggestions.first(where: { $0.name.lowercased() == text.lowercased() }) {
            addToList(exact, amount: 1, unit: exact.defaultUnit)
        } else {
            let item = Catalog.findOrCreateItem(named: text, context: context)
            addToList(item, amount: 1, unit: item.defaultUnit)
        }
        quickText = ""
        suggestions = []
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

    // MARK: - Inhalt

    @ViewBuilder private var content: some View {
        if entries.isEmpty {
            List {
                Section {
                    EmptyStateView(
                        symbol: "cart",
                        title: "Liste ist leer",
                        subtitle: "Tippe oben auf + oder gib ein, was du brauchst."
                    )
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
            .fhInsetStyle()
        } else {
            List {
                ForEach(openZoneGroups) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            ListOpenRow(entry: entry)
                                .swipeActions(edge: .leading) {
                                    Button {
                                        ListOps.stockIn(entry, context: context)
                                    } label: {
                                        Label("Ins Lager", systemImage: "archivebox")
                                    }
                                    .tint(FH.accent)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        ListOps.remove(entry, context: context)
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
            }
            .fhInsetStyle()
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
        _ = ListOps.add(item: item, amount: amount, unit: unit, context: context)
    }

    private func clearList() {
        for entry in entries {
            ListOps.remove(entry, context: context)
        }
    }

    private func stockInAll(_ bought: [ShoppingEntry]) {
        for entry in bought {
            ListOps.stockIn(entry, context: context)
        }
        try? context.save()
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
                ListOps.setBought(entry, !entry.isBought, context: context)
            } label: {
                Image(systemName: "circle")
                    .font(.system(size: 30, weight: .thin))
                    .foregroundStyle(FH.accent.opacity(0.8))
            }
            .buttonStyle(.plain)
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
                ListOps.stockIn(entry, context: context)
            } label: {
                Text("Ins Lager")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(FH.accent.opacity(0.12), in: Capsule())
                    .foregroundStyle(FH.accent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(entry.displayName) ins Lager legen")

            Button {
                ListOps.remove(entry, context: context)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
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
                        try? context.save()
                        ListOps.stockIn(entry, context: context)
                        dismiss()
                    } label: {
                        Label("Ins Lager legen", systemImage: "archivebox.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())

                    Button("Löschen", role: .destructive) {
                        ListOps.remove(entry, context: context)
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
                        try? context.save()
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
