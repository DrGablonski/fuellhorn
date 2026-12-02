import SwiftUI
import SwiftData

/// Kauf-Statistik: zeigt, wie oft und in welchen Abständen etwas gekauft wird.
struct StatsView: View {
    @Environment(\.modelContext) private var context
    /// Engine-Ergebnis wird gecacht: berechnet wird nur beim Ansichtsaufbau und
    /// nach Datenspeichern – nicht bei jedem Re-Render des body.
    @State private var stats: [ItemStat] = []

    var body: some View {
        Group {
            if stats.isEmpty {
                List {
                    Section {
                        EmptyStateView(
                            symbol: "cart",
                            title: "Noch keine Käufe erfasst",
                            subtitle: "Wenn du Gekauftes ins Lager legst, wächst diese Liste von allein."
                        )
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                }
                .fhInsetStyle()
            } else {
                List(stats) { stat in
                    StatRow(stat: stat)
                }
                .fhInsetStyle()
            }
        }
        .navigationTitle("Kauf-Statistik")
        .fhTitleMode(.inline)
        .task { recompute() }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in recompute() }
    }

    private func recompute() {
        stats = ItemStatsEngine.build(context: context)
    }
}

private struct StatRow: View {
    var stat: ItemStat

    var body: some View {
        HStack(spacing: 12) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.itemName)
                        .font(.headline)
                    Text(secondaryLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: stat.symbol)
                    .foregroundStyle(FH.accent)
                    .frame(width: 28)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text("Ø \(FHAmount.string(stat.avgAmount)) \(stat.unit)")
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                Text(intervalText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var secondaryLine: String {
        let count = "\(stat.buyCount)× gekauft"
        if let since = FHDate.sinceString(stat.lastPurchaseDate) {
            return "\(count) · zuletzt \(since)"
        }
        return count
    }

    private var intervalText: String {
        guard let days = stat.avgIntervalDays else { return "–" }
        let rounded = max(1, Int(days.rounded()))
        return "etwa alle \(rounded) \(rounded == 1 ? "Tag" : "Tage")"
    }
}
