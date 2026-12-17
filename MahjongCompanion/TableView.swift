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
                subview.place(at: origin, anchor: .topLeading, proposal: ProposedViewSize(width: m.tile, height: nil))
            }
        }
    }
}

// MARK: - Table

/// The table: four tiles round a one-dot. Tap a tile to say who won.
struct TableView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                tiles.padding(.top, 28)
                actions.padding(.top, 28)
                footer.padding(.top, 36).padding(.bottom, 28)
            }
            .padding(.horizontal, Theme.pagePadding)
        }
        .tableScreen()
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Hand \(store.handNumber)")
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
    private func seat(_ wind: Wind) -> Int { (store.east + wind.rawValue) % 4 }

    private var tiles: some View {
        let order: [Wind] = [.east, .south, .west, .north]
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 16) {
                    ForEach(Array(order.enumerated()), id: \.offset) { index, wind in
                        playerTile(seat(wind)).dealIn(index)
                    }
                }
                .padding(.horizontal, 4)
            } else {
                DiamondLayout {
                    ForEach(Array(order.enumerated()), id: \.offset) { index, wind in
                        playerTile(seat(wind)).dealIn(index)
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
                Text(store.name(seat)).themeText(.name, color: Theme.navy)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Money.signed(balance))
                    .themeText(.tileMoney, color: balance < 0 ? Theme.red : Theme.navy)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
                PieSticks(status: store.pie(for: seat))
                    .frame(minHeight: 22, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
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

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 0) {
            HairLine()
            HStack(spacing: 0) {
                Button("Nobody won") { store.record(.wallGame) }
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
                NavigationLink(value: Route.hands) { Text("See all hands") }
                    .buttonStyle(BrassLinkStyle())
            }
        }
    }
}

#Preview("Table") {
    NavigationStack { TableView() }
        .environment(GameStore.sample)
        .phonePreview()
}

#Preview("Table, Bev out of pie") {
    NavigationStack { TableView() }
        .environment(GameStore.sampleBevBroke)
        .phonePreview()
}
