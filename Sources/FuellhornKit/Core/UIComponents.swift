import SwiftUI
import SwiftData

/// Gemeinsame UI-Bausteine, die alle Features verwenden.
/// Diese Datei gehört dem Grundgerüst – Features erweitern sie nicht,
/// sondern bauen eigene Subviews in ihrem eigenen Ordner.

// MARK: - Leerzustand

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var subtitle: String = ""
    /// Optional: direkter Aktionsknopf im leeren Zustand – der Weg zum Ziel
    /// soll der leere Zustand selbst sein, nicht ein Hinweis auf einen Knopf woanders.
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: FH.padSM + 2) {
            Image(systemName: symbol)
                .font(.system(size: 44))
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .padding(.top, FH.padSM)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .foregroundStyle(.secondary)
        .transition(.opacity)
    }
}

// MARK: - Zonen-Chip

struct ZoneBadge: View {
    var zone: Zone
    var showName: Bool = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: zone.symbol)
            if showName { Text(zone.displayName) }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(FH.zoneColor(zone))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(FH.zoneColorSoft(zone), in: Capsule())
    }
}

// MARK: - Mengen-Stepper (großzügig, müttertauglich)

struct AmountStepper: View {
    @Binding var amount: Double
    var unit: String = ""
    var step: Double = 1
    var range: ClosedRange<Double> = 0...99

    var body: some View {
        HStack(spacing: 14) {
            Button {
                amount = max(range.lowerBound, ((amount - step) * 1000).rounded() / 1000)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 30))
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("Weniger \(unit)")

            Text("\(FHAmount.string(amount)) \(unit)")
                .font(.headline.monospacedDigit())
                .frame(minWidth: 64)

            Button {
                amount = min(range.upperBound, ((amount + step) * 1000).rounded() / 1000)
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 30))
            }
            .buttonStyle(.fhPressable)
            .accessibilityLabel("Mehr \(unit)")
        }
        .foregroundStyle(FH.accent)
    }
}

// MARK: - Schwebender Hinzufügen-Knopf

/// runder "+"-Knopf unten rechts (Overlay) – ersetzt auf Tab-Seiten
/// den früheren Plus-Knopf in der oberen Toolbar.
struct FabButton: View {
    var accessibilityLabel: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(FH.accent, in: Circle())
                .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
        }
        .buttonStyle(.fhPressable)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Schnellzugriff-Fabrik

/// Erzeugt das zentrale "Was brauchst du?"-Blatt.
/// Destination bestimmt, ob der neue Artikel ins Lager oder auf die Liste wandert.
enum QuickAddDestination: Equatable {
    case inventory(zone: Zone?)
    case shoppingList
}
