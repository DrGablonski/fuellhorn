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
        // ViewThatFits statt GeometryReader-Mindesthöhe: Die Höhe hängt nicht von der
        // eigenen Scrollfläche ab, sonst schaukelt sich das mit dem großen Titel auf.
        ViewThatFits(in: .vertical) {
            message
                .padding(.horizontal, FH.pad)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            ScrollView {
                message
                    .padding(.horizontal, FH.pad)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.fhGroupedBackground)
    }

    private var message: some View {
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
                .foregroundStyle(FH.zoneColor(zone))
            if showName { Text(zone.displayName).foregroundStyle(.primary) }
        }
        .font(.caption.weight(.medium))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(zone.displayName)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(FH.zoneColorSoft(zone), in: Capsule())
    }
}

// MARK: - Mengen-Stepper (großzügig, müttertauglich)

/// Großer −/+-Stepper. Schrittweite und Obergrenze richten sich nach der Einheit
/// (`UnitPresets.step/upperBound`: g/ml in 50ern, kg/L in halben Schritten).
/// - Untergrenze: eine Schrittweite – 0 ist keine sinnvolle Menge.
/// - „−“ verringert nie unter die Untergrenze und erhöht nie; „+“ verringert nie
///   (liegt der Wert schon außerhalb, gilt er selbst als Grenze).
struct AmountStepper: View {
    @Binding var amount: Double
    var unit: String = ""
    /// Schrittweite; `nil` = passend zur Einheit.
    var step: Double? = nil
    /// Untergrenze; `nil` = eine Schrittweite.
    var minimum: Double? = nil
    /// Obergrenze; `nil` = passend zur Einheit.
    var maximum: Double? = nil

    private var effectiveStep: Double { AmountStepper.resolvedStep(for: unit, override: step) }
    private var lowerBound: Double { min(minimum ?? effectiveStep, amount) }
    private var upperBound: Double { max(maximum ?? UnitPresets.upperBound(for: unit), amount) }
    private var canDecrease: Bool { amount > lowerBound }
    private var canIncrease: Bool { amount < upperBound }

    var body: some View {
        HStack(spacing: 14) {
            Button(action: decrement) {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 30))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .opacity(canDecrease ? 1 : 0.35)
            }
            .buttonStyle(.fhPressable)
            .disabled(!canDecrease)
            .accessibilityLabel("Weniger \(unit)")
            .accessibilityIdentifier("amount.decrease")

            Text("\(FHAmount.string(amount)) \(unit)")
                .font(.headline.monospacedDigit())
                .frame(minWidth: 64)
                .accessibilityIdentifier("amount.value")

            Button(action: increment) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 30))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .opacity(canIncrease ? 1 : 0.35)
            }
            .buttonStyle(.fhPressable)
            .disabled(!canIncrease)
            .accessibilityLabel("Mehr \(unit)")
            .accessibilityIdentifier("amount.increase")
        }
        .foregroundStyle(FH.accent)
    }

    /// Springt auf das nächstkleinere Vielfache der Schrittweite (75 g → 50 g).
    private func decrement() {
        amount = max(lowerBound, UnitPresets.stepped(amount, step: effectiveStep, increasing: false))
    }

    private func increment() {
        amount = min(upperBound, UnitPresets.stepped(amount, step: effectiveStep, increasing: true))
    }

    private static func resolvedStep(for unit: String, override: Double?) -> Double {
        let s = override ?? UnitPresets.step(for: unit)
        return s > 0 ? s : 1
    }

    /// Bringt eine Menge nach einem Einheitenwechsel in den gültigen Bereich
    /// (mindestens eine Schrittweite, höchstens die Obergrenze der Einheit).
    static func clamped(_ amount: Double, unit: String) -> Double {
        let lower = resolvedStep(for: unit, override: nil)
        let upper = UnitPresets.upperBound(for: unit)
        return min(max(amount, lower), max(upper, lower))
    }
}

// MARK: - Einheiten-Auswahl

/// Einheiten für einen Picker: die Vorgaben plus – falls nicht enthalten – die
/// übergebenen Einheiten (z. B. eine Katalog-Einheit wie „Tafel“). So hat der
/// Picker nie eine Auswahl, die es als Option nicht gibt.
func fhUnitOptions(including extra: [String]) -> [String] {
    var result: [String] = []
    for unit in extra {
        let trimmed = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !UnitPresets.all.contains(unit), !result.contains(unit) else { continue }
        result.append(unit)
    }
    return result + UnitPresets.all
}

/// Standard-Einheiten-Picker für Formulare.
struct UnitPicker: View {
    @Binding var selection: String
    /// Einheit, die immer wählbar bleiben soll (z. B. die ursprüngliche des Eintrags).
    var keeping: String? = nil

    var body: some View {
        Picker("Einheit", selection: $selection) {
            ForEach(fhUnitOptions(including: [keeping, selection].compactMap { $0 }), id: \.self) { unit in
                Text(unit).tag(unit)
            }
        }
    }
}

// MARK: - SwiftData-Hilfe

extension PersistentModel {
    /// `false`, sobald das Objekt gelöscht ist bzw. keinem Kontext mehr gehört.
    /// Views lesen von solchen Objekten keine Eigenschaften mehr (Absturzgefahr).
    var fhIsAlive: Bool { !isDeleted && modelContext != nil }
}
