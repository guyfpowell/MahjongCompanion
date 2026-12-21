import SwiftUI

/// "Take your seats": wind tiles on a rack with the names written on them, the house rules
/// in a line, then the one red action. Four or five can play; with five, one sits out each hand.
struct SetupView: View {
    let store: GameStore

    @State private var names: [String]
    @State private var fifth: Bool
    @State private var choice: LossLimitChoice
    @State private var jokerlessDoubles: Bool?
    @State private var hotWall: Bool?
    @State private var sitterOutBets: Bool?
    @State private var showingRules = false
    /// Full version: the crew members seated so far, in seat order.
    @State private var picked: [CrewMember] = []
    @State private var addingCrewMember = false
    @State private var newCrewName = ""
    @FocusState private var focused: Int?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(Access.self) private var access

    init(store: GameStore) {
        self.store = store
        let saved = store.names
        _names = State(initialValue: (0..<GameState.maxPlayers).map { saved.indices.contains($0) ? saved[$0] : "" })
        _fifth = State(initialValue: saved.count == GameState.maxPlayers)
        _choice = State(initialValue: store.limitChoice)
        _jokerlessDoubles = State(initialValue: store.settings.jokerlessDoubles)
        _hotWall = State(initialValue: store.settings.hotWall)
        _sitterOutBets = State(initialValue: store.settings.sitterOutBets)
    }

    /// Everyone seats people from the crew. (The typed-names path below is no longer reached.)
    private var fromCrew: Bool { true }

    private var seatCount: Int {
        fromCrew ? min(GameState.maxPlayers, max(GameState.playerCount, picked.count))
                 : (fifth ? GameState.maxPlayers : GameState.playerCount)
    }

    private var hasFifth: Bool { seatCount == GameState.maxPlayers }

    private var canDeal: Bool { !fromCrew || picked.count >= GameState.minPlayers }

    var body: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Take your seats")
                        .themeText(.title)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Cancel", action: cancel).buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 28)

                seats.padding(.top, 24)

                RackRail().padding(.top, -4)

                Text(helperText)
                    .themeText(.body)
                    .padding(.top, 20)

                if fromCrew {
                    crewPicker.padding(.top, 26)
                } else {
                    Button(fifth ? "Just four players" : "Add a fifth player") {
                        withAnimation(.easeInOut(duration: 0.25)) { fifth.toggle() }
                    }
                    .buttonStyle(BrassLinkStyle())
                }

                rulesLine.padding(.top, 28)

                Button("Deal the first game", action: deal)
                    .buttonStyle(LacquerButtonStyle())
                    .disabled(!canDeal)
                    .padding(.top, 36)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, Theme.pagePadding)
        }
        .scrollDismissesKeyboardIfAvailable()
        .tableScreen()
        .sheet(isPresented: $showingRules) { rulesSheet }
        .alert("Add to your group", isPresented: $addingCrewMember) {
            TextField("Name", text: $newCrewName)
            Button("Add") {
                if let member = store.addCrewMember(name: newCrewName), !picked.contains(member),
                   picked.count < GameState.maxPlayers {
                    picked.append(member)
                }
                newCrewName = ""
            }
            Button("Cancel", role: .cancel) { newCrewName = "" }
        }
        .onAppear(perform: seatThePlayersAlreadyHere)
    }

    private var helperText: String {
        if fromCrew {
            return "Tap who\u{2019}s here, in seat order from East. Play with 3 or 4; a fifth sits out each game in turn."
        }
        return hasFifth
            ? "Tap a tile to change a name. East deals first. The fifth player sits out each game in turn."
            : "Tap a tile to change a name. East deals first."
    }

    /// Change players: the people already at the table are seated again.
    private func seatThePlayersAlreadyHere() {
        guard fromCrew, picked.isEmpty else { return }
        let here = store.names.enumerated().compactMap { index, name in
            name.isEmpty ? nil : Player(id: store.playerIDs.indices.contains(index) ? store.playerIDs[index] : UUID(),
                                        name: name)
        }
        picked = store.crewMembers(for: here)
    }

    // MARK: Crew

    /// Everyone in the crew, most recent first. Seated people are ivory tiles.
    private var crewPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your group").themeText(.heading)
            FlowRows(spacing: 4, minHeight: Theme.minTouch + 4) {
                ForEach(store.crew) { member in crewChip(member) }
                Button { addingCrewMember = true } label: {
                    Text("+ New").themeText(.link)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: Theme.minTouch + 4)
                }
                .buttonStyle(.plain)
            }
            .padding(6)
            .padding(.bottom, 4)
            .background { GrooveTrack() }
            .animation(.spring(duration: 0.3, bounce: 0.2), value: picked)
        }
    }

    private func crewChip(_ member: CrewMember) -> some View {
        let seated = picked.contains(member)
        return Button { toggle(member) } label: {
            Text(member.name)
                .themeText(.option, color: seated ? Theme.navy : Theme.text)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: Theme.minTouch + 4)
        }
        .buttonStyle(.plain)
        .background {
            if seated { TileSurface(corner: 14, edge: 6, reserveEdge: false) { Color.clear } }
        }
        .accessibilityAddTraits(seated ? .isSelected : [])
        .accessibilityHint(seated ? "Takes them out of the seats" : "Seats them")
    }

    private func toggle(_ member: CrewMember) {
        if let at = picked.firstIndex(of: member) {
            picked.remove(at: at)
        } else if picked.count < GameState.maxPlayers {
            picked.append(member)
        }
    }

    private func cancel() {
        if store.canReturnToPreviousLineUp {
            store.returnToPreviousLineUp()
        } else {
            store.cancelEmptySession()
        }
    }

    // MARK: Seats

    private var seats: some View {
        SeatsLayout(shown: seatCount, twoColumns: typeSize.isAccessibilitySize) {
            ForEach(0..<GameState.maxPlayers, id: \.self) { index in
                seat(index).dealIn(index)
                    // The fifth tile is always laid out, so the height is always that of five seats and
                    // seating or unseating the fifth player never moves anything below. It is only out of
                    // sight until a fifth player is seated.
                    .opacity(index < seatCount ? 1 : 0)
                    .allowsHitTesting(index < seatCount)
                    .accessibilityHidden(index >= seatCount)
            }
        }
        .padding(.horizontal, 4)
    }

    /// The seat tiles, in one row (two to a row at the largest text sizes). Every tile is as tall as the
    /// tallest tile could ever be, with four or with five seated, so tapping a name never moves anything.
    private struct SeatsLayout: Layout {
        /// How many of the five tiles are in use (four or five).
        var shown: Int
        var twoColumns: Bool
        private let rowGap: CGFloat = 16
        private let slots = GameState.maxPlayers

        private func gap(_ columns: Int) -> CGFloat { columns == slots ? 8 : 12 }
        private func columnWidth(_ columns: Int, in width: CGFloat) -> CGFloat {
            (width - gap(columns) * CGFloat(columns - 1)) / CGFloat(columns)
        }
        private func tallest(_ subviews: Subviews, at width: CGFloat) -> CGFloat {
            subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
        }

        private func plan(width: CGFloat, subviews: Subviews) -> (columns: Int, width: CGFloat, height: CGFloat, rows: Int) {
            if twoColumns {
                let w = columnWidth(2, in: width)
                return (2, w, tallest(subviews, at: w), (slots + 1) / 2)
            }
            let height = max(tallest(subviews, at: columnWidth(GameState.playerCount, in: width)),
                             tallest(subviews, at: columnWidth(slots, in: width)))
            return (shown, columnWidth(shown, in: width), height, 1)
        }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let width = proposal.width ?? 358
            let p = plan(width: width, subviews: subviews)
            return CGSize(width: width, height: CGFloat(p.rows) * p.height + CGFloat(p.rows - 1) * rowGap)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            let p = plan(width: bounds.width, subviews: subviews)
            for (index, subview) in subviews.enumerated() {
                guard index < shown else {
                    subview.place(at: bounds.origin, anchor: .topLeading, proposal: .zero)
                    continue
                }
                let x = bounds.minX + CGFloat(index % p.columns) * (p.width + gap(p.columns))
                let y = bounds.minY + CGFloat(index / p.columns) * (p.height + rowGap)
                subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                              proposal: ProposedViewSize(width: p.width, height: p.height))
            }
        }
    }

    private func seat(_ index: Int) -> some View {
        let wind = Wind(rawValue: index)
        return TileSurface {
            VStack(spacing: 8) {
                Text(wind?.letter ?? "SITS")
                    .themeText(.tileLetter, color: wind == nil ? Theme.tileSecondary : Theme.tileRed)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                if let wind {
                    TileArt(name: wind.artName, ink: Theme.navy)
                        .frame(maxWidth: 74)
                } else {
                    Text("5").themeText(.hero, color: Theme.tileSecondary)
                        .font(AppFonts.marcellus(46, relativeTo: .largeTitle))
                        .frame(maxWidth: 74)
                }
                Rectangle().fill(Theme.tileRule).frame(height: 1).padding(.top, 4)
                if fromCrew {
                    // Same size as every other name; two lines at most, then "…".
                    NameLabel(name: picked.indices.contains(index) ? picked[index].name : "", lineGap: -4)
                        .themeText(.name, color: Theme.navy)
                        .frame(maxWidth: .infinity)
                        .frame(height: Theme.minTouch)
                } else {
                    TextField("Name", text: $names[index])
                        .themeText(.name, color: Theme.navy)
                        .multilineTextAlignment(.center)
                        .textFieldStyle(.plain)
                        .nameFieldTraits()
                        .focused($focused, equals: index)
                        .onSubmit { focused = index < seatCount - 1 ? index + 1 : nil }
                        .frame(minHeight: Theme.minTouch)
                        .accessibilityLabel(wind.map { "\($0.name) seat name" } ?? "Fifth player, sits out first")
                }
            }
            .padding(.horizontal, hasFifth ? 4 : 8)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .frame(minHeight: 180, alignment: .top)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = index }
    }

    // MARK: House rules

    /// The first `columns` subviews are the columns, each as wide as its content; the rest are
    /// dividers. Leftover width is shared equally between the gaps, and each divider sits in the
    /// middle of its gap.
    private struct RulesColumns: Layout {
        private func columnCount(_ subviews: Subviews) -> Int { (subviews.count + 1) / 2 }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let columns = subviews.prefix(columnCount(subviews))
            let sizes = columns.map { $0.sizeThatFits(.unspecified) }
            let height = sizes.map(\.height).max() ?? 0
            return CGSize(width: proposal.width ?? sizes.reduce(0) { $0 + $1.width }, height: height)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            let count = columnCount(subviews)
            let ideal = subviews.prefix(count).map { $0.sizeThatFits(.unspecified) }
            let total = ideal.reduce(0) { $0 + $1.width }
            // Too tight: shrink every column alike and let the text scale down.
            let squeeze = total > bounds.width && total > 0 ? bounds.width / total : 1
            let widths = ideal.map { $0.width * squeeze }
            let gap = count > 1 ? max(0, bounds.width - widths.reduce(0, +)) / CGFloat(count - 1) : 0
            var x = bounds.minX
            for index in 0..<count {
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                                      proposal: ProposedViewSize(width: widths[index], height: ideal[index].height))
                x += widths[index]
                if index < count - 1 {
                    subviews[count + index].place(at: CGPoint(x: x + gap / 2, y: bounds.minY), anchor: .top,
                                                  proposal: ProposedViewSize(width: 1, height: bounds.height))
                    x += gap
                }
            }
        }
    }

    private var rulesLine: some View {
        let pie = choice.limit.map { $0 % 100 == 0 ? "$\($0 / 100)" : Money.plain($0) } ?? "None"
        let jokerless = (jokerlessDoubles ?? true) ? "Double" : "No bonus"
        let wall = (hotWall ?? false) ? "On" : "Off"
        let betting = (hasFifth && (sitterOutBets ?? true)) ? "On" : "Off"
        let cells: [(label: String, value: String, muted: Bool)] = [
            ("Pie", pie, pie == "None"),
            ("Jokerless", jokerless, jokerless == "No bonus"),
            ("Hot wall", wall, wall == "Off"),
            ("Betting", betting, betting == "Off"),
        ]
        let line = Color(hex: 0xEBCB8F, opacity: 0.4)
        return Button { showingRules = true } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("House rules")
                        .font(AppFonts.marcellus(24, relativeTo: .title3))
                        .foregroundStyle(Theme.text)
                    Spacer(minLength: 8)
                    Text("Change")
                        .font(AppFonts.jost(17, medium: true, relativeTo: .body))
                        .foregroundStyle(Color(hex: 0xEBCB8F))
                }
                .padding(.bottom, 12)
                Rectangle().fill(line).frame(height: 1)
                RulesColumns {
                    ForEach(cells.indices, id: \.self) { index in
                        let cell = cells[index]
                        VStack(alignment: .leading, spacing: 4) {
                            Text(cell.label.uppercased())
                                .font(AppFonts.jost(12, medium: true, relativeTo: .caption))
                                .tracking(1.2)
                                .foregroundStyle(Color(hex: 0xA9C2AE))
                            // Pie only has to be wide enough for "$99".
                            ZStack(alignment: .leading) {
                                if index == 0 {
                                    Text("$99").hidden().accessibilityHidden(true)
                                }
                                Text(cell.value)
                            }
                            .font(AppFonts.marcellus(21, relativeTo: .title3))
                            .foregroundStyle(Color(hex: cell.muted ? 0xCFE0D1 : 0xF6DCA8))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    }
                    ForEach(0..<(cells.count - 1), id: \.self) { _ in
                        Rectangle().fill(line).frame(width: 1)
                    }
                }
                .padding(.vertical, 14)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("House rules. Pie \(pie). Jokerless \(jokerless). Hot wall \(wall). Betting \(betting). Change")
        .accessibilityHint("Opens the house rules")
    }

    private var rulesSheet: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("House rules")
                        .themeText(.heading)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Done") { showingRules = false }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 12)

                pieRule.padding(.top, 14)

                rule("Winning without jokers") {
                    Groove(options: [true, false], selection: $jokerlessDoubles) { $0 ? "Pays double" : "No bonus" }
                }
                rule("Hot wall") {
                    Groove(options: [false, true], selection: $hotWall) { $0 ? "Thrower pays all" : "Not playing it" }
                }
                if hasFifth {
                    rule("Sitter-out bets") {
                        Groove(options: [true, false], selection: $sitterOutBets) { $0 ? "Yes" : "No" }
                    }
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .background { TableBackground() }
        .presentationDetents([.large])
        .preferredColorScheme(.dark)
    }

    private func rule<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).themeText(.label)
            content()
        }
        .padding(.top, 26)
    }

    private var pieRule: some View {
        let selection = Binding<LossLimitChoice.Tile?>(
            get: { LossLimitChoice.Tile.allCases.first { choice.isSelected($0) } },
            set: { if let tile = $0 { choice.select(tile) } })
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Most anyone can lose (the pie)").themeText(.label)
                Spacer(minLength: 8)
                if choice.otherSelected {
                    BrassStepButton(systemName: "minus", label: "Lower the limit",
                                    enabled: choice.canLower) { choice.lower() }
                    BrassStepButton(systemName: "plus", label: "Raise the limit",
                                    enabled: choice.canRaise) { choice.raise() }
                }
            }
            Groove(options: LossLimitChoice.Tile.allCases, selection: selection, title: pieTitle, spoken: pieSpoken)
        }
    }

    private func pieTitle(_ tile: LossLimitChoice.Tile) -> String {
        switch tile {
        case .three: "$3"
        case .five: "$5"
        case .ten: "$10"
        case .other: choice.otherDollars.map { "$\($0)" } ?? "Other"
        case .noLimit: "None"
        }
    }

    private func pieSpoken(_ tile: LossLimitChoice.Tile) -> String {
        switch tile {
        case .other: choice.otherDollars.map { "Other, \($0) dollars" } ?? "Other amount"
        case .noLimit: "No limit"
        default: pieTitle(tile)
        }
    }

    // MARK: Deal

    private func deal() {
        let settings = GameSettings(lossLimit: choice.limit,
                                    jokerlessDoubles: jokerlessDoubles ?? true,
                                    hotWall: hotWall ?? false,
                                    sitterOutBets: sitterOutBets ?? true)
        if fromCrew {
            let seated = picked.prefix(seatCount)
            store.startPlaying(names: seated.map(\.name), settings: settings, limitChoice: choice,
                               players: seated.map(\.player))
            return
        }
        let cleaned = names.prefix(seatCount).enumerated().map { index, name in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? (Wind(rawValue: index)?.name ?? "Fifth") : trimmed
        }
        store.startPlaying(names: cleaned, settings: settings, limitChoice: choice)
    }
}

private extension View {
    func scrollDismissesKeyboardIfAvailable() -> some View {
        #if os(iOS)
        self.scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }
}

#Preview("Setup") {
    NavigationStack { SetupView(store: .sampleFresh) }
        .environment(Access.sample())
        .phonePreview()
}
