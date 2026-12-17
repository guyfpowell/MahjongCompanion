import SwiftUI

/// Every screen that can be pushed on top of the table.
enum Route: Hashable {
    /// `editing` is the index of an existing win in the log being corrected.
    case record(winner: Int, editing: Int?)
    case problem
    case hands
    case settle
}

/// Decides between Setup and Table, and owns the navigation path.
struct RootView: View {
    @Environment(GameStore.self) private var store
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.inProgress {
                    TableView()
                } else {
                    SetupView(store: store)
                }
            }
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
                    SettleView(onNewNight: { path.removeAll() })
                }
            }
        }
        .tint(Theme.brassLink)
        // A win gets a success tap.
        .sensoryFeedback(trigger: store.winTotal) { old, new in new > old ? .success : nil }
        // The table is dark, so the status bar and system sheets are too.
        .preferredColorScheme(.dark)
    }
}
