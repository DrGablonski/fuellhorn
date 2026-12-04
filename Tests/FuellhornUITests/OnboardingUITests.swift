import XCTest

/// Erster Start: Begrüßung durchlaufen – leer bzw. mit Beispieldaten.
final class OnboardingUITests: FuellhornUITestCase {
    @MainActor
    func testBegruessungDurchlaufenFuehrtZumLeerenVorrat() {
        let app = launchApp(onboarded: false)

        tap(app.buttons["onboarding.next"], "„Weiter“ (Seite 1)")
        tap(app.buttons["onboarding.next"], "„Weiter“ (Seite 2)")
        attachScreenshot("Onboarding letzte Seite", of: app)
        tap(app.buttons["onboarding.start"], "„Los geht’s“")

        XCTAssertTrue(app.navigationBars["Vorrat"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.staticTexts["Noch nichts im Vorrat"].waitForExistence(timeout: timeout))
    }

    @MainActor
    func testBeispieldatenErzeugenVorschlaegeUndLassenSichEntfernen() {
        let app = launchApp(onboarded: false)

        tap(app.buttons["onboarding.next"], "„Weiter“ (Seite 1)")
        tap(app.buttons["onboarding.next"], "„Weiter“ (Seite 2)")
        tap(app.buttons["onboarding.demo"], "„Erst mit Beispieldaten ansehen“")

        // Vorrat ist gefüllt.
        XCTAssertTrue(app.navigationBars["Vorrat"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.buttons["inventory.row.Joghurt"].waitForExistence(timeout: timeout))

        // Joghurt läuft morgen ab → Gruppe „Bald abgelaufen“.
        openTab("Vorschläge", in: app, expectingTitle: "Vorschläge")
        XCTAssertTrue(app.staticTexts["Bald abgelaufen"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.buttons["suggestion.addToList.Joghurt"].exists)
        attachScreenshot("Vorschläge mit Demodaten", of: app)

        // Mehr → Demodaten entfernen.
        openTab("Mehr", in: app, expectingTitle: "Mehr")
        let demoButton = app.buttons["more.demoData"]
        XCTAssertTrue(demoButton.waitForExistence(timeout: timeout))
        XCTAssertTrue(demoButton.label.contains("Demodaten entfernen"), "Knopf: \(demoButton.label)")
        demoButton.tap()
        waitFor(demoButton, "label CONTAINS %@", "Demodaten laden",
                description: "Knopf zeigt nach dem Entfernen nicht „Demodaten laden“")

        // Vorrat wieder leer, keine MHD-Vorschläge mehr.
        openTab("Vorrat", in: app, expectingTitle: "Vorrat")
        XCTAssertTrue(app.staticTexts["Noch nichts im Vorrat"].waitForExistence(timeout: timeout))
        openTab("Vorschläge", in: app, expectingTitle: "Vorschläge")
        waitUntilGone(app.staticTexts["Bald abgelaufen"], "Gruppe „Bald abgelaufen“")
    }
}
