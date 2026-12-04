import XCTest

/// Einkaufsliste: eintippen → abhaken → ins Lager → steht im Vorrat.
final class ShoppingFlowUITests: FuellhornUITestCase {
    @MainActor
    func testArtikelEintippenAbhakenUndInsLagerLegen() {
        let app = launchApp()
        openTab("Liste", in: app, expectingTitle: "Einkaufsliste")
        XCTAssertTrue(app.staticTexts["Liste ist leer"].waitForExistence(timeout: timeout))

        // Eingabezeile am unteren Rand: Enter legt den Artikel an (Katalog-Treffer „Milch“).
        let input = app.textFields["shoppingList.input"]
        tap(input, "Eingabezeile")
        input.typeText("Milch\n")

        let toggle = app.buttons["shoppingList.toggle.Milch"]
        XCTAssertTrue(toggle.waitForExistence(timeout: timeout), "Milch nicht auf der Liste")
        waitFor(app.staticTexts["shoppingList.openCount"], "label == %@", "Noch 1 Artikel",
                description: "Kopfzeile zählt den neuen Artikel nicht")

        // Leeres Enter schließt die Tastatur (damit die Tab-Leiste wieder frei ist).
        input.typeText("\n")

        toggle.tap()
        let stockIn = app.buttons["shoppingList.stockIn.Milch"]
        XCTAssertTrue(stockIn.waitForExistence(timeout: timeout), "Milch nicht unter „Gekauft“")
        waitFor(app.staticTexts["shoppingList.openCount"], "label == %@", "Noch 0 Artikel",
                description: "Kopfzeile zählt Gekauftes noch als offen")
        attachScreenshot("Einkaufsliste nach dem Abhaken", of: app)

        stockIn.tap()
        waitUntilGone(app.buttons["shoppingList.boughtRow.Milch"], "Gekaufte Milch")
        XCTAssertTrue(app.staticTexts["Liste ist leer"].waitForExistence(timeout: timeout))

        // Im Vorrat angekommen – mit der Katalog-Einheit.
        openTab("Vorrat", in: app, expectingTitle: "Vorrat")
        let row = app.buttons["inventory.row.Milch"]
        XCTAssertTrue(row.waitForExistence(timeout: timeout), "Milch nicht im Vorrat")
        XCTAssertTrue(row.label.contains("1 Flasche"), "Zeile: \(row.label)")
    }
}
