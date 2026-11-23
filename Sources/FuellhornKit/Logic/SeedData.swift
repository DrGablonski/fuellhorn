import Foundation
import SwiftData

/// Startdaten und Demo-Modus.
///
/// ⚠️ DIESE PLATZHALTER-DATEI WIRD VON SUBAGENT A VOLLSTÄNDIG IMPLEMENTIERT.
/// Signaturen bleiben unverändert.
enum SeedData {
    /// Legt beim ersten Start den Artikelkatalog an (Grundnahrungsmittel, Haushaltsklassiker).
    /// Idempotent: macht nichts, wenn schon Artikel existieren.
    static func seedIfNeeded(context: ModelContext) {
        // TODO(Subagent A): Katalog anlegen.
    }

    /// Fügt realistische Demo-Daten hinzu (Vorrat + Kaufhistorie + MHD-Fälle),
    /// damit die App sofort lebendig aussieht. Nur vom Onboarding/Simulator-Menü aus.
    static func addDemoData(context: ModelContext) {
        // TODO(Subagent A): Demo-Bestand + Kaufhistorie anlegen.
    }
}
