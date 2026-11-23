import SwiftUI
import Foundation

/// Design-Tokens: Farben, Abstände, Formen. Alle Features verwenden diese Werte,
/// damit die App wie aus einem Guss wirkt.
enum FH {
    // MARK: Zonen-Farben
    static func zoneColor(_ zone: Zone) -> Color {
        switch zone {
        case .fridge: return Color(hex: 0x3B82F6)      // Blau
        case .freezer: return Color(hex: 0x06B6D4)     // Eis-Cyan
        case .pantry: return Color(hex: 0xF59E0B)      // Amber
        case .household: return Color(hex: 0x10B981)   // Grün
        }
    }

    static func zoneColorSoft(_ zone: Zone) -> Color { zoneColor(zone).opacity(0.14) }

    // MARK: Markenfarben
    static let accent = Color(hex: 0x2E7D32)           // freundliches Grün
    static let danger = Color(hex: 0xDC2626)
    static let warning = Color(hex: 0xD97706)

    // MARK: Raster
    static let pad: CGFloat = 16
    static let padSM: CGFloat = 8
    static let padXS: CGFloat = 4
    static let cardRadius: CGFloat = 14

    /// Sanfte Hintergrundfläche für Karten/Zeilen.
    static let cardBackground = Color(.secondarySystemGroupedBackground)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// Karten-Look: abgerundete Fläche mit weichem Rand.
struct FHCard: ViewModifier {
    var padding: CGFloat = FH.padSM + 2
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(FH.cardBackground, in: RoundedRectangle(cornerRadius: FH.cardRadius, style: .continuous))
    }
}

extension View {
    func fhCard() -> some View { modifier(FHCard()) }
}
