import SwiftUI
import Foundation

/// Design-Tokens: Farben, Abstände, Formen, Animationen. Alle Features verwenden
/// diese Werte, damit die App wie aus einem Guss wirkt.
enum FH {
    // MARK: Zonen-Farben (hell/dunkel-adaptert)
    static func zoneColor(_ zone: Zone) -> Color {
        switch zone {
        case .fridge: return Color.fhDynamic(light: 0x3B82F6, dark: 0x60A5FA)      // Blau
        case .freezer: return Color.fhDynamic(light: 0x06B6D4, dark: 0x22D3EE)     // Eis-Cyan
        case .pantry: return Color.fhDynamic(light: 0xF59E0B, dark: 0xFBBF24)      // Amber
        case .household: return Color.fhDynamic(light: 0x10B981, dark: 0x34D399)   // Grün
        }
    }

    static func zoneColorSoft(_ zone: Zone) -> Color { zoneColor(zone).opacity(0.14) }

    // MARK: Markenfarben
    static let accent = Color.fhDynamic(light: 0x2E7D32, dark: 0x66BB6A)   // freundliches Grün
    static let danger = Color.fhDynamic(light: 0xDC2626, dark: 0xF87171)
    static let warning = Color.fhDynamic(light: 0xD97706, dark: 0xFB923C)

    // MARK: Raster
    static let pad: CGFloat = 16
    static let padSM: CGFloat = 8
    static let padXS: CGFloat = 4
    static let cardRadius: CGFloat = 14

    /// Freiraum unter dem FAB: ab iOS 26 schwebt die Tab-Leiste über dem Inhalt –
    /// aber nur auf Geräten ohne Home-Button (untere Sicherheitszone > 0). Dort sitzt
    /// der Knopf hoch über der Leiste; auf Geräten mit Home-Button (feste Leiste)
    /// reicht der normale Abstand, sonst schwebt der FAB unnötig weit oben.
    #if canImport(UIKit)
    static var fabBottomPad: CGFloat {
        if #available(iOS 26.0, *) {
            let safeBottom = UIApplication.shared.connectedScenes
                .compactMap { ($0 as? UIWindowScene)?.keyWindow?.safeAreaInsets.bottom }
                .first ?? 0
            return safeBottom > 0 ? 96 : pad
        }
        return pad
    }
    #else
    static let fabBottomPad: CGFloat = pad
    #endif

    /// Sanfte Hintergrundfläche für Karten/Zeilen.
    static let cardBackground = Color.fhCardBackground

    // MARK: Animationen
    // Grundregel: schnell starten, sanft auslaufen (ease-out) – nichts springt ins Bild.
    /// Standard für ein-/ausblendende Inhalte und Listenänderungen.
    static let anim: Animation = .easeOut(duration: 0.25)
    /// Sehr kurzes Feedback (Druckzustand, Chips).
    static let animMicro: Animation = .easeOut(duration: 0.15)
    /// Fingerloser Pop für besondere Momente (Celebration).
    static let animSpring: Animation = .spring(response: 0.35, dampingFraction: 0.7)
}

// MARK: - Drucksfeedback

/// Gemeinsamer Button-Style: Knöpfe gehen beim Drücken auf 97 % –
/// jede Aktion bekommt eine spürbare Rückmeldung.
/// Nutzung: `.buttonStyle(.fhPressable)` statt `.buttonStyle(.plain)`.
struct FHPressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(FH.animMicro, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == FHPressableStyle {
    static var fhPressable: FHPressableStyle { FHPressableStyle() }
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

    /// Hell/dunkel-adapterte Farbe aus zwei Hex-Werten.
    static func fhDynamic(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        return Color(uiColor: UIColor(light: light, dark: dark))
        #else
        return Color(hex: light)
        #endif
    }
}

#if canImport(UIKit)
extension UIColor {
    convenience init(light: UInt32, dark: UInt32) {
        self.init { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        }
    }
}
#endif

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
