import XCTest
import SwiftData
@testable import FuellhornKit

/// Basisklasse für alle Tests mit SwiftData-Speicher.
///
/// SwiftData crasht im XCTest-Host (`EXC_BREAKPOINT`), sobald ein `ModelContainer`
/// freigegeben wird, dessen Context noch benutzt wird. Darum laufen alle Container
/// über `keep(_:)` – `scripts/lint.py` verbietet `ModelContainer(` in Tests ohne `keep(`.
@MainActor
class StoreTestCase: XCTestCase {

    private var containers: [ModelContainer] = []
    private var storeURLs: [URL] = []

    override func tearDown() {
        containers.removeAll()
        for url in storeURLs { try? FileManager.default.removeItem(at: url) }
        storeURLs.removeAll()
        super.tearDown()
    }

    /// Hält den Container bis zum Testende fest.
    @discardableResult
    func keep(_ container: ModelContainer) -> ModelContainer {
        containers.append(container)
        return container
    }

    /// Frische, nach dem Test gelöschte SQLite-Datei.
    func temporaryStoreURL() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fh-tests-\(UUID().uuidString).sqlite")
        storeURLs.append(url)
        return url
    }

    /// Eigener temporärer Store pro Test.
    func makeContext() -> ModelContext {
        let config = ModelConfiguration(url: temporaryStoreURL())
        return keep(try! ModelContainer(for: Schema(FuellhornSchema.models), configurations: config)).mainContext
    }
}
