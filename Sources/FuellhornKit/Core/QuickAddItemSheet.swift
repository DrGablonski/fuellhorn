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
    @State private var zone: Zone = .pantry
    @State private var hasBestBefore = false
    @State private var bestBefore = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
    @FocusState private var nameFocused: Bool

    private var isInventory: Bool {
        if case .inventory = destination { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Artikel (z. B. Milch)", text: $query)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onChange(of: query) { _, new in
                            selected = nil
                            matches = Catalog.autocomplete(new, context: context)
                        }
                    if let selected {
                        LabeledContent("Artikel", value: selected.name)
                    } else if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("Neuer Artikel: „\(query)”")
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
                                selected = item
                                query = item.name
                                unit = item.defaultUnit
                                zone = item.preferredZone
                                matches = []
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
                    Picker("Einheit", selection: $unit) {
                        ForEach(UnitPresets.all, id: \.self) { Text($0).tag($0) }
                    }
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
            .navigationTitle(isInventory ? "In den Vorrat" : "Auf die Einkaufsliste")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isInventory ? "Hinzufügen" : "Auf die Liste") { commit() }
                        .fontWeight(.semibold)
                        .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { nameFocused = true }
        }
    }

    private func commit() {
        let item: Item
        if let selected {
            item = selected
        } else {
            item = Catalog.findOrCreateItem(named: query, unit: unit, zone: zone, context: context)
        }
        switch destination {
        case .inventory(let fixedZone):
            _ = Stock.add(
                item: item,
                amount: amount,
                unit: unit,
                zone: fixedZone ?? zone,
                bestBefore: hasBestBefore ? bestBefore : nil,
                context: context
            )
        case .shoppingList:
            _ = ListOps.add(item: item, amount: amount, unit: unit, context: context)
        }
        dismiss()
    }
}
