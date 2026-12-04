import SwiftUI
import SwiftData

/// Tab „Vorschläge“: die App denkt mit – ablaufende Ware, knapp werdende
/// Klassiker und vergessene Grundnahrungsmittel, sortiert nach Dringlichkeit.
struct SuggestionsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    /// Ausgeblendete Zonen beeinflussen die Vorschläge – bei Änderung neu rechnen.
    @ObservedObject private var zones = ZoneManager.shared
    /// Engine-Ergebnis wird gecacht: berechnet wird nur beim Ansichtsaufbau und
    /// nach Datenspeichern – nicht bei jedem Re-Render des body.
    @State private var groups: [(key: SuggestionKind, value: [Suggestion])] = []

    var body: some View {
        NavigationStack {
            let total = groups.reduce(0) { $0 + $1.value.count }
            Group {
                if total == 0 {
                    List {
                        Section {
                            EmptyStateView(
                                symbol: "lightbulb",
                                title: "Nichts vergessen!",
                                subtitle: "Die App meldet sich, wenn etwas knapp wird oder abläuft."
                            )
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                    }
                    .fhInsetStyle()
                } else {
                    List {
                        Section {
                            Text("\(total) \(total == 1 ? "Vorschlag" : "Vorschläge") für dich")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .accessibilityIdentifier("suggestions.count")
                        }
                        ForEach(groups, id: \.key) { kind, items in
                            Section(kind.displayName) {
                                ForEach(items) { suggestion in
                                    SugSuggestionRow(suggestion: suggestion)
                                }
                            }
                        }
                    }
                    .fhInsetStyle()
                }
            }
            .navigationTitle("Vorschläge")
        }
        .task { recompute() }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in recompute() }
        // Über Mitternacht: MHD-Texte („läuft morgen ab“) und „zuletzt vor N Tagen“ veralten sonst.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in recompute() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { recompute() }
        }
        .onChange(of: zones.visibleZones) { _, _ in recompute() }
    }

    /// Engine-Aufruf passiert genau dann, wenn Vorrat/Liste/Käufe sich ändern –
    /// angestoßen über `ModelContext.didSave`, nicht in jedem body-Durchlauf.
    private func recompute() {
        let all = DefaultSuggestionEngine(visibleZones: Set(ZoneManager.shared.visibleZones))
            .suggestions(context: context)
        let order: [SuggestionKind] = [.expiresSoon, .runningOut, .outOfStockStaple]
        groups = order.compactMap { kind in
            let items = all.filter { $0.kind == kind }
            return items.isEmpty ? nil : (kind, items)
        }
    }
}

// MARK: - Zeile

private struct SugSuggestionRow: View {
    var suggestion: Suggestion
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(suggestion.item.name)
                    .font(.headline)
                    .lineLimit(2)
                Text(suggestion.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button {
                withAnimation(FH.anim) {
                    _ = ListOps.add(
                        item: suggestion.item,
                        amount: suggestion.suggestedAmount,
                        unit: suggestion.suggestedUnit,
                        context: context
                    )
                }
            } label: {
                Image(systemName: "cart.badge.plus")
                    .font(.system(size: 24))
                    .padding(10)
                    .background(FH.accent.opacity(0.12), in: Circle())
                    .foregroundStyle(FH.accent)
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("\(suggestion.item.name) auf die Einkaufsliste setzen")
            .accessibilityIdentifier("suggestion.addToList.\(suggestion.item.name)")
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button {
                suggestion.item.isMuted = true
                context.fhSave()
            } label: {
                Label("Nicht mehr vorschlagen", systemImage: "bell.slash")
            }
        }
    }
}
