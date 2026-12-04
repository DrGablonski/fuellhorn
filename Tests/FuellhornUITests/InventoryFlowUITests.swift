import XCTest

/// Vorrat: eigenen Artikel anlegen, Menge ändern (Zeile und Bearbeiten-Blatt), löschen.
final class InventoryFlowUITests: FuellhornUITestCase {
    private let itemName = "Testkekse"

    @MainActor
    func testArtikelAnlegenAendernUndLoeschen() {
        let app = launchApp()
        XCTAssertTrue(app.navigationBars["Vorrat"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.staticTexts["Noch nichts im Vorrat"].waitForExistence(timeout: timeout))

        // Anlegen über den schwebenden Knopf.
        tap(app.buttons["inventory.add"], "Hinzufügen-Knopf")
        let name = app.textFields["quickAdd.name"]
        tap(name, "Namensfeld")
        name.typeText(itemName)
        tap(app.buttons["quickAdd.commit"], "„Hinzufügen“")
        waitUntilGone(name, "Hinzufügen-Blatt")

        let row = app.buttons["inventory.row.\(itemName)"]
        XCTAssertTrue(row.waitForExistence(timeout: timeout), "\(itemName) nicht im Vorrat")
        XCTAssertTrue(row.label.contains("1 Stück"), "Zeile: \(row.label)")

        // + in der Zeile.
        tap(app.buttons["inventory.increase.\(itemName)"], "Plus-Knopf der Zeile")
        waitFor(row, "label CONTAINS %@", "2 Stück", description: "Menge nach + nicht 2 Stück")

        // Bearbeiten-Blatt: noch eins mehr, speichern.
        row.tap()
        tap(app.buttons["amount.increase"], "Plus im Bearbeiten-Blatt")
        waitFor(app.staticTexts["amount.value"], "label == %@", "3 Stück",
                description: "Stepper zeigt nicht 3 Stück")
        tap(app.buttons["inventoryEdit.save"], "„Speichern“")
        waitFor(row, "label CONTAINS %@", "3 Stück", description: "Menge nach Speichern nicht 3 Stück")
        attachScreenshot("Vorrat nach dem Bearbeiten", of: app)

        // Löschen über das Bearbeiten-Blatt.
        row.tap()
        tap(app.buttons["inventoryEdit.delete"], "„Aus dem Vorrat entfernen“")
        waitUntilGone(row, "Zeile \(itemName)")
        XCTAssertTrue(app.staticTexts["Noch nichts im Vorrat"].waitForExistence(timeout: timeout))
    }
}
