import SwiftUI
import SwiftData
import FuellhornKit

@main
struct FuellhornMain: App {
    let container = FuellhornStore.makeContainer()

    var body: some Scene {
        WindowGroup {
            FuellhornRootView()
                .onAppear {
                    FuellhornStore.seedIfNeeded(context: container.mainContext)
                }
        }
        .modelContainer(container)
    }
}
