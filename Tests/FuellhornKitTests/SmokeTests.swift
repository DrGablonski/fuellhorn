import XCTest
import SwiftData
@testable import FuellhornKit

/// Grundlegender Smoke-Test: Engine auf leerem Speicher liefert keine Vorschläge.
@MainActor
final class SmokeTests: XCTestCase {

    private var containers: [ModelContainer] = []
    private var storeURLs: [URL] = []

    override func tearDown() {
        containers.removeAll()
        for url in storeURLs { try? FileManager.default.removeItem(at: url) }
        storeURLs.removeAll()
        super.tearDown()
    }

    func testEngineOnEmptyStoreResponds() {
        XCTAssertTrue(DefaultSuggestionEngine().suggestions(context: mainContextStub()).isEmpty)
    }

    /// Ein Store aus der Zeit vor der Versionierung (unversioniertes Schema) lässt sich
    /// mit versioniertem Schema + Migrationsplan öffnen, ohne Daten zu verlieren.
    func testVersionedSchemaOpensLegacyStore() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fh-tests-\(UUID().uuidString).sqlite")
        storeURLs.append(url)
        let first = try ModelContainer(
            for: Schema(FuellhornSchema.models),
            configurations: ModelConfiguration(url: url)
        )
        containers.append(first)
        Catalog.findOrCreateItem(named: "Milch", context: first.mainContext)

        let schema = Schema(versionedSchema: FuellhornSchemaV1.self)
        let second = try ModelContainer(
            for: schema,
            migrationPlan: FuellhornMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url)
        )
        containers.append(second)
        XCTAssertEqual(try second.mainContext.fetchCount(FetchDescriptor<Item>()), 1)
    }

    /// Eigener temporärer Store pro Test. Wichtig: Der ModelContainer muss in
    /// `containers` festgehalten werden – gibt man ihn frei, crasht SwiftData
    /// beim nächsten Zugriff auf den Context (EXC_BREAKPOINT).
    private func mainContextStub() -> ModelContext {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fh-tests-\(UUID().uuidString).sqlite")
        storeURLs.append(url)
        let config = ModelConfiguration(url: url)
        let container = try! ModelContainer(for: Schema(FuellhornSchema.models), configurations: config)
        containers.append(container)
        return container.mainContext
    }
}
