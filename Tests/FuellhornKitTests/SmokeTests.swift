import XCTest
import SwiftData
@testable import FuellhornKit

/// PLATZHALTER – Subagent A schreibt hier die echten Tests.
final class SmokeTests: XCTestCase {
    func testEnginePlaceholderResponds() {
        XCTAssertTrue(DefaultSuggestionEngine().suggestions(context: mainContextStub()).isEmpty)
    }

    @MainActor
    private func mainContextStub() -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: Schema(FuellhornSchema.models), configurations: config)
        return container.mainContext
    }
}
