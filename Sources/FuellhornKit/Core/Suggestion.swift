import Foundation
import SwiftData

/// Ein konkreter Vorschlag für die "Vorschläge"-Ansicht.
/// ⚠️ Stabile API für Vorschlags-Engine (Logic) und Vorschläge-UI (Features).

enum SuggestionKind: String, Hashable, Sendable {
    /// Vorrat wird knapp / Voraussichtlicher Kauf fällig (Intervall-Prognose)
    case runningOut
    /// Mindesthaltbarkeitsdatum bald erreicht
    case expiresSoon
    /// Grundnahrungsmittel gar nicht mehr im Haus
    case outOfStockStaple

    var displayName: String {
        switch self {
        case .runningOut: return "Wird knapp"
        case .expiresSoon: return "Bald abgelaufen"
        case .outOfStockStaple: return "Nicht mehr im Haus"
        }
    }
}

struct Suggestion: Identifiable {
    let id = UUID()
    let item: Item
    let kind: SuggestionKind
    /// Erklärender Text, z. B. "Ø alle 6 Tage gekauft, zuletzt vor 5 Tagen – Vorrat reicht ca. 1 Tag"
    let detail: String
    /// 0...1, sortiert die Liste (1 = dringend)
    let urgency: Double
    let suggestedAmount: Double
    let suggestedUnit: String
}

/// Den Vertrag implementiert die Vorschlags-Engine.
protocol SuggestionProviding {
    func suggestions(context: ModelContext) -> [Suggestion]
}
