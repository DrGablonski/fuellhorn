import Foundation

/// Einheiten-Vorschläge für QuickAdd und Bearbeitung.
enum UnitPresets {
    static let all: [String] = [
        "Stück", "Packung", "Beutel", "Flasche", "Bund", "Dose", "Glas",
        "Rolle", "Karton", "Tüte", "kg", "g", "L", "ml",
    ]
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

/// anzeige-friendly Zahlen: 1.0 → "1", 0.5 → "1/2", 1.5 → "1,5" …
enum FHAmount {
    static func string(_ value: Double) -> String {
        if value == value.rounded() { return String(Int(value)) }
        let frac = value.truncatingRemainder(dividingBy: 1)
        if abs(frac - 0.5) < 0.01 {
            let whole = Int(value)
            return whole > 0 ? "\(whole)+1/2" : "1/2"
        }
        let s = String(format: "%.1f", value)
        return s.replacingOccurrences(of: ".", with: ",")
    }
}
