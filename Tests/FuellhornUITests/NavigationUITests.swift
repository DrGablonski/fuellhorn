import XCTest

/// Alle Tabs und die Unterseiten von „Mehr“ sind erreichbar.
final class NavigationUITests: FuellhornUITestCase {
    @MainActor
    func testAlleTabsUndUnterseitenErreichbar() {
        let app = launchApp()
        XCTAssertTrue(app.navigationBars["Vorrat"].waitForExistence(timeout: timeout))

        openTab("Liste", in: app, expectingTitle: "Einkaufsliste")
        openTab("Vorschläge", in: app, expectingTitle: "Vorschläge")
        // Frischer Katalog: Grundnahrungsmittel werden als Starthilfe vorgeschlagen.
        XCTAssertTrue(app.staticTexts["Nicht mehr im Haus"].waitForExistence(timeout: timeout))
        openTab("Mehr", in: app, expectingTitle: "Mehr")

        tap(app.buttons["more.stats"], "„Kauf-Statistik“")
        XCTAssertTrue(app.navigationBars["Kauf-Statistik"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.staticTexts["Noch keine Käufe erfasst"].waitForExistence(timeout: timeout))
        app.navigationBars["Kauf-Statistik"].buttons.firstMatch.tap()

        tap(app.buttons["more.settings"], "„Einstellungen“")
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.staticTexts["Sichtbare Lagerorte"].waitForExistence(timeout: timeout))
        app.navigationBars["Einstellungen"].buttons.firstMatch.tap()

        XCTAssertTrue(app.navigationBars["Mehr"].waitForExistence(timeout: timeout))
        openTab("Vorrat", in: app, expectingTitle: "Vorrat")
    }
}
