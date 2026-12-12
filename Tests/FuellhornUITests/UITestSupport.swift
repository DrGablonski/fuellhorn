import XCTest

/// Gemeinsame Helfer für die End-to-End-UI-Tests.
///
/// Jeder Test startet die App mit `-fhUITest YES` (siehe `FHUITest` im Kit):
/// frischer In-Memory-Speicher mit Startkatalog, keine gespeicherten Einstellungen.
/// Gewartet wird immer explizit auf Elemente (`waitForExistence`/Prädikate),
/// nie mit festen Pausen – das hält die Tests im CI-Simulator stabil.
class FuellhornUITestCase: XCTestCase {
    /// Standard-Wartezeit; der CI-Simulator ist beim ersten Start oft langsam.
    /// Bewusst großzügig (30 s): im Erfolgspfad kostet eine höhere Grenze nichts –
    /// gewartet wird nur, bis das Element erscheint – während in langsamen Läufen
    /// mehrere Wartezeiten fast bis zur Grenze brennen und eine davon (Label-Wechsel
    /// nach dem Entfernen der Demodaten) sonst mal zu knapp wird.
    let timeout: TimeInterval = 30

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Startet die App im Testmodus.
    /// - Parameters:
    ///   - onboarded: `true` überspringt die Begrüßung (`-fhOnboarded YES`).
    ///   - demoData: `true` legt beim Start Beispieldaten an (`-fhRunDemo YES`).
    @MainActor
    @discardableResult
    func launchApp(onboarded: Bool = true, demoData: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-fhUITest", "YES", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        if onboarded { arguments += ["-fhOnboarded", "YES"] }
        if demoData { arguments += ["-fhRunDemo", "YES"] }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    /// Tab-Leisten-Knopf; fällt auf einen beliebigen Knopf gleichen Namens zurück,
    /// falls eine iOS-Version die Tab-Leiste anders im Accessibility-Baum führt.
    /// Gewartet wird auf „irgendein Knopf mit dem Namen“, damit der Rückfall
    /// keine Wartezeit kostet.
    @MainActor
    func tab(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let anyButton = app.buttons[name].firstMatch
        _ = anyButton.waitForExistence(timeout: timeout)
        let inTabBar = app.tabBars.buttons[name]
        return inTabBar.exists ? inTabBar : anyButton
    }

    @MainActor
    func openTab(_ name: String, in app: XCUIApplication, expectingTitle title: String) {
        let button = tab(name, in: app)
        XCTAssertTrue(button.waitForExistence(timeout: timeout), "Tab „\(name)“ fehlt")
        button.tap()
        let bar = app.navigationBars[title]
        // Direkt nach dem Schließen eines Vollbilds (z. B. Begrüßung) verschluckt
        // die Tab-Leiste gelegentlich den ersten Tipp – dann einmal nachtippen.
        if !bar.waitForExistence(timeout: 5) { button.tap() }
        XCTAssertTrue(
            bar.waitForExistence(timeout: timeout),
            "Titel „\(title)“ nach Tab „\(name)“ nicht sichtbar"
        )
    }

    /// Wartet, bis das Element existiert, und tippt es an.
    @MainActor
    func tap(_ element: XCUIElement, _ description: String,
             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout),
                      "\(description) nicht gefunden", file: file, line: line)
        element.tap()
    }

    /// Wartet, bis ein Prädikat auf dem Element erfüllt ist.
    @MainActor
    func waitFor(_ element: XCUIElement, _ format: String, _ args: CVarArg...,
              description: String, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: format, argumentArray: args)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, description, file: file, line: line)
    }

    @MainActor
    func waitUntilGone(_ element: XCUIElement, _ description: String,
                       file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, "exists == false", description: "\(description) ist nicht verschwunden",
             file: file, line: line)
    }

    /// Bildschirmfoto als dauerhafter Anhang im Result-Bundle (Doku der Flows).
    @MainActor
    func attachScreenshot(_ name: String, of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
