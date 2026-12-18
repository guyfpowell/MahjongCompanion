import Foundation

// MARK: - A payment that settles a session

/// One payment from settling up a session ("Bev pays Joan $4.40"), and whether it has been made.
/// Every session is settled on its own: one night's debts are never netted against another's.
nonisolated struct PaymentRecord: Identifiable, Equatable, Sendable {
    let sessionID: UUID
    let sessionDate: Date
    let from: Player
    let to: Player
    /// Cents.
    let amount: Int
    var paid: Bool

    var key: String { PaymentKey.make(session: sessionID, from: from.id, to: to.id, amount: amount) }
    var id: String { key }
    var words: String { "\(from.name) pays \(to.name)" }
}

nonisolated enum PaymentKey {
    /// Identifies a payment from its session, the two players and the amount.
    static func make(session: UUID, from: UUID, to: UUID, amount: Int) -> String {
        "\(session.uuidString)|\(from.uuidString)|\(to.uuidString)|\(amount)"
    }
}

nonisolated extension Session {
    /// The fewest payments that settle this session, worked out from each player's total.
    func paymentRecords(paid: Set<String>) -> [PaymentRecord] {
        let totals = self.totals
        let date = Standings.date(of: self)
        return totals.transfers.map { transfer in
            let record = PaymentRecord(sessionID: id, sessionDate: date,
                                       from: totals.players[transfer.from], to: totals.players[transfer.to],
                                       amount: transfer.amount, paid: false)
            var made = record
            made.paid = paid.contains(record.key)
            return made
        }
    }
}

// MARK: - Still owed

/// Everything one player still owes, across sessions.
nonisolated struct OwedGroup: Identifiable, Equatable, Sendable {
    let player: Player
    let payments: [PaymentRecord]
    var id: UUID { player.id }
    /// What is still unpaid.
    var total: Int { payments.filter { !$0.paid }.reduce(0) { $0 + $1.amount } }
}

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
