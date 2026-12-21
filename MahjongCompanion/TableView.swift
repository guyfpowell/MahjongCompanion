import SwiftUI

// MARK: - Pie sticks

/// Up to five small bamboo sticks: how much pie a player has left. The last stick turns red
/// when a fifth or less is left, with the amount beside it.
struct PieSticks: View {
    let status: PieStatus

    var body: some View {
        switch status {
        case .unlimited:
            EmptyView()
        case .dead:
            Text("Dead, pays").themeText(.small, color: Theme.tileSecondary)
        case let .sticks(count, left, isLow):
            HStack(spacing: 3) {
                ForEach(0..<count, id: \.self) { _ in
                    Capsule().fill(isLow ? Theme.stickLow : Theme.stick)
                        .frame(width: 7, height: 18)
                }
                if isLow {
                    Text(count == 0 ? "No pie" : "\(Money.plain(left)) left")
                        .themeText(.small, color: Theme.tileRed)
                        .padding(.leading, 3)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Diamond

/// Four tiles round a centre: first top, second left, third bottom, fourth right, then the middle.
private struct DiamondLayout: Layout {
    var gap: CGFloat = 5
    var overlap: CGFloat = 10

    private func metrics(_ proposal: ProposedViewSize, _ subviews: Subviews) -> (width: CGFloat, tile: CGFloat, step: CGFloat) {
        let width = proposal.width ?? 358
        let tile = (width - 2 * gap) / 3
        let heights = subviews.prefix(4).map { $0.sizeThatFits(ProposedViewSize(width: tile, height: nil)).height }
        return (width, tile, (heights.max() ?? 0) - overlap)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let m = metrics(proposal, subviews)
        return CGSize(width: m.width, height: 3 * m.step + overlap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let m = metrics(proposal, subviews)
        let columnStep = m.tile + gap
        // top, left, bottom, right, centre as (column, row)
        let cells: [(Int, Int)] = [(1, 0), (0, 1), (1, 2), (2, 1), (1, 1)]
        for (index, subview) in subviews.prefix(5).enumerated() {
            let (column, row) = cells[index]
            let origin = CGPoint(x: bounds.minX + CGFloat(column) * columnStep,
                                 y: bounds.minY + CGFloat(row) * m.step)
            if index == 4 {
                subview.place(at: CGPoint(x: origin.x + m.tile / 2, y: origin.y + (m.step + overlap) / 2),
                              anchor: .center, proposal: ProposedViewSize(width: m.tile + gap, height: nil))
            } else {
                // All four tiles are exactly the same size: the tallest one's.
                subview.place(at: origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: m.tile, height: m.step + overlap))
            }
        }
    }
}

// MARK: - Table

/// The table: four tiles round a one-dot. Tap a tile to say who won.
struct TableView: View {
    @Environment(GameStore.self) private var store
    @Environment(Access.self) private var access
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var choosing: SitterSheet?
    @State private var confirmingEnd = false
    @AppStorage(KeepAwake.enabledKey) private var keepScreenOn = true

    /// The two sheets the sitter-out's tile opens.
    enum SitterSheet: String, Identifiable {
        case bet, swap
        var id: String { rawValue }
    }

    var body: some View {
        // Checked every little while, so the end of the 24 hours shows without a tap.
        TimelineView(.periodic(from: .now, by: 15)) { context in
            if store.sessionIsOver(at: context.date) {
                ended
            } else {
                playing(at: context.date)
            }
        }
        .tableScreen()
        .sheet(item: $choosing) { sheet in
            switch sheet {
            case .bet: BetSheet().environment(store)
            case .swap: SwapSitterSheet().environment(store)
            }
        }
    }

    private func playing(at date: Date) -> some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 0) {
                header
                if store.session?.inLastHour(at: date) == true, let ends = store.sessionEndsAt {
                    Text("Session ends at \(Dates.clock(ends))")
                        .themeText(.label, color: Theme.heroAmount)
                        .padding(.top, 2)
                }
                tiles.padding(.top, 28)
                if store.sitter != nil {
                    sitterRow.padding(.top, 20)
                    actions.padding(.top, 0)
                } else {
                    actions.padding(.top, 28)
                }
                footer.padding(.top, 36).padding(.bottom, 28)
            }
            .padding(.horizontal, Theme.pagePadding)
        }
    }

    // MARK: The 24 hours are up

    /// No more hands: a session lasts 24 hours from its first one.
    private var ended: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            HStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { index in
                    TileBackSmall(width: 70, height: 96)
                        .rotationEffect(.degrees([-4, 1, -1, 4][index]))
                }
            }
            .padding(.bottom, 36)
            Text("This session has ended")
                .themeText(.title)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(access.isFull
                 ? "A session lasts 24 hours from the first game. Settle up, then start a new one."
                 : "Settle up now. Unlock the full version for unlimited sessions.")
                .themeText(.label)
                .multilineTextAlignment(.center)
                .padding(.top, 16)
            Spacer(minLength: 24)
            NavigationLink(value: Route.settle) { Text("Settle up") }
                .buttonStyle(LacquerButtonStyle())
            if access.isFull {
                Button("End session") { confirmingEnd = true }
                    .buttonStyle(BrassLinkStyle())
                    .padding(.top, 4)
            } else {
                Button("Unlock the full version") { access.requestPaywall() }
                    .buttonStyle(BrassLinkStyle())
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.bottom, 12)
        .confirmationDialog("End this session?", isPresented: $confirmingEnd, titleVisibility: .visible) {
            Button("End session", role: .destructive) { store.endSession() }
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("The session is closed and you go back Home. Its games and payments are kept.")
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Game \(store.handNumber)")
                    .themeText(.title)
                    .accessibilityAddTraits(.isHeader)
                Text("\(store.name(store.east)) deals")
                    .themeText(.label, color: Theme.brassLink)
            }
            Spacer(minLength: 8)
            NavigationLink(value: Route.settle) { Text("Settle up") }
                .buttonStyle(BrassLinkStyle())
        }
        .padding(.top, 28)
    }

    // MARK: Tiles

    /// The seat sitting at each wind: East top, South left, West bottom, North right.
    private func seat(_ wind: Wind) -> Int { store.seat(holding: wind) }

    private var tiles: some View {
        let order: [Wind] = [.east, .south, .west, .north]
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 16) {
                    ForEach(Array(order.prefix(store.seated.count).enumerated()), id: \.offset) { index, wind in
                        playerTile(seat(wind)).dealIn(index)
                    }
                }
                .padding(.horizontal, 4)
            } else {
                DiamondLayout {
                    ForEach(Array(order.enumerated()), id: \.offset) { index, wind in
                        // With three players North is empty felt: the slot is there, nothing is drawn.
                        if wind.rawValue < store.seated.count {
                            playerTile(seat(wind)).dealIn(index)
                        } else {
                            Color.clear
                        }
                    }
                    centre
                }
                // The diamond runs a little wider than the page margin, as in the design.
                .padding(.horizontal, -6)
            }
        }
    }

    private func playerTile(_ seat: Int) -> some View {
        let wind = store.wind(of: seat)
        let balance = store.balance(seat)
        return NavigationLink(value: Route.record(winner: seat, editing: nil)) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top) {
                    TileArt(name: wind.artName, ink: wind == .east ? Theme.red : Theme.navy)
                        .frame(width: 52)
                    Spacer(minLength: 0)
                    Text(wind.letter).themeText(.tileLetter, color: Theme.tileRed)
                }
                // Same size as every other name; two lines at most, then "…".
                NameLabel(name: store.name(seat), alignment: .leading)
                    .themeText(.name, color: Theme.navy)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Money.signed(balance))
                    .themeText(.tileMoney, color: balance < 0 ? Theme.red : Theme.navy)
                    .minimumScaleFactor(0.4)
                    .lineLimit(1)
                PieSticks(status: store.pie(for: seat))
                    .frame(minHeight: 22, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(store.accessibilityLabel(forTile: seat))
        .accessibilityHint("Record a win for \(store.name(seat))")
    }

    private var centre: some View {
        VStack(spacing: 6) {
            TileArt(name: "one-dot", original: true).frame(width: 60)
            Text("Who won?")
                .themeText(.lettering)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Sitting out

    /// Whoever sits out stands back from the table: their tile shows its back.
    private var sitterRow: some View {
        let sitter = store.sitter ?? 0
        return VStack(spacing: 0) {
            HairLine()
            HStack(alignment: .center, spacing: 14) {
                Button { choosing = .swap } label: {
                    HStack(spacing: 14) {
                        TileBackSmall(width: 52, height: 66)
                            .rotationEffect(.degrees(-6))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.name(sitter)).themeText(.lettering)
                            Text("Sitting out").themeText(.label, color: Theme.brassLink)
                            if store.settings.sitterOutBets {
                                Text(betText).themeText(.body)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: Theme.minTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(store.name(sitter)), sitting out. \(store.settings.sitterOutBets ? betText + "." : "")")
                .accessibilityHint("Swap who sits out this game")

                if store.settings.sitterOutBets {
                    Button(store.betDecided ? "Change" : "Choose") { choosing = .bet }
                        .buttonStyle(BrassLinkStyle())
                }
            }
            .padding(.vertical, 12)
        }
    }

    /// "Betting on?", "Betting on Priya" or "No bet".
    private var betText: String {
        if let pick = store.bet { return "Betting on \(store.name(pick))" }
        return store.betDecided ? "No bet" : "Betting on?"
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 0) {
            HairLine()
            HStack(spacing: 0) {
                Button("Wall game") { store.record(.wallGame) }
                    .buttonStyle(LetteredChoice())
                HairLine(vertical: true)
                NavigationLink(value: Route.problem) { Text("Sort a problem") }
                    .buttonStyle(LetteredChoice())
            }
            .fixedSize(horizontal: false, vertical: true)
            HairLine()
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let last = store.lastResult {
                Text("Last: \(last)").themeText(.label)
            }
            HStack(spacing: 28) {
                Button("Undo") { store.undo() }
                    .buttonStyle(BrassLinkStyle())
                    .disabled(!store.canUndo)
                    .opacity(store.canUndo ? 1 : 0.4)
                NavigationLink(value: Route.hands) { Text("See all games") }
                    .buttonStyle(BrassLinkStyle())
            }
            // The same saved setting as Settings > Keep screen on.
            HStack(spacing: 8) {
                Text("Keep screen on").themeText(.link)
                Toggle("Keep screen on", isOn: $keepScreenOn)
                    .labelsHidden()
                    .scaleEffect(0.8)
                    .frame(width: 51 * 0.8, height: 31 * 0.8)
            }
            .frame(minHeight: Theme.minTouch)
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview("Table") {
    NavigationStack { TableView() }
        .environment(GameStore.sample)
        .environment(Access.sample())
        .phonePreview()
}

#Preview("Table, Bev out of pie") {
    NavigationStack { TableView() }
        .environment(GameStore.sampleBevBroke)
        .environment(Access.sample())
        .phonePreview()
}


// MARK: - Sheets

/// "Ruth is betting on": pick a player, or no bet this hand.
struct BetSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pick: Int?

    var body: some View {
        let sitter = store.sitter ?? 0
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                TileBackSmall(width: 44, height: 58)
                Text("\(store.name(sitter)) is betting on")
                    .themeText(.heading)
                    .font(AppFonts.marcellus(30, relativeTo: .title2))
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            Groove(options: store.seated, selection: $pick) { store.name($0) }
            Button("No bet this game") {
                store.placeNoBet()
                dismiss()
            }
            .buttonStyle(BrassLinkStyle())
            Text(explanation(sitter))
                .themeText(.label)
                .fixedSize(horizontal: false, vertical: true)
            Button("Place bet") {
                store.setBet(pick)
                dismiss()
            }
            .buttonStyle(LacquerButtonStyle())
            .disabled(pick == nil)
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.top, 28)
        .padding(.bottom, 16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background { Rectangle().fill(Theme.rack).ignoresSafeArea() }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
        .onAppear { pick = store.bet }
    }

    private func explanation(_ sitter: Int) -> String {
        guard let pick else { return "Pick who \(store.name(sitter)) thinks will win." }
        return "If \(store.name(pick)) wins, \(store.name(sitter)) collects what \(store.name(pick)) does. If not, \(store.name(sitter)) pays the winner."
    }
}

/// Swap who sits out this hand. East always plays.
struct SwapSitterSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var choice: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Who sits out this game?")
                .themeText(.heading)
                .font(AppFonts.marcellus(30, relativeTo: .title2))
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Groove(options: (0..<store.seats).filter { $0 != store.east }, selection: $choice) { store.name($0) }
            Text("East always plays. Only this game changes.")
                .themeText(.label)
            Button("Done") {
                if let choice, choice != store.sitter { store.setSitter(choice) }
                dismiss()
            }
            .buttonStyle(LacquerButtonStyle())
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.top, 28)
        .padding(.bottom, 16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background { Rectangle().fill(Theme.rack).ignoresSafeArea() }
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
        .onAppear { choice = store.sitter }
    }
}

extension GameStore {
    static let fiveNames = ["Linda", "Priya", "Joan", "Bev", "Ruth"]

    /// Five at the table, Ruth sitting out and betting on Priya, as in the design.
    static var sampleFive: GameStore {
        let store = GameStore(game: Game(playerNames: fiveNames, events: [.wallGame, .wallGame, .wallGame]),
                              inProgress: true)
        store.setBet(1)
        return store
    }
}

#Preview("Table, five players") {
    NavigationStack { TableView() }
        .environment(GameStore.sampleFive)
        .environment(Access.sample())
        .phonePreview()
}

#Preview("Place a bet") {
    BetSheet()
        .environment(GameStore.sampleFive)
        .phonePreview()
}
