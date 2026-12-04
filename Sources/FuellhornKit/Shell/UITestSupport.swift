#if DEBUG
import Foundation

/// Testmodus für die End-to-End-UI-Tests (`Tests/FuellhornUITests`).
///
/// Aktiv mit dem Launch-Argument `-fhUITest YES` – wie alle QA-Hooks nur in
/// Debug-Builds vorhanden, das Release-Binary kennt ihn nicht.
/// Jeder Start im Testmodus beginnt bei null:
/// - In-Memory-Datenspeicher (nichts von früheren Läufen, nichts wird gespeichert),
/// - gespeicherte UserDefaults der App gelöscht (Onboarding, ausgeblendete Zonen).
/// Launch-Argumente wie `-fhOnboarded YES` oder `-fhRunDemo YES` wirken weiterhin,
/// denn sie liegen in der Argument-Domain und nicht im gelöschten Speicher.
enum FHUITest {
    static var isActive: Bool {
        UserDefaults.standard.bool(forKey: "fhUITest")
    }

    /// Löscht die dauerhaft gespeicherten Einstellungen der App. Muss laufen,
    /// bevor `ZoneManager.shared` zum ersten Mal gelesen wird.
    static func resetPersistentDefaults() {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        UserDefaults.standard.removePersistentDomain(forName: bundleID)
    }
}
#endif
