import SwiftUI

/// "Take your seats": four wind tiles on a rack with the names written on them,
/// then the house rules in grooves, then the one red action.
struct SetupView: View {
    let store: GameStore

    @State private var names: [String]
    @State private var choice: LossLimitChoice
    @State private var jokerlessDoubles: Bool?
    @State private var hotWall: Bool?
    @FocusState private var focused: Int?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(store: GameStore) {
        self.store = store
        let saved = store.names
        _names = State(initialValue: Wind.allCases.indices.map { saved.indices.contains($0) ? saved[$0] : "" })
        _choice = State(initialValue: store.limitChoice)
        _jokerlessDoubles = State(initialValue: store.settings.jokerlessDoubles)
        _hotWall = State(initialValue: store.settings.hotWall)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Take your seats")
                    .themeText(.title)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 36)

                seats.padding(.top, 28)

                RackRail().padding(.top, -4)

                Text("Tap a tile to change a name. East deals first.")
                    .themeText(.body)
                    .padding(.top, 20)

                Text("House rules")
                    .themeText(.heading)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 40)

                pieRule.padding(.top, 14)

                rule("Winning without jokers") {
                    Groove(options: [true, false], selection: $jokerlessDoubles) { $0 ? "Pays double" : "No bonus" }
                }
                rule("Hot wall") {
                    Groove(options: [false, true], selection: $hotWall) { $0 ? "Thrower pays all" : "Not playing it" }
                }

                Button("Deal the first hand", action: deal)
                    .buttonStyle(LacquerButtonStyle())
                    .padding(.top, 44)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, Theme.pagePadding)
        }
        .scrollDismissesKeyboardIfAvailable()
        .tableScreen()
    }

    // MARK: Seats

    private var seats: some View {
        let columns = typeSize.isAccessibilitySize
            ? [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
            : Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)
        return LazyVGrid(columns: columns, spacing: 16) {
            ForEach(Wind.allCases, id: \.self) { wind in
                seat(wind).dealIn(wind.rawValue)
            }
        }
        .padding(.horizontal, 4)
    }

    private func seat(_ wind: Wind) -> some View {
        let index = wind.rawValue
        return TileSurface {
            VStack(spacing: 8) {
                Text(wind.letter)
                    .themeText(.tileLetter, color: Theme.tileRed)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                TileArt(name: wind.artName, ink: Theme.navy)
                    .frame(maxWidth: 74)
                Rectangle().fill(Theme.tileRule).frame(height: 1).padding(.top, 4)
                TextField("Name", text: $names[index])
                    .themeText(.name, color: Theme.navy)
                    .multilineTextAlignment(.center)
                    .textFieldStyle(.plain)
                    .nameFieldTraits()
                    .focused($focused, equals: index)
                    .onSubmit { focused = index < 3 ? index + 1 : nil }
                    .frame(minHeight: Theme.minTouch)
                    .accessibilityLabel("\(wind.name) seat name")
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .frame(minHeight: 180, alignment: .top)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = index }
    }

    // MARK: Rules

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
        let cleaned = names.enumerated().map { index, name in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? Wind.allCases[index].name : trimmed
        }
        let settings = GameSettings(lossLimit: choice.limit,
                                    jokerlessDoubles: jokerlessDoubles ?? true,
                                    hotWall: hotWall ?? false)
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
        .phonePreview()
}
