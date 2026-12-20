import Foundation

/// What the Quick Look card (and anything else that only needs a glance) says about a scores file.
/// The numbers come from the same `Book` and `Library.owed` code the app uses, so they match.
nonisolated struct BookPreview: Equatable, Sendable {
    var sender: String?
    var sentAt: Date
    var sessionCount: Int
    /// What is still owed (in cents), and in how many payments, counting only this file's payments.
    var owedTotal: Int
    var owedCount: Int

    init(_ book: Book) {
        sender = book.sender.flatMap { $0.isEmpty ? nil : $0 }
        sentAt = book.sentAt
        sessionCount = book.sessions.count
        let owed = Library(sessions: book.sessions, paidPayments: book.paidPayments).owed
        owedTotal = owed.total
        owedCount = owed.count
    }

    /// `nil` if the data isn't a readable scores file.
    init?(data: Data) {
        guard let book = try? Book.read(data) else { return nil }
        self.init(book)
    }

    /// "Scores from Priya", or "Scores received" when the sender hasn't said.
    var heading: String { sender.map { "Scores from \($0)" } ?? "Scores received" }

    /// "Sent 20 Dec, 4:27pm"
    var sentText: String { "Sent \(Self.sentFormatter.string(from: sentAt))" }

    var sessionsText: String { sessionCount == 1 ? "session" : "sessions" }

    static let instruction = "To add these, tap Share, then MahjTally."

    private static var sentFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMM, h:mma"
        formatter.amSymbol = "am"
        formatter.pmSymbol = "pm"
        return formatter
    }
}
