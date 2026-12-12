import XCTest
@testable import FuellhornKit

final class FormattingTests: XCTestCase {

    func testAmountWholeNumbers() {
        XCTAssertEqual(FHAmount.string(3), "3")
        XCTAssertEqual(FHAmount.string(0), "0")
        XCTAssertEqual(FHAmount.string(250), "250")
    }

    func testAmountDecimalsUseGermanCommaWithoutTrailingZeros() {
        XCTAssertEqual(FHAmount.string(0.5), "0,5")
        XCTAssertEqual(FHAmount.string(1.5), "1,5")
        XCTAssertEqual(FHAmount.string(2.5), "2,5")
        XCTAssertEqual(FHAmount.string(1.25), "1,25")
        XCTAssertEqual(FHAmount.string(0.25), "0,25")
        XCTAssertEqual(FHAmount.string(0.75), "0,75")
    }

    func testAmountRoundingToTwoDecimalsAndBackToWhole() {
        XCTAssertEqual(FHAmount.string(2.96), "2,96")
        XCTAssertEqual(FHAmount.string(2.999), "3")
        XCTAssertEqual(FHAmount.string(0.001), "0")
        XCTAssertEqual(FHAmount.string(1.004), "1")
        XCTAssertEqual(FHAmount.string(0.333), "0,33")
    }

    func testSteppingSnapsIntermediateAmountsInBothDirections() {
        XCTAssertEqual(UnitPresets.stepped(75, step: 50, increasing: false), 50)
        XCTAssertEqual(UnitPresets.stepped(75, step: 50, increasing: true), 100)
        XCTAssertEqual(UnitPresets.stepped(0.5, step: 0.5, increasing: false), 0)
        XCTAssertEqual(UnitPresets.stepped(0.5, step: 0.5, increasing: true), 1)
    }

    func testUnitPresetsContainBecherAndSteps() {
        XCTAssertTrue(UnitPresets.all.contains("Becher"))
        XCTAssertEqual(UnitPresets.step(for: "g"), 50)
        XCTAssertEqual(UnitPresets.step(for: "ml"), 50)
        XCTAssertEqual(UnitPresets.step(for: "kg"), 0.5)
        XCTAssertEqual(UnitPresets.step(for: "L"), 0.5)
        XCTAssertEqual(UnitPresets.step(for: "Stück"), 1)
        XCTAssertEqual(UnitPresets.upperBound(for: "g"), 5000)
        XCTAssertEqual(UnitPresets.upperBound(for: "ml"), 5000)
        XCTAssertEqual(UnitPresets.upperBound(for: "kg"), 99)
        XCTAssertEqual(UnitPresets.upperBound(for: "Stück"), 99)
    }

    func testBestBeforeStringBoundaries() {
        let now = Date.now
        func date(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: now) ?? now }

        XCTAssertEqual(FHDate.bestBeforeString(date(-1), from: now), "gestern abgelaufen")
        XCTAssertEqual(FHDate.bestBeforeString(date(0), from: now), "läuft heute ab")
        XCTAssertEqual(FHDate.bestBeforeString(date(1), from: now), "läuft morgen ab")
        XCTAssertEqual(FHDate.bestBeforeString(date(14), from: now), "noch 14 Tage haltbar")
        XCTAssertTrue(FHDate.bestBeforeString(date(15), from: now)?.hasPrefix("MHD ") == true)
        XCTAssertEqual(FHDate.bestBeforeString(date(-5), from: now), "seit 5 Tagen abgelaufen")
        XCTAssertNil(FHDate.bestBeforeString(nil, from: now))
    }

    func testSinceString() {
        let now = Date.now
        func ago(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now }
        XCTAssertEqual(FHDate.sinceString(ago(0), from: now), "heute")
        XCTAssertEqual(FHDate.sinceString(ago(1), from: now), "gestern")
        XCTAssertEqual(FHDate.sinceString(ago(4), from: now), "vor 4 Tagen")
    }
}
