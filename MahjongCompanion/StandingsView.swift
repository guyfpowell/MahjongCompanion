import SwiftUI

/// Standings: each player's net total and wins, this year or all time, best first.
struct StandingsView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var showAllTime = false

    private var year: Int { Calendar.current.component(.year, from: store.now()) }
    private var range: StandingsRange { showAllTime ? .allTime : .year(year) }

    var body: some View {
        let rows = store.standings(for: range)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 4)

                hero(rows).padding(.top, 8)

                Groove(options: [false, true],
                       selection: Binding(get: { showAllTime }, set: { showAllTime = $0 ?? false })) {
                    $0 ? "All time" : "This year"
                }
                .padding(.top, 24)

                if rows.isEmpty {
                    Text(showAllTime ? "No sessions yet. Standings appear once a session has been played."
                                     : "Nothing played in \(String(year)) yet.")
                        .themeText(.label)
                        .padding(.top, 24)
                }

                let most = rows.map(\.wins).max() ?? 0
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        line(rank: index + 1, row: row, most: most)
                        HairLine()
                    }
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .tableScreen()
    }

    // MARK: Hero

    @ViewBuilder
    private func hero(_ rows: [StandingRow]) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title(rows))
                    .themeText(.longTitle)
                    .accessibilityAddTraits(.isHeader)
                if let top = rows.first, top.net > 0 {
                    Text(Money.signed(top.net))
                        .themeText(.hero)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize, rows.first.map({ $0.net > 0 }) == true {
                leaderTile
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func title(_ rows: [StandingRow]) -> String {
        let when = showAllTime ? "all time" : String(year)
        guard let top = rows.first, top.net > 0 else { return "Standings \(when)" }
        return "\(top.name) leads \(when)"
    }

    private var leaderTile: some View {
        TileSurface(corner: 18, edge: 12) {
            VStack(spacing: 4) {
                Text("W").themeText(.tileLetter, color: Theme.tileRed)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                TileArt(name: "wind-west", ink: Theme.navy).frame(width: 84)
            }
            .padding(10)
            .frame(width: 120, height: 146)
        }
        .frame(width: 120, height: 158)
        .rotationEffect(.degrees(5))
        .accessibilityHidden(true)
    }

    // MARK: Rows

    private func line(rank: Int, row: StandingRow, most: Int) -> some View {
        let dots = most > 0 && row.wins > 0 ? max(1, Int((5 * Double(row.wins) / Double(most)).rounded())) : 0
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(rank). \(row.name)").themeText(.name)
                    Text("\(winsText(row.wins)), \(Money.signed(row.net))").themeText(.lettering)
                }
            } else {
                HStack(spacing: 12) {
                    Text("\(rank)").themeText(.lettering, color: Theme.brassLink)
                        .frame(width: 22, alignment: .leading)
                    Text(row.name).themeText(.name)
                        .lineLimit(1)
                        .frame(width: 72, alignment: .leading)
                    HStack(spacing: 4) {
                        ForEach(0..<dots, id: \.self) { WinDot(green: $0 % 2 == 1).scaleEffect(0.85) }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityHidden(true)
                    Text(winsText(row.wins)).themeText(.label)
                    Text(Money.signed(row.net))
                        .themeText(.lettering, color: row.net < 0 ? Theme.warningOnRack : Theme.text)
                        .frame(minWidth: 92, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, 18)
        .accessibilityElement(children: .combine)
    }

    private func winsText(_ wins: Int) -> String { "\(wins) \(wins == 1 ? "win" : "wins")" }
}

#Preview("Standings") {
    NavigationStack { StandingsView() }
        .environment(GameStore.sampleCrew)
        .phonePreview()
}
