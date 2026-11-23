import Foundation
import SwiftData

/// Vorschlags-Engine: erkennt knapp werdende Artikel, ablaufende Ware und
/// vergessene Grundnahrungsmittel anhand von Kaufhistorie + Vorrat.
///
/// ⚠️ DIESE PLATZHALTER-DATEI WIRD VON SUBAGENT A VOLLSTÄNDIG IMPLEMENTIERT.
/// Signatur von `suggestions(context:)` und `init()` bleiben unverändert.
struct DefaultSuggestionEngine: SuggestionProviding {
    init() {}

    func suggestions(context: ModelContext) -> [Suggestion] {
        // TODO(Subagent A): Intervall-Prognose, MHD-Warnung, Basis-Artikel.
        []
    }
}
