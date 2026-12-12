import SwiftUI
import SwiftData

/// Kauf-Statistik: zeigt, wie oft und in welchen Abständen etwas gekauft wird.
struct StatsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var stats: [ItemStat] = []

    var body: some View {
        Group {
            if stats.isEmpty {
                EmptyStateView(
                    symbol: "cart",
                    title: "Keine aktuellen Käufe",
                    subtitle: "Hier siehst du die Artikel, die du in den letzten 240 Tagen in den Vorrat gelegt hast."
                )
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
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in recompute() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { recompute() }
        }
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
        return rounded == 1 ? "etwa täglich" : "etwa alle \(rounded) Tage"
    }
}
