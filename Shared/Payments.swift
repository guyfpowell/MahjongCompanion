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
