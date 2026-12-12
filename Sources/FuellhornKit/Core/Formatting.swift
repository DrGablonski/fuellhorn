import Foundation

/// Einheiten-Vorschläge für QuickAdd und Bearbeitung.
enum UnitPresets {
    static let all: [String] = [
        "Stück", "Packung", "Beutel", "Flasche", "Bund", "Dose", "Glas",
        "Rolle", "Karton", "Tüte", "Becher", "kg", "g", "L", "ml",
    ]

    /// Schrittweite für Stepper/Mengenwahl: Gramm/Milliliter in 50er-Schritten,
    /// Kilogramm/Liter in halben Schritten, sonst ganze Einheiten.
    static func step(for unit: String) -> Double {
        switch unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "g", "ml": return 50
        case "kg", "l": return 0.5
        default: return 1
        }
    }

    /// Zeile und Formular springen zum nächsten Vielfachen, auch bei importierten Zwischenwerten.
    static func stepped(_ amount: Double, step: Double, increasing: Bool) -> Double {
        let multiple = increasing ? floor(amount / step + 1e-9) + 1 : ceil(amount / step - 1e-9) - 1
        return (multiple * step * 1000).rounded() / 1000
    }

    /// Sinnvolle Obergrenze für die Mengeneingabe.
    static func upperBound(for unit: String) -> Double {
        switch unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "g", "ml": return 5000
        default: return 99
        }
    }

    /// Faktor von der Einheit in ihre Basiseinheit (kg → g, L → ml: 1000), sonst 1.
    static func baseFactor(of unit: String) -> Double {
        switch unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "kg", "l": return 1000
        default: return 1
        }
    }

    /// Rechnet Menge + Einheit in eine vergleichbare Basiseinheit um:
    /// kg → g, L/l → ml (Groß-/Kleinschreibung egal); „g“ und „ml“ bleiben.
    /// Alle anderen Einheiten (Stück, Packung …) bleiben unverändert (nur getrimmt).
    static func normalized(amount: Double, unit: String) -> (amount: Double, unit: String) {
        let trimmed = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed.lowercased() {
        case "kg": return (amount * 1000, "g")
        case "g": return (amount, "g")
        case "l": return (amount * 1000, "ml")
        case "ml": return (amount, "ml")
        default: return (amount, trimmed)
        }
    }

    /// Vergleichsschlüssel einer Einheit: gleiche Schlüssel = direkt vergleichbar
    /// („kg“ und „G“ → „g“, „Stück“ und „stück“ → „stück“).
    static func unitKey(_ unit: String) -> String {
        normalized(amount: 0, unit: unit).unit.lowercased()
    }
}

/// Formatierung aller Datumsangaben, mütterlich-klar auf Deutsch.
enum FHDate {
    private static var cal: Calendar { Calendar.current }

    /// Tage bis zu einem Datum (negativ = vergangen), taggenau.
    static func daysUntil(_ date: Date, from reference: Date = .now) -> Int {
        let a = cal.startOfDay(for: reference)
        let b = cal.startOfDay(for: date)
        return cal.dateComponents([.day], from: a, to: b).day ?? 0
    }

    /// "heute", "morgen", "übermorgen", "in 5 Tagen", "abgelaufen", "gestern abgelaufen" …
    static func bestBeforeString(_ date: Date?, from reference: Date = .now) -> String? {
        guard let date else { return nil }
        let d = daysUntil(date, from: reference)
        switch d {
        case Int.min ..< -1: return "seit \(-d) Tagen abgelaufen"
        case -1: return "gestern abgelaufen"
        case 0: return "läuft heute ab"
        case 1: return "läuft morgen ab"
        case 2: return "läuft übermorgen ab"
        case 3...14: return "noch \(d) Tage haltbar"
        default:
            let f = DateFormatter()
            f.dateStyle = .medium
            f.timeStyle = .none
            f.locale = Locale(identifier: "de_DE")
            return "MHD \(f.string(from: date))"
        }
    }

    /// "zuletzt vor 5 Tagen" – kompakt.
    static func sinceString(_ date: Date?, from reference: Date = .now) -> String? {
        guard let date else { return nil }
        let d = max(0, daysUntil(reference, from: date))
        if d == 0 { return "heute" }
        if d == 1 { return "gestern" }
        return "vor \(d) Tagen"
    }

    static func shortDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        f.locale = Locale(identifier: "de_DE")
        return f.string(from: date)
    }
}

/// Anzeige-freundliche Zahlen auf Deutsch: ganzzahlig → "3", sonst höchstens
/// zwei Nachkommastellen mit Komma und ohne nachgestellte Nullen
/// (0,5 / 1,25 / 2,5). 2,996 wird nach dem Runden zu "3".
enum FHAmount {
    static func string(_ value: Double) -> String {
        guard value.isFinite, abs(value) < 1_000_000_000 else { return "0" }
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var text = String(format: "%.2f", rounded)
        if text.hasSuffix("0") { text.removeLast() }
        return text.replacingOccurrences(of: ".", with: ",")
    }
}
