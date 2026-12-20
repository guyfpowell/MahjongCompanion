import SwiftUI
import UniformTypeIdentifiers

// MARK: - Opening a file

/// Holds a book that has been opened, until the person decides what to do with it.
@Observable
final class BookInbox {
    var pending: Book?
    var problem: String?

    /// Only phones with the full version can open a book.
    static func canOpen(access: Access) -> Bool { access.canUseBook }

    func open(_ url: URL, access: Access) {
        guard Book.isBookFile(url) else { return }
        guard Self.canOpen(access: access) else {
            access.requestPaywall()
            return
        }
        // Copy the file out of the security-scoped location first, then read the copy.
        do {
            let copy = try Self.copyToTemporaryFolder(url)
            defer { try? FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
            pending = try Book.read(try Data(contentsOf: copy))
        } catch BookError.newerFormat {
            problem = "This was sent from a newer version of MahjTally. Update the app to add these scores."
        } catch {
            problem = "That file isn\u{2019}t a MahjTally scores file."
        }
    }

    /// Copies `url` (which may be security-scoped, as from Messages, Mail or Files) into a folder of its own.
    static func copyToTemporaryFolder(_ url: URL) throws -> URL {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("incoming-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: copy)
        return copy
    }
}

// MARK: - 17 Send the book

struct SendBookView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var file: URL?
    @State private var sharing = false

    var body: some View {
        let counts = store.bookCounts
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Pass on the scores").themeText(.title).minimumScaleFactor(0.5).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button("Close") { dismiss() }.buttonStyle(BrassLinkStyle())
            }
            .padding(.top, 28)
            Text("For whoever tracks next time").themeText(.label).padding(.top, 2)

            BookTiles().padding(.top, 12)

            HairLine().padding(.top, 8)
            CountRow(figure: "\(counts.sessions)", text: counts.sessions == 1 ? "session" : "sessions")
            CountRow(figure: "\(counts.crew)", text: counts.crew == 1 ? "player in your group" : "players in your group")
            CountRow(figure: Money.plain(counts.owedTotal),
                     text: "still owed, in \(counts.owedCount) payment\(counts.owedCount == 1 ? "" : "s")")
            CountRow(figure: counts.pie.map { "$\($0 / 100)" } ?? "No limit",
                     text: counts.pie == nil ? "on losses, and your other house rules" : "pie, and your other house rules")

            Text("Send it by text, WhatsApp or AirDrop. They need the full version. When they\u{2019}ve played, they send it back the same way.")
                .themeText(.body)
                .padding(.top, 18)

            Spacer(minLength: 16)

            if file != nil {
                Button("Pass on the scores") { sharing = true }
                    .buttonStyle(LacquerButtonStyle())
            } else {
                Button("Pass on the scores") {}.buttonStyle(LacquerButtonStyle()).disabled(true)
            }
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.bottom, 16)
        .tableScreen()
        .task { file = prepare() }
        .sheet(isPresented: $sharing) {
            if let file {
                ActivityView(file: file, message: shareMessage)
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
        }
    }

    /// Goes with the file, so the person receiving it knows what to do.
    private var shareMessage: String {
        let name = store.library.ownerName.flatMap { $0.isEmpty ? nil : $0 }
        return "\(name.map { "Scores from \($0)" } ?? "MahjTally scores"). Tap the file, then Share, then MahjTally."
    }

    /// Writes the book to a temporary file so the share sheet can send it as an attachment.
    private func prepare() -> URL? {
        let book = store.makeBook()
        guard let data = try? book.fileData() else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("book", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(book.fileName)
        do { try data.write(to: url, options: .atomic) } catch { return nil }
        return url
    }
}

// MARK: - 18 Receive the book

struct ReceiveBookView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let book: Book

    var body: some View {
        let summary = store.summary(of: book)
        let sender = book.sender.flatMap { $0.isEmpty ? nil : $0 }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Button(summary.isEmpty ? "Done" : "Not now") { dismiss() }.buttonStyle(BrassLinkStyle())
            }
            .padding(.top, 8)

            Text("Sent\(sender.map { " by \($0)" } ?? "") \u{00B7} \(book.sentAt.formatted(.dateTime.day().month(.abbreviated).hour().minute()))")
                .themeText(.label, color: Theme.brassLink)
                .padding(.top, 14)
            Text(summary.isEmpty ? "You\u{2019}re already up to date"
                                 : sender.map { "Scores from \($0)" } ?? "Scores received")
                .themeText(.longTitle)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)

            BookTiles().padding(.top, 12)

            if summary.isEmpty {
                Text("Everything in these scores is already on this phone, so nothing was changed.")
                    .themeText(.body).padding(.top, 12)
            } else {
                HairLine().padding(.top, 8)
                if summary.newSessions > 0 {
                    CountRow(figure: "\(summary.newSessions)",
                             text: "new session\(summary.newSessions == 1 ? "" : "s") since you sent it")
                }
                if summary.updatedSessions > 0 {
                    CountRow(figure: "\(summary.updatedSessions)",
                             text: "session\(summary.updatedSessions == 1 ? "" : "s") changed")
                }
                if !summary.newPlayers.isEmpty {
                    CountRow(figure: "\(summary.newPlayers.count)",
                             text: "new player\(summary.newPlayers.count == 1 ? "" : "s"), \(list(summary.newPlayers))")
                }
                if summary.renamedPlayers > 0 {
                    CountRow(figure: "\(summary.renamedPlayers)",
                             text: "player\(summary.renamedPlayers == 1 ? "" : "s") renamed")
                }
                if summary.newlyPaid > 0 {
                    CountRow(figure: "\(summary.newlyPaid)", text: "payments ticked off")
                }
                if summary.rulesUpdated {
                    CountRow(figure: "1", text: "change to the house rules")
                }
                CountRow(figure: Money.plain(summary.owedTotal), text: "still owed in total")

                Text("Everything already on this phone stays. Only what\u{2019}s new is added.")
                    .themeText(.body).padding(.top, 18)
            }

            Spacer(minLength: 16)

            if !summary.isEmpty {
                Button("Add to my scores") {
                    store.receive(book)
                    dismiss()
                }
                .buttonStyle(LacquerButtonStyle())
            }
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.bottom, 16)
        .tableScreen()
    }

    private func list(_ names: [String]) -> String {
        names.count <= 2 ? names.joined(separator: " and ") : "\(names[0]), \(names[1]) and \(names.count - 2) more"
    }
}

#Preview("Pass on the scores") {
    SendBookView().environment(GameStore.sampleOwing).phonePreview()
}

// MARK: - The share sheet

/// The system share sheet with the scores file and a line of text. The file is always offered
/// as a file of type `com.mahjtally.book`, never as text or JSON data.
private struct ActivityView: UIViewControllerRepresentable {
    let file: URL
    let message: String

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [message, ScoresFileItem(file: file)], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private final class ScoresFileItem: NSObject, UIActivityItemSource {
    let file: URL
    init(file: URL) { self.file = file }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { file }

    func activityViewController(_ controller: UIActivityViewController,
                                itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { file }

    func activityViewController(_ controller: UIActivityViewController,
                                dataTypeIdentifierForActivityType activityType: UIActivity.ActivityType?) -> String {
        "com.mahjtally.book"
    }

    func activityViewController(_ controller: UIActivityViewController,
                                subjectForActivityType activityType: UIActivity.ActivityType?) -> String { file.lastPathComponent }
}
