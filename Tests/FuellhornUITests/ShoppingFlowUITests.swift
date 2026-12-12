import XCTest

/// Einkaufsliste: eintippen → abhaken → in den Vorrat → steht im Vorrat.
final class ShoppingFlowUITests: FuellhornUITestCase {
    @MainActor
    func testEntwurfInDetailsUndListeLeeren() {
        let app = launchApp()
        openTab("Liste", in: app, expectingTitle: "Einkaufsliste")
        XCTAssertFalse(app.navigationBars["Einkaufsliste"].buttons["Mehr"].exists)
        XCTAssertFalse(app.buttons["shoppingList.clear"].exists)
        let input = app.textFields["shoppingList.input"]
        tap(input, "Eingabezeile")
        input.typeText("Milch")
        attachScreenshot("Liste mit Eingabe und Vorschlägen", of: app)
        tap(app.buttons["quickAdd.details"], "Artikeldetails")
        waitFor(app.staticTexts["amount.value"], "label == %@", "1 Flasche",
                description: "Katalogeinheit fehlt im Entwurf")
        tap(app.buttons["quickAdd.cancel"], "Abbrechen")
        waitFor(input, "value == %@", "Milch", description: "Entwurf verloren")
        tap(app.buttons["quickAdd.submit"], "Auf die Liste")
        let row = app.buttons["shoppingList.toggle.Milch"]
        XCTAssertTrue(row.waitForExistence(timeout: timeout))
        input.typeText("\n")
        tap(row, "Milch abhaken")
        XCTAssertTrue(app.buttons["shoppingList.boughtRow.Milch"].waitForExistence(timeout: timeout))
        tap(row, "Abhaken rückgängig machen")
        XCTAssertTrue(app.buttons["shoppingList.row.Milch"].waitForExistence(timeout: timeout))
        tap(app.buttons["shoppingList.clear"], "Liste leeren")
        tap(app.buttons["Abbrechen"], "Abbrechen")
        XCTAssertTrue(row.exists)
        tap(app.buttons["shoppingList.clear"], "Liste leeren")
        tap(app.buttons["Alle entfernen"], "Bestätigen")
        waitUntilGone(row, "Milch")
        XCTAssertTrue(app.staticTexts["Liste ist leer"].waitForExistence(timeout: timeout))
    }

    @MainActor
    func testArtikelEintippenAbhakenUndInDenVorratLegen() {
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
        waitFor(app.staticTexts["shoppingList.openCount"], "label == %@", "Alles gekauft",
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
