import SwiftUI

@main struct MyApp: App {
    /// Loads the saved game (if any) on launch.
    @State private var store: GameStore
    /// The free allowance and the full version.
    @State private var access: Access
    /// A book opened from a file, waiting to be added.
    @State private var inbox = BookInbox()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Register the bundled fonts and shout in debug builds if any fails to load.
        AppFonts.confirmLoaded()
        #if DEBUG
        // The "Fresh start" scheme: every run starts like a new install.
        if DebugTools.freshStartRequested { DebugTools.wipeOnLaunch() }
        #endif
        let store = GameStore()
        let access = Access()
        // A session counts against the free allowance once its third hand is recorded.
        store.onThirdHand = { [weak access] _ in access?.sessionReachedThirdHand() }
        _store = State(initialValue: store)
        _access = State(initialValue: access)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(access)
                .environment(inbox)
                .onOpenURL { inbox.open($0, access: access) }
                // Entitlements are checked at launch and on every return to the foreground.
                .task { await access.refresh() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await access.refresh() } }
                }
        }
    }
}
