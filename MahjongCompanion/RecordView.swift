import SwiftUI

/// "Joan wins": the choices sit above, the result sits on a rack below with the one red action.
struct RecordView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let winner: Int
    /// Index of the win being corrected, or `nil` for a new hand.
    let editing: Int?
    let initial: GameEvent?
    let onFinish: () -> Void

    @State private var source: WinSource?
    @State private var value: Int?
    @State private var jokers: JokerType?
    @State private var hotWall: Bool?

    init(winner: Int, editing: Int?, initial: GameEvent?, onFinish: @escaping () -> Void) {
        self.winner = winner
        self.editing = editing
        self.initial = initial
        self.onFinish = onFinish
        if case let .win(_, source, value, jokers, hot)? = initial {
            _source = State(initialValue: source)
            _value = State(initialValue: value)
            _jokers = State(initialValue: jokers)
            _hotWall = State(initialValue: hot)
        } else {
            _hotWall = State(initialValue: false)
        }
    }

    // MARK: What the choices add up to

    private var throwsIntoHotWall: Bool {
        guard store.settings.hotWall, case .discard? = source else { return false }
        return true
    }

    /// The event the choices describe, once every question is answered.
    private var event: GameEvent? {
        guard let source, let value, let jokers else { return nil }
        return .win(winner: winner, source: source, value: value, jokers: jokers,
                    thrownInHotWall: throwsIntoHotWall && (hotWall ?? false))
    }

    private var payments: [Payment] {
        guard let event else { return [] }
        return store.payments(for: event, replacing: editing)
    }

    // MARK: Body

    var body: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(store.name(winner)) wins")
                        .themeText(.title)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Cancel") { dismiss() }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 8)

                question("Where did the last tile come from?") {
                    Groove(options: sourceOptions, selection: $source, title: sourceTitle)
                }

                if throwsIntoHotWall {
                    question("Thrown into the hot wall?") {
                        Groove(options: [false, true], selection: $hotWall) { $0 ? "Yes" : "No" }
                    }
                }

                question("Value printed on the card") {
                    ValueGrid(selection: $value)
                }

                question("Jokers in the hand") {
                    Groove(options: [JokerType.withJokers, .jokerless, .singlesAndPairs], selection: $jokers) {
                        switch $0 {
                        case .withJokers: "Some"
                        case .jokerless: "None"
                        case .singlesAndPairs: "Singles & pairs"
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        // The rack stays hidden until the source, value and jokers are all chosen.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if event != nil { rack }
        }
        .tableScreen()
    }

    private func question<Content: View>(_ text: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text).themeText(.label)
            content()
        }
        .padding(.top, 20)
    }

    private var sourceOptions: [WinSource] {
        store.others(than: winner).map { WinSource.discard(from: $0) } + [.selfPick]
    }

    private func sourceTitle(_ source: WinSource) -> String {
        switch source {
        case .discard(let thrower): "\(store.name(thrower)) threw"
        case .selfPick: "Self-picked"
        }
    }

    // MARK: Rack

    private var rack: some View {
        let made = payments
        let columns = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 24))
        return Rack {
            HStack(alignment: .firstTextBaseline) {
                Text("\(store.name(winner)) collects").themeText(.lettering)
                Spacer(minLength: 8)
                RollingAmount(cents: store.total(of: made))
            }
            HairLine()
            columns {
                ForEach(made.filter { !$0.isBet }, id: \.payer) { payment in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.payerHeading(payment)).themeText(.label)
                        Text(Money.plain(payment.paid)).themeText(.money)
                        if store.isCapped(payment) {
                            Text("Pie\u{2019}s empty").themeText(.small, color: Theme.warningOnRack)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(spoken(payment))
                }
            }
            .frame(minHeight: 60, alignment: .top)

            // The sitter-out's bet is paid on its own line.
            if let bet = store.betLine(made, inHand: editing.map(store.hand(ofEventAt:)) ?? store.state.handsEnded) {
                Text(bet)
                    .themeText(.label, color: Theme.heroAmount)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(bet)
            }

            Button(editing == nil ? "Record and deal again" : "Save correction", action: finish)
                .buttonStyle(LacquerButtonStyle())
                .disabled(event == nil)
        }
    }

    private func spoken(_ payment: Payment) -> String {
        var text = "\(store.payerHeading(payment)) \(Money.plain(payment.paid))"
        if store.isCapped(payment) { text += ", pie is empty" }
        return text
    }

    private func finish() {
        guard let event else { return }
        if let editing {
            store.replaceEvent(at: editing, with: event)
        } else {
            store.record(event)
        }
        onFinish()
    }
}

#Preview("Record a win") {
    NavigationStack {
        RecordView(winner: 2, editing: nil,
                   initial: .win(winner: 2, source: .discard(from: 3), value: 25, jokers: .jokerless),
                   onFinish: {})
    }
    .environment(GameStore.sampleBevBroke)
    .phonePreview()
}

#Preview("Record, nothing chosen") {
    NavigationStack { RecordView(winner: 2, editing: nil, initial: nil, onFinish: {}) }
        .environment(GameStore.sample)
        .phonePreview()
}
