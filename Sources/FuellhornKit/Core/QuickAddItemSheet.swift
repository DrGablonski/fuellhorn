import SwiftUI
import SwiftData

/// Details für die gemeinsame Eingabezeile. Abbrechen lässt den Entwurf in der Zeile stehen.
struct QuickAddItemSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let destination: QuickAddDestination

    @State private var query = ""
    @State private var matches: [Item] = []
    @State private var selected: Item?
    @State private var chosenAmount: Double?
    @State private var chosenUnit: String?
    @State private var chosenZone: Zone?
    private let onAdded: (Zone) -> Void

    private var amount: Double { chosenAmount ?? max(1, UnitPresets.step(for: unit)) }
    private var unit: String { chosenUnit ?? selected?.defaultUnit ?? "Stück" }
    private var zone: Zone { chosenZone ?? destination.storageZone(for: selected) }

    @State private var hasBestBefore = false
    @State private var bestBefore = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
    @FocusState private var nameFocused: Bool

    init(destination: QuickAddDestination) {
        self.init(destination: destination, name: "", initialUnit: nil) { _ in }
    }

    init(destination: QuickAddDestination, name: String, initialUnit: String?, onAdded: @escaping (Zone) -> Void) {
        self.destination = destination
        _query = State(initialValue: name)
        _chosenUnit = State(initialValue: initialUnit)
        self.onAdded = onAdded
    }

    private var isInventory: Bool {
        if case .inventory = destination { return true }
        return false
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
                        .onChange(of: query, initial: true) { _, new in
                            if let selected, selected.name == new { return }
                            matches = Catalog.autocomplete(new, context: context)
                            selected = matches.first { Catalog.matchesExactly($0, query: new) }
                        }
                    if let selected, selected.name.lowercased() != trimmedQuery.lowercased() {
                        LabeledContent("Im Katalog", value: selected.name)
                    }
                } header: {
                    Text("Artikel")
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
                    AmountStepper(amount: Binding(get: { amount }, set: { chosenAmount = $0 }), unit: unit)
                    UnitPicker(selection: Binding(get: { unit }, set: { chosenUnit = $0 }))
                }

                if isInventory {
                    Section("Lagerort") {
                        Picker("Zone", selection: Binding(get: { zone }, set: { chosenZone = $0 })) {
                            ForEach(ZoneManager.shared.visibleZones) { zone in
                                Label(zone.displayName, systemImage: zone.symbol).tag(zone)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    Section {
                        Toggle("Haltbarkeitsdatum", isOn: $hasBestBefore)
                        if hasBestBefore {
                            DatePicker("MHD", selection: $bestBefore, displayedComponents: .date)
                        }
                    }
                }
            }
            .onChange(of: unit) { _, newUnit in
                if let chosenAmount {
                    self.chosenAmount = AmountStepper.clamped(chosenAmount, unit: newUnit)
                }
            }
            .navigationTitle(isInventory ? "In den Vorrat" : "Auf die Einkaufsliste")
            .fhTitleMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .accessibilityIdentifier("quickAdd.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hinzufügen") { commit() }
                        .fontWeight(.semibold)
                        .disabled(!canCommit)
                        .accessibilityIdentifier("quickAdd.commit")
                }
            }
            .onAppear { nameFocused = trimmedQuery.isEmpty }
        }
    }

    private func pick(_ item: Item) {
        // Reihenfolge wichtig: erst `selected`, dann `query` – der onChange-Handler
        // erkennt so die programmatische Änderung.
        selected = item
        query = item.name
        nameFocused = false
        matches = []
    }

    private func commit() {
        guard canCommit else { return }
        let target = zone
        guard destination.add(
            name: trimmedQuery, selected: selected, unit: unit, amount: amount,
            zone: target, bestBefore: hasBestBefore ? bestBefore : nil, context: context
        ) else { return }
        onAdded(target)
        dismiss()
    }
}
