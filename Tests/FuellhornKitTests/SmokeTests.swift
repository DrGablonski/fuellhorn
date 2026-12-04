import XCTest
import SwiftData
@testable import FuellhornKit

/// Grundlegender Smoke-Test: Engine auf leerem Speicher liefert keine Vorschläge.
@MainActor
final class SmokeTests: StoreTestCase {

    func testEngineOnEmptyStoreResponds() {
        XCTAssertTrue(DefaultSuggestionEngine().suggestions(context: makeContext()).isEmpty)
    }

    /// Ein Store aus der Zeit vor der Versionierung (unversioniertes Schema) lässt sich
    /// mit versioniertem Schema + Migrationsplan öffnen, ohne Daten zu verlieren.
    func testVersionedSchemaOpensLegacyStore() throws {
        let url = temporaryStoreURL()
        let first = try keep(ModelContainer(
            for: Schema(FuellhornSchema.models),
            configurations: ModelConfiguration(url: url)
        ))
        Catalog.findOrCreateItem(named: "Milch", context: first.mainContext)

        let schema = Schema(versionedSchema: FuellhornSchemaV1.self)
        let second = try keep(ModelContainer(
            for: schema,
            migrationPlan: FuellhornMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url)
        ))
        XCTAssertEqual(try second.mainContext.fetchCount(FetchDescriptor<Item>()), 1)
    }
}
