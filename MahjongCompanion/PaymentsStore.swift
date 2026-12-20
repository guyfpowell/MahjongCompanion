import Foundation

extension GameStore {
    private var paidSet: Set<String> { Set(library.paidPayments ?? []) }

    /// The payments that settle `session`, with their ticks.
    func paymentRecords(for session: Session) -> [PaymentRecord] {
        session.paymentRecords(paid: paidSet)
    }

    func setPaid(_ paid: Bool, _ record: PaymentRecord) {
        var keys = Set(library.paidPayments ?? [])
        if paid { keys.insert(record.key) } else { keys.remove(record.key) }
        library.paidPayments = keys.sorted()
        commitLibrary()
    }

    /// Unticked payments from ended sessions, grouped by who owes, biggest debt first.
    /// `alsoShowing` keeps payments ticked a moment ago on screen so a mistake can be undone.
    func stillOwed(alsoShowing keep: Set<String> = []) -> [OwedGroup] {
        let paid = paidSet
        var byPlayer: [UUID: [PaymentRecord]] = [:]
        var names: [UUID: Player] = [:]
        for session in library.sessions where !session.isRunning && session.handsPlayed > 0 {
            for record in session.paymentRecords(paid: paid) where !record.paid || keep.contains(record.key) {
                byPlayer[record.from.id, default: []].append(record)
                names[record.from.id] = record.from
            }
        }
        return byPlayer.map { id, records in
            OwedGroup(player: names[id]!, payments: records.sorted {
                ($0.sessionDate, $0.amount) > ($1.sessionDate, $1.amount)
            })
        }
        .sorted { ($0.total, $1.player.name) > ($1.total, $0.player.name) }
    }

    /// How much is unpaid, and in how many payments.
    var owedSummary: (total: Int, count: Int) {
        let unpaid = stillOwed().flatMap(\.payments).filter { !$0.paid }
        return (unpaid.reduce(0) { $0 + $1.amount }, unpaid.count)
    }

    /// Sessions that have been played and ended, newest first.
    var endedSessions: [Session] {
        library.sessions
            .filter { !$0.isRunning && $0.handsPlayed > 0 }
            .sorted { Standings.date(of: $0) > Standings.date(of: $1) }
    }

    /// Unticked payments in one session.
    func unpaidCount(in session: Session) -> Int {
        paymentRecords(for: session).filter { !$0.paid }.count
    }
}
