import SwiftUI
import SwiftData

/// Das zentrale "Was brauchst du?"-Blatt: ein Textfeld mit Autovervollständigung,
/// dann Menge/Einheit/Zone und unten der Ziel-Knopf (Lager oder Einkaufsliste).
/// Nutzung:
///   .sheet(isPresented: $showAdd) {
///       QuickAddItemSheet(destination: .inventory(zone: .fridge))
///       // bzw. QuickAddItemSheet(destination: .shoppingList)
///   }
/// ⚠️ Stabile API – Signaturen nicht ändern.
struct QuickAddItemSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let destination: QuickAddDestination

    @State private var query = ""
    @State private var matches: [Item] = []
    @State private var selected: Item?
    @State private var amount: Double = 1
    @State private var unit = "Stück"
    /// Ziel-Lagerort. Mit aktivem Zonen-Filter im Vorrat damit vorbelegt –
    /// danach gilt, was im Picker steht.
    @State private var zone: Zone
    @State private var hasBestBefore = false
    @State private var bestBefore = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
    @FocusState private var nameFocused: Bool

    init(destination: QuickAddDestination) {
        self.destination = destination
        var initial = Zone.pantry
        if case .inventory(let fixed?) = destination { initial = fixed }
        _zone = State(initialValue: ZoneManager.shared.resolve(initial))
    }

    private var isInventory: Bool {
        if case .inventory = destination { return true }
        return false
    }

    /// Im Vorrat gewählter Zonen-Filter (nil = „Alle“ bzw. Einkaufsliste).
    private var fixedZone: Zone? {
        if case .inventory(let fixed) = destination { return fixed }
        return nil
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canCommit: Bool { !trimmedQuery.isEmpty && amount > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Artikel (z. B. Milch)", text: $query)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .accessibilityIdentifier("quickAdd.name")
                        .onChange(of: query) { _, new in
                            // Text wurde gerade durch Antippen eines Vorschlags gesetzt:
                            // Auswahl behalten, nicht sofort wieder abwählen.
                            if let selected, selected.name == new { return }
                            selected = nil
                            matches = Catalog.autocomplete(new, context: context)
                        }
                    if let selected {
                        LabeledContent("Artikel", value: selected.name)
                    } else if !trimmedQuery.isEmpty {
                        Text("Neuer Artikel: „\(trimmedQuery)“")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Was?")
                }

                if !matches.isEmpty && selected == nil {
                    Section("Vorschläge") {
                        ForEach(matches) { item in
                            Button {
                                pick(item)
                            } label: {
                                HStack {
                                    Label(item.name, systemImage: item.systemSymbol)
                                    Spacer()
                                    if item.isStaple {
                                        Image(systemName: "star.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }

                Section("Menge") {
                    AmountStepper(amount: $amount, unit: unit)
                    UnitPicker(selection: $unit)
                }

                if isInventory {
                    Section("Lagerort") {
                        Picker("Zone", selection: $zone) {
                            ForEach(ZoneManager.shared.visibleZones) { zone in
                                Label(zone.displayName, systemImage: zone.symbol).tag(zone)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()

                        Toggle("Haltbarkeitsdatum", isOn: $hasBestBefore)
                        if hasBestBefore {
                            DatePicker("MHD", selection: $bestBefore, displayedComponents: .date)
                        }
                    }
                }
            }
            .onChange(of: unit) { _, newUnit in
                // Neue Einheit, neue Schrittweite: 1 → 50 g, 500 → 99 Stück.
                amount = AmountStepper.clamped(amount, unit: newUnit)
            }
            .navigationTitle(isInventory ? "In den Vorrat" : "Auf die Einkaufsliste")
            .fhTitleMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .accessibilityIdentifier("quickAdd.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isInventory ? "Hinzufügen" : "Auf die Liste") { commit() }
                        .fontWeight(.semibold)
                        .disabled(!canCommit)
                        .accessibilityIdentifier("quickAdd.commit")
                }
            }
            .onAppear { nameFocused = true }
        }
    }

    private func pick(_ item: Item) {
        // Reihenfolge wichtig: erst `selected`, dann `query` – der onChange-Handler
        // erkennt so die programmatische Änderung.
        selected = item
        query = item.name
        unit = item.defaultUnit
        // Ein aktiver Zonen-Filter hat Vorrang vor der Lieblingszone des Artikels.
        if fixedZone == nil {
            zone = ZoneManager.shared.resolve(item.preferredZone)
        }
        matches = []
    }

    private func commit() {
        guard canCommit else { return }
        let item: Item
        if let selected {
            item = selected
        } else {
            item = Catalog.findOrCreateItem(named: trimmedQuery, unit: unit, zone: zone, context: context)
        }
        switch destination {
        case .inventory:
            _ = Stock.add(
                item: item,
                amount: amount,
                unit: unit,
                zone: zone,
                bestBefore: hasBestBefore ? bestBefore : nil,
                recordPurchase: true,
                context: context
            )
        case .shoppingList:
            _ = ListOps.add(item: item, amount: amount, unit: unit, context: context)
        }
        dismiss()
    }
}
