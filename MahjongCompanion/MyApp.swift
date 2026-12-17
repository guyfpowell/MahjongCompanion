import SwiftUI

@main struct MyApp: App {
    /// Loads the saved game (if any) on launch.
    @State private var store = GameStore()

    init() {
        // Register the bundled fonts and shout in debug builds if any fails to load.
        AppFonts.confirmLoaded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}
