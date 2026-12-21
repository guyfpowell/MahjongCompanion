import SwiftUI

/// "What happened?": four tall tiles, then a short form with the ruling on the rack.
struct ProblemView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let onFinish: () -> Void

    /// The four things that can go wrong.
    enum Kind: CaseIterable, Identifiable {
        case wrongTile, falseMahjong, wrongDead, dead

        var id: Self { self }

        /// Heading on the tile and on the form.
        var title: String {
            switch self {
            case .wrongTile: "Someone named the wrong tile"
            case .falseMahjong: "Mahjong called by mistake"
            case .wrongDead: "A hand was wrongly called dead"
            case .dead: "A hand is dead"
            }
        }

        var explanation: String {
            switch self {
            case .wrongTile: "Then another player called mahjong on it"
            case .falseMahjong: "The winning hand turned out not to be valid"
            case .wrongDead: "It was fine after all"
            case .dead: "Wrong tile count, or a set that can\u{2019}t be right"
            }
        }

        var art: HandArt {
            switch self {
            case .wrongTile: .oneDot
            case .falseMahjong: .dragonRed
            case .wrongDead: .dragonGreen
            case .dead: .dragonWhite
            }
        }
    }

    /// Stands for "no one" in the second question of a mistaken mahjong.
    private static let noOne = -1

    @State private var kind: Kind?
    @State private var by: Int?
    @State private var other: Int?
    @State private var value: Int?

    /// `startingAt` and the answers let previews open straight on a filled-in form.
    init(onFinish: @escaping () -> Void, startingAt kind: Kind? = nil,
         by: Int? = nil, other: Int? = nil, value: Int? = nil) {
        self.onFinish = onFinish
        _kind = State(initialValue: kind)
        _by = State(initialValue: by)
        _other = State(initialValue: other)
        _value = State(initialValue: value)
    }

    var body: some View {
        Group {
            if let kind {
                form(kind)
            } else {
                picker
            }
        }
        .tableScreen()
        .animation(.easeInOut(duration: 0.25), value: kind)
    }

    // MARK: Level one: four tiles

    private var picker: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text("What happened?")
                        .themeText(.longTitle)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Cancel") { dismiss() }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 8)

                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(spacing: 20) {
                            ForEach(Kind.allCases) { tall($0) }
                        }
                    } else {
                        Grid(horizontalSpacing: 16, verticalSpacing: 20) {
                            GridRow { tall(.wrongTile); tall(.falseMahjong) }
                            GridRow { tall(.wrongDead); tall(.dead) }
                        }
                    }
                }
                .padding(.top, 28)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, Theme.pagePadding)
        }
    }

    private func tall(_ kind: Kind) -> some View {
        Button {
            reset()
            self.kind = kind
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                TileArt(name: kind.art.assetName, ink: kind.art.ink, original: kind.art.keepsOwnColours)
                    .frame(width: 88, height: 88)
                    .padding(.top, 14)
                Spacer(minLength: 12)
                Text(kind.title)
                    .themeText(.lettering, color: Theme.navy)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(kind.explanation)
                    .themeText(.body, color: Theme.tileSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .frame(minHeight: 280)
        }
        .buttonStyle(TileButtonStyle(corner: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.title). \(kind.explanation)")
    }

    private func reset() {
        by = nil
        other = nil
        value = nil
    }

    // MARK: Level two: the form

    private func form(_ kind: Kind) -> some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(kind.title)
                        .themeText(.longTitle)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Back") { self.kind = nil }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 8)

                switch kind {
                case .wrongTile:
                    question("Who named it wrong?") { players(selection: $by, excluding: nil) }
                    question("Who called mahjong?") { players(selection: $other, excluding: by) }
                    cardValue
                case .falseMahjong:
                    question("Who called it?") { players(selection: $by, excluding: nil) }
                    question("Who had the only hand left?") {
                        players(selection: $other, excluding: by, includingNoOne: true)
                    }
                    if let other, other != Self.noOne { cardValue }
                case .wrongDead:
                    question("Who called it dead?") { players(selection: $by, excluding: nil) }
                    question("Whose hand was fine?") { players(selection: $other, excluding: by) }
                case .dead:
                    question("Whose hand is dead?") { players(selection: $by, excluding: nil) }
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { rack(kind) }
        .onChange(of: by) { _, new in
            if other == new { other = nil }
        }
    }

    private var cardValue: some View {
        question("Value printed on the card") { ValueGrid(selection: $value) }
    }

    private func question<Content: View>(_ text: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text).themeText(.label)
            content()
        }
        .padding(.top, 20)
    }

    /// A groove of the four players, in seat order.
    private func players(selection: Binding<Int?>, excluding: Int?, includingNoOne: Bool = false) -> some View {
        let seats = store.seated.filter { $0 != excluding }
        return Groove(options: seats + (includingNoOne ? [Self.noOne] : []), selection: selection) {
            $0 == Self.noOne ? "No one" : store.name($0)
        }
    }

    // MARK: Rack

    /// The event the answers describe, once every question has one.
    private func event(_ kind: Kind) -> GameEvent? {
        guard let by else { return nil }
        switch kind {
        case .wrongTile:
            guard let other, let value else { return nil }
            return .wrongTileNamed(by: by, winner: other, value: value)
        case .falseMahjong:
            guard let other else { return nil }
            if other == Self.noOne { return .abandoned(caller: by) }
            guard let value else { return nil }
            return .falseMahjong(by: by, survivor: other, value: value)
        case .wrongDead:
            guard let other else { return nil }
            return .wrongChallenge(by: by, to: other)
        case .dead:
            return .markedDead(player: by)
        }
    }

    private func rack(_ kind: Kind) -> some View {
        let event = event(kind)
        let ruling = event.map { store.ruling(for: $0) }
        return Rack {
            if let ruling {
                HStack(alignment: .firstTextBaseline) {
                    Text(ruling.headline).themeText(.lettering)
                    Spacer(minLength: 8)
                    if let amount = ruling.amount { RollingAmount(cents: amount) }
                }
                Text(ruling.note).themeText(.label)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Answer the questions above and the ruling appears here.")
                    .themeText(.label)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(event?.endsHand == false ? "Record and play on" : "Record and deal again") {
                guard let event else { return }
                store.record(event)
                onFinish()
            }
            .buttonStyle(LacquerButtonStyle())
            .disabled(event == nil)
        }
    }
}

#Preview("What happened?") {
    NavigationStack { ProblemView(onFinish: {}) }
        .environment(GameStore.sample)
        .phonePreview()
}

#Preview("Get a ruling") {
    NavigationStack {
        ProblemView(onFinish: {}, startingAt: .wrongTile, by: 3, other: 0, value: 30)
    }
    .environment(GameStore.sample)
    .phonePreview()
}
