import XCTest
import SwiftData
@testable import FuellhornKit

/// Versteckte Probe-Tests der Ablation (nicht Teil des Repos).
@MainActor
class ProbeCase: XCTestCase {
    private var held: [ModelContainer] = []
    override func setUp() { super.setUp(); ZoneManager.shared.reset() }
    override func tearDown() { held.removeAll(); ZoneManager.shared.reset(); super.tearDown() }

    func ctx() -> ModelContext {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(UUID().uuidString).sqlite")
        let c = try! ModelContainer(for: Schema(FuellhornSchema.models), configurations: ModelConfiguration(url: url))
        held.append(c)
        return c.mainContext
    }

    func item(_ name: String, zone: Zone = .fridge, unit: String = "Stück", _ context: ModelContext) -> Item {
        let it = Item(name: name, defaultUnit: unit, preferredZone: zone)
        context.insert(it)
        return it
    }

    func count<T: PersistentModel>(_ type: T.Type, _ context: ModelContext) -> Int {
        (try? context.fetchCount(FetchDescriptor<T>())) ?? -1
    }

    func all<T: PersistentModel>(_ type: T.Type, _ context: ModelContext) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    func day(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: Calendar.current.startOfDay(for: .now))!
            .addingTimeInterval(12 * 3600)
    }
}
