import SwiftUI

/// Every screen that can be pushed on top of the table.
enum Route: Hashable {
    /// `editing` is the index of an existing win in the log being corrected.
    case record(winner: Int, editing: Int?)
    case problem
    case hands
    case settle
    case settings
    case crew
    case standings
    case owed
    case history
    case session(UUID)
}

/// Decides between Setup and Table, and owns the navigation path.
struct RootView: View {
    @Environment(GameStore.self) private var store
    @Environment(Access.self) private var access
    @Environment(BookInbox.self) private var inbox
    @State private var path: [Route] = []
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                switch store.screen {
                case .home:
                    HomeView(onStart: {
                        // A third free session opens the paywall instead.
                        if access.canStartSession { store.startSession() } else { access.requestPaywall() }
                    })
                case .setup: SetupView(store: store)
                case .table: TableView()
                }
            }
            // A new line-up gets a fresh Take your seats, not the last one's typing.
            .id(store.lineUpID)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case let .record(winner, editing):
                    RecordView(winner: winner, editing: editing,
                               initial: editing.flatMap { store.game.events.indices.contains($0) ? store.game.events[$0] : nil },
                               onFinish: {
                        // New hand: back to the table. Correction: back to the hands list.
                        if editing == nil { path.removeAll() } else { path.removeLast() }
                    })
                case .problem:
                    ProblemView(onFinish: { path.removeAll() })
                case .hands:
                    HandsView()
                case .settle:
                    SettleView(onLeave: { path.removeAll() })
                case .crew:
                    CrewView()
                case .standings:
                    StandingsView()
                case .owed:
                    StillOwedView()
                case .history:
                    HistoryView()
                case .session(let id):
                    SessionDetailView(sessionID: id)
                case .settings:
                    SettingsView(onReset: {
                        store.resetEverything()
                        #if DEBUG
                        access.debugWipe()
                        #endif
                        path.removeAll()
                    })
                }
            }
        }
        .tint(Theme.brassLink)
        // The screen stays on while a session is open. Home, ending the session and the
        // background all let it sleep again.
        .onAppear { updateAwake() }
        .onChange(of: store.screen) { _, _ in updateAwake() }
        .onChange(of: scenePhase) { _, _ in updateAwake() }
        .sheet(item: Binding(get: { inbox.pending.map(PendingBook.init) }, set: { if $0 == nil { inbox.pending = nil } })) { item in
            ReceiveBookView(book: item.book)
        }
        .alert("Can\u{2019}t open that", isPresented: Binding(get: { inbox.problem != nil }, set: { if !$0 { inbox.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(inbox.problem ?? "")
        }
        .sheet(isPresented: Binding(get: { access.paywallShowing }, set: { access.paywallShowing = $0 })) {
            PaywallView()
        }
        // A win gets a success tap.
        .sensoryFeedback(trigger: store.winTotal) { old, new in new > old ? .success : nil }
        // The table is dark, so the status bar and system sheets are too.
        .preferredColorScheme(.dark)
    }
}

extension RootView {
    fileprivate func updateAwake() {
        KeepAwake.update(sessionOpen: store.screen != .home, inBackground: scenePhase == .background)
    }
}

/// A book waiting to be added, so a sheet can be shown for it.
private struct PendingBook: Identifiable {
    let book: Book
    var id: Date { book.sentAt }
}
