import SwiftUI

/// "Tonight's hands": a ledger, newest first. Tap a win to correct it.
struct HandsView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Tonight\u{2019}s games")
                        .themeText(.longTitle)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Done") { dismiss() }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 8)

                Text("Tap a win to correct it. Every later payment is worked out again.")
                    .themeText(.label)
                    .padding(.top, 8)
                    .padding(.bottom, 20)

                let rows = store.handRows
                if rows.isEmpty {
                    Text("No games yet.").themeText(.label).padding(.top, 12)
                }
                ForEach(rows) { row in
                    ledgerRow(row)
                    HairLine()
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .tableScreen()
    }

    @ViewBuilder
    private func ledgerRow(_ row: HandRow) -> some View {
        if row.isWin, case .win(let winner, _, _, _, _) = row.event {
            NavigationLink(value: Route.record(winner: winner, editing: row.id)) { LedgerRowView(row: row) }
                .buttonStyle(.plain)
                .accessibilityHint("Correct this win")
        } else {
            LedgerRowView(row: row)
        }
    }
}

/// One line in a ledger of hands: a tile, what happened, and what changed hands.
struct LedgerRowView: View {
    let row: HandRow

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            MiniTile(art: row.art)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).themeText(.money)
                if let detail = row.detail {
                    Text(detail).themeText(.body)
                }
                if let bet = row.bet {
                    Text(bet).themeText(.body, color: Theme.brassLink)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let amount = row.amount {
                Text(Money.plain(amount)).themeText(.money, color: Theme.heroAmount)
            }
        }
        .padding(.vertical, 16)
        .frame(minHeight: Theme.minTouch)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview("Tonight's games") {
    NavigationStack { HandsView() }
        .environment(GameStore.sample)
        .phonePreview()
}
