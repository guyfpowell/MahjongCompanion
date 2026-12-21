import SwiftUI

extension Session {
    /// Who took the session: the top net total, or "All square" / "Honours even".
    var resultTitle: String {
        let totals = self.totals
        guard let top = totals.balances.max(), top > 0 else { return "All square" }
        let leaders = totals.balances.indices.filter { totals.balances[$0] == top }
        return leaders.count == 1 ? "\(totals.players[leaders[0]].name) won" : "Honours even"
    }

    /// What the winner took, if anyone is ahead.
    var topAmount: Int? {
        guard let top = totals.balances.max(), top > 0 else { return nil }
        return top
    }

    var tableCount: Int { 1 + (addedTables?.count ?? 0) }

    var allHands: Int { handsPlayed + (addedTables ?? []).reduce(0) { $0 + $1.handCount } }
}

/// History: every session, newest first. Open one to see its line-ups, hands and settle-up.
struct HistoryView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var allTime = false

    private var year: Int { Calendar.current.component(.year, from: store.now()) }

    private var sessions: [Session] {
        let all = store.endedSessions
        return allTime ? all : all.filter { Calendar.current.component(.year, from: Standings.date(of: $0)) == year }
    }

    var body: some View {
        let sessions = self.sessions
        PageScroll {
            VStack(alignment: .leading, spacing: 0) {
                BackHomeButton().padding(.top, 4)
                Text("History")
                    .themeText(.title)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 8)

                Text("\(sessions.count) session\(sessions.count == 1 ? "" : "s") \(allTime ? "in all" : "this year")")
                    .themeText(.label)
                    .padding(.top, 2)

                Groove(options: [false, true],
                       selection: Binding(get: { allTime }, set: { allTime = $0 ?? false })) {
                    $0 ? "All time" : "This year"
                }
                .padding(.top, 20)

                if sessions.isEmpty {
                    Text("Nothing here yet. Sessions you end are kept here.")
                        .themeText(.label)
                        .padding(.top, 24)
                }

                VStack(spacing: 0) {
                    ForEach(sessions) { session in
                        NavigationLink(value: Route.session(session.id)) { row(session) }
                            .buttonStyle(.plain)
                        HairLine()
                    }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .tableScreen()
    }

    private func row(_ session: Session) -> some View {
        let date = Standings.date(of: session)
        let unpaid = store.unpaidCount(in: session)
        return HStack(alignment: .center, spacing: 16) {
            DateTile(date: date)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.resultTitle).themeText(.lettering)
                    .font(AppFonts.marcellus(28, relativeTo: .title2))
                    .lineLimit(1)
                (Text(detail(session)) + Text(unpaid > 0 ? " \u{00B7} \(unpaid) unpaid" : "")
                    .foregroundColor(Theme.warningOnRack))
                    .themeText(.label)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let amount = session.topAmount {
                Text(Money.signed(amount)).themeText(.money, color: Theme.heroAmount)
                    .fixedSize()
            }
        }
        .padding(.vertical, 16)
        .frame(minHeight: 84)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func detail(_ session: Session) -> String {
        let players = session.totals.players.count
        let hands = session.handsPlayed
        return "\(players) players \u{00B7} \(hands) game\(hands == 1 ? "" : "s")"
    }
}

/// A small tile with the day over the month: "18 DEC".
struct DateTile: View {
    let date: Date

    var body: some View {
        TileSurface(corner: 12, edge: 6) {
            VStack(spacing: 0) {
                Text(date.formatted(.dateTime.day()))
                    .themeText(.money, color: Theme.navy)
                Text(date.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .font(AppFonts.jost(14, medium: true, relativeTo: .footnote))
                    .foregroundStyle(Theme.tileRed)
            }
            .frame(width: 56, height: 58)
        }
        .frame(width: 56)
        .accessibilityHidden(true)
    }
}

// MARK: - One session

/// A past session, read only apart from ticking payments.
struct SessionDetailView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let sessionID: UUID

    var body: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 4)

                if let session = store.library.sessions.first(where: { $0.id == sessionID }) {
                    content(session)
                } else {
                    Text("This session isn\u{2019}t here any more.").themeText(.label).padding(.top, 24)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .tableScreen()
    }

    @ViewBuilder
    private func content(_ session: Session) -> some View {
        let totals = session.totals
        let records = store.paymentRecords(for: session)

        Text(Dates.long(Standings.date(of: session))).themeText(.label, color: Theme.brassLink).padding(.top, 8)
        Text(session.resultTitle).themeText(.longTitle).accessibilityAddTraits(.isHeader)
        if let amount = session.topAmount {
            Text(Money.signed(amount)).themeText(.hero).minimumScaleFactor(0.5).lineLimit(1)
        }

        Text("Settle up").themeText(.heading).padding(.top, 30)
        VStack(alignment: .leading, spacing: 0) {
            HairLine()
            if records.isEmpty {
                Text("All square. Nobody paid anyone.").themeText(.label).padding(.vertical, 14)
                HairLine()
            }
            ForEach(records) { record in
                PaymentLine(text: record.words, amount: record.amount, ticked: record.paid) {
                    store.setPaid(!record.paid, record)
                }
                HairLine()
            }
        }
        .padding(.top, 8)

        Text("Standings").themeText(.heading).padding(.top, 30)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(totals.players.indices.sorted { totals.balances[$0] > totals.balances[$1] }, id: \.self) { index in
                HStack(spacing: 12) {
                    // A name that is too long ends in "…"; the wins and the money are always whole.
                    Text(totals.players[index].name).themeText(.name).lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(totals.wins[index]) \(totals.wins[index] == 1 ? "win" : "wins")").themeText(.label)
                        .fixedSize()
                    Text(Money.signed(totals.balances[index])).themeText(.lettering)
                        .frame(minWidth: 92, alignment: .trailing)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 12)

        ForEach(Array(session.lineUps.enumerated()), id: \.element.id) { index, lineUp in
            lineUpSection(lineUp, number: index + 1, of: session.lineUps.count)
        }
    }

    private func lineUpSection(_ lineUp: LineUp, number: Int, of count: Int) -> some View {
        let view = GameStore(game: lineUp.game, inProgress: false)
        let rows = view.handRows
        return VStack(alignment: .leading, spacing: 0) {
            Text(count > 1 ? "Line-up \(number)" : "Games").themeText(.heading).padding(.top, 30)
            Text(lineUp.players.map(\.name).joined(separator: ", ")).themeText(.label).padding(.top, 2)
            HairLine().padding(.top, 12)
            ForEach(rows) { row in
                LedgerRowView(row: row)
                HairLine()
            }
        }
    }
}

extension GameStore {
    /// A few ended sessions, for previews.
    static var sampleHistory: GameStore {
        let store = GameStore.sampleCrew
        store.endSession()
        return store
    }
}

#Preview("History") {
    NavigationStack { HistoryView() }
        .environment(GameStore.sampleHistory)
        .phonePreview()
}
