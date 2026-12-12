import SwiftUI
import SwiftData

enum QuickAddDestination: Equatable {
    case inventory(zone: Zone?)
    case shoppingList

    func storageZone(for item: Item?) -> Zone {
        let preferred = item?.preferredZone ?? .pantry
        if case .inventory(let filter) = self {
            return ZoneManager.shared.resolve(filter ?? preferred)
        }
        return preferred
    }

    /// Direkte Eingabe und Detailblatt verwenden dieselben Katalog- und Buchungsregeln.
    func add(
        name: String, selected: Item? = nil, unit: String? = nil, amount: Double? = nil,
        zone: Zone? = nil, bestBefore: Date? = nil, context: ModelContext
    ) -> Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              (amount ?? 1) > 0 else { return false }
        let item = selected ?? Catalog.findOrCreateItem(
            named: name, unit: unit, zone: zone ?? storageZone(for: nil),
            saveImmediately: false, context: context
        )
        let chosenUnit = unit ?? item.defaultUnit
        let quantity = amount ?? max(1, UnitPresets.step(for: chosenUnit))
        switch self {
        case .inventory:
            return Stock.add(
                item: item, amount: quantity, unit: chosenUnit, zone: zone ?? storageZone(for: item),
                bestBefore: bestBefore, recordPurchase: true, context: context
            ) != nil
        case .shoppingList:
            return ListOps.add(item: item, amount: quantity, unit: chosenUnit, context: context) != nil
        }
    }
}

/// Eine feste Eingabezeile pro Tab. Das Detailblatt bearbeitet eine Kopie des Entwurfs.
struct ItemInputBar: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    let destination: QuickAddDestination
    var onInventoryAdd: (Zone?) -> Void = { _ in }

    @State private var text = ""
    @State private var suggestions: [Item] = []
    @State private var chosenUnit: String?
    @State private var showingDetails = false
    @State private var addedPulse = 0
    @FocusState private var focused: Bool

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var unit: String {
        chosenUnit ?? suggestions.first(where: { Catalog.matchesExactly($0, query: text) })?.defaultUnit ?? "Stück"
    }

    var body: some View {
        VStack(spacing: FH.padSM) {
            if focused && !suggestions.isEmpty {
                suggestionCard
            }
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: FH.padXS))
                : AnyLayout(HStackLayout(spacing: FH.padXS))
            layout {
                input
                    .focused($focused)
                    .submitLabel(trimmed.isEmpty ? .done : .return)
                    .onSubmit { submit() }
                    .onChange(of: text) { _, value in
                        suggestions = Catalog.autocomplete(value, context: context, limit: 3)
                    }
                HStack(spacing: FH.padXS) {
                    unitMenu
                    Button {
                        focused = false
                        showingDetails = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Artikeldetails")
                    .accessibilityHint(destination == .shoppingList
                        ? "Menge und Einheit festlegen"
                        : "Menge, Einheit, Lagerort und Haltbarkeit festlegen")
                    .accessibilityIdentifier("quickAdd.details")
                    if !trimmed.isEmpty {
                        Button { submit() } label: {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.title)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(destination == .shoppingList ? "Auf die Liste" : "In den Vorrat")
                        .accessibilityIdentifier("quickAdd.submit")
                    }
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, FH.padXS)
            .padding(.vertical, FH.padXS)
            .background(FH.cardBackground, in: RoundedRectangle(cornerRadius: FH.cardRadius))
        }
        .padding(.horizontal, FH.pad)
        .padding(.vertical, FH.padSM)
        .background(Color.fhGroupedBackground)
        .sensoryFeedback(.success, trigger: addedPulse)
        .sheet(isPresented: $showingDetails) {
            QuickAddItemSheet(destination: destination, name: text, initialUnit: chosenUnit) { zone in
                reset()
                if case .inventory = destination { onInventoryAdd(zone) }
            }
        }
        .onDisappear { focused = false }
    }

    @ViewBuilder private var input: some View {
        let field = TextField("Artikel eingeben …", text: $text)
            .font(.body.weight(.medium))
            .frame(minHeight: 44)
            .accessibilityLabel("Nächsten Artikel eintippen")
        switch destination {
        case .inventory: field.accessibilityIdentifier("inventory.input")
        case .shoppingList: field.accessibilityIdentifier("shoppingList.input")
        }
    }

    private var unitMenu: some View {
        Menu {
            Picker("Einheit", selection: Binding(get: { unit }, set: { chosenUnit = $0 })) {
                ForEach(fhUnitOptions(including: [unit]), id: \.self) { value in
                    Text(value).tag(value)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 3) {
                Text(unit).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(chosenUnit == nil ? Color.secondary : FH.accent)
            .padding(.horizontal, FH.padSM)
            .padding(.vertical, 7)
            .background(Color.secondary.opacity(0.12), in: Capsule())
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Einheit wählen, aktuell \(unit)")
    }

    private var suggestionCard: some View {
        VStack(spacing: 0) {
            ForEach(suggestions.prefix(typeSize.isAccessibilitySize ? 1 : 3)) { item in
                Button {
                    submit(item)
                } label: {
                    HStack {
                        Label(item.name, systemImage: item.systemSymbol)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(chosenUnit ?? item.defaultUnit)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ZoneBadge(zone: destination.storageZone(for: item))
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.fhPressable)
                .accessibilityIdentifier("quickAdd.suggestion.\(item.name)")
            }
        }
        .background(FH.cardBackground, in: RoundedRectangle(cornerRadius: FH.cardRadius))
    }

    private func submit(_ item: Item? = nil) {
        guard !trimmed.isEmpty else { focused = false; return }
        let saved = withAnimation(FH.anim) {
            destination.add(name: item?.name ?? trimmed, selected: item, unit: chosenUnit, context: context)
        }
        guard saved else { return }
        if case .inventory(let zone) = destination { onInventoryAdd(zone) }
        reset()
        // Nach Return gibt das Textfeld den Fokus zunächst ab.
        Task { @MainActor in focused = true }
    }

    private func reset() {
        text = ""
        suggestions = []
        chosenUnit = nil
        addedPulse += 1
    }
}
