import SwiftUI
#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit
#endif

// Kleine Kompatibilitäts-Hilfen, damit sich FuellhornKit auch auf macOS
// kompilieren lässt (nativ ausführbare Unit-Tests). Auf iOS verhalten sie sich
// exakt wie die echten SwiftUI-APIs.
//
// Achtung: Der macOS-Pfad dient NUR dem Unit-Test-Host, es ist kein macOS-Port.
// Einige Helfer sind dort bewusst No-ops (z. B. fhTitleMode, fhPageStyle) –
// UI-Verhalten wird auf macOS nicht abgebildet, nur kompilierbar gehalten.

extension ToolbarItemPlacement {
    /// Toolbar-Platzierung rechts/links: auf iOS die Top-Bar-Plätze, auf macOS automatisch.
    #if canImport(UIKit)
    static let fhTrailing = ToolbarItemPlacement.topBarTrailing
    static let fhLeading = ToolbarItemPlacement.topBarLeading
    #else
    static let fhTrailing = ToolbarItemPlacement.automatic
    static let fhLeading = ToolbarItemPlacement.automatic
    #endif
}

extension View {
    /// Gruppenloser Listenstil: auf iOS inset-grouped, auf macOS Inset.
    #if canImport(UIKit)
    func fhInsetStyle() -> some View { self.listStyle(.insetGrouped) }
    #else
    func fhInsetStyle() -> some View { self.listStyle(.inset) }
    #endif

    /// Freiraum am Listenende, damit die letzte Zeile unter einem schwebenden
    /// Knopf hervorquillt: auf iOS echte Scroll-Ränder, auf macOS wirkungslos.
    #if canImport(UIKit)
    func fhBottomScrollInset(_ inset: CGFloat) -> some View {
        contentMargins(.bottom, inset, for: .scrollContent)
    }
    #else
    func fhBottomScrollInset(_ inset: CGFloat) -> some View { self }
    #endif

    /// Navigations-Titelgröße: auf iOS echte Einstellung, auf macOS wirkungslos.
    #if canImport(UIKit)
    func fhTitleMode(_ mode: FHTitleMode) -> some View {
        navigationBarTitleDisplayMode(mode == .inline ? .inline : .large)
    }
    #else
    func fhTitleMode(_ mode: FHTitleMode) -> some View { self }
    #endif
}

enum FHTitleMode {
    case inline
    case large
}

extension View {
    /// Seitlicher Seitenwechsel wie ein Onboarding-Slider: auf iOS echter Page-Stil.
    #if canImport(UIKit)
    func fhPageStyle() -> some View { self.tabViewStyle(.page(indexDisplayMode: .never)) }
    #else
    func fhPageStyle() -> some View { self }
    #endif
}

extension View {
    /// Vollbild-Präsentation: auf iOS echter fullScreenCover, auf macOS sheet.
    #if canImport(UIKit)
    func fhFullScreenCover<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        self.fullScreenCover(isPresented: isPresented, content: content)
    }
    #else
    func fhFullScreenCover<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        self.sheet(isPresented: isPresented, content: content)
    }
    #endif
}

extension Color {
    /// App-Hintergrund: auf iOS systemGroupedBackground, auf macOS Fensterton.
    #if canImport(UIKit)
    static let fhGroupedBackground = Color(UIColor.systemGroupedBackground)
    /// Sanfte Kartenfläche: auf iOS secondarySystemGroupedBackground.
    static let fhCardBackground = Color(UIColor.secondarySystemGroupedBackground)
    #else
    static let fhGroupedBackground = Color(nsColor: .windowBackgroundColor)
    static let fhCardBackground = Color(nsColor: .underPageBackgroundColor)
    #endif
}

/// Prüft, ob ein SF-Symbol auf diesem System existiert (gegen Leerkreise im UI).
func fhSymbolExists(_ name: String) -> Bool {
    #if canImport(UIKit)
    return UIImage(systemName: name) != nil
    #else
    return NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
    #endif
}
