import SwiftUI

/// Still owed: every unticked payment from ended sessions, grouped by who owes.
/// Tick them off here too. Payments ticked while this screen is open stay in place, struck
/// through, so a slip can be undone; they are gone the next time it opens.
struct StillOwedView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var tickedHere: Set<String> = []

    var body: some View {
        let groups = store.stillOwed(alsoShowing: tickedHere)
        let unpaid = groups.flatMap(\.payments).filter { !$0.paid }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Still owed")
                        .themeText(.title)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Done") { dismiss() }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 28)

                Text(unpaid.isEmpty
                     ? "Nothing owed. Everyone is square."
                     : "\(Money.plain(unpaid.reduce(0) { $0 + $1.amount })) across \(unpaid.count) payment\(unpaid.count == 1 ? "" : "s")")
                    .themeText(.label)
                    .padding(.top, 2)

                ForEach(groups) { group in
                    section(group).padding(.top, 22)
                }

                if !groups.isEmpty {
                    Text("Each night is settled on its own. Nothing here is netted against another session.")
                        .themeText(.body)
                        .padding(.top, 16)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .tableScreen()
    }

    private func section(_ group: OwedGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                TileSurface(corner: 10, edge: 6) {
                    Text(String(group.player.name.prefix(1)).uppercased())
                        .themeText(.lettering, color: Theme.navy)
                        .frame(width: 44, height: 44)
                }
                .frame(width: 44)
                .accessibilityHidden(true)
                Text("\(group.player.name) owes")
                    .themeText(.heading)
                    .font(AppFonts.marcellus(32, relativeTo: .title))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(Money.plain(group.total)).themeText(.money, color: Theme.heroAmount)
            }
            .padding(.bottom, 12)
            .accessibilityElement(children: .combine)

            HairLine()
            ForEach(group.payments) { record in
                PaymentLine(text: "to \(record.to.name)", amount: record.amount,
                            subtitle: Dates.long(record.sessionDate), ticked: record.paid) {
                    if !record.paid { tickedHere.insert(record.key) }
                    store.setPaid(!record.paid, record)
                }
                HairLine()
            }
        }
    }
}

extension GameStore {
    /// An ended session with unpaid payments, for previews.
    static var sampleOwing: GameStore {
        let store = GameStore.sampleCrew
        store.endSession()
        return store
    }
}

#Preview("Still owed") {
    NavigationStack { StillOwedView() }
        .environment(GameStore.sampleOwing)
        .phonePreview()
}
