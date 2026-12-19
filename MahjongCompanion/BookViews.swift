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
        guard url.pathExtension.lowercased() == Book.fileExtension else { return }
        guard Self.canOpen(access: access) else {
            access.requestPaywall()
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            pending = try Book.read(try Data(contentsOf: url))
        } catch BookError.newerFormat {
            problem = "These scores were made by a newer version of MahjTally. Update the app to open them."
        } catch {
            problem = "That file isn\u{2019}t a MahjTally scores file."
        }
    }
}

// MARK: - The tiles

/// Three tiles with the East wind on top, as on Home but smaller.
struct BookTiles: View {
    private func face<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        TileSurface(corner: 14, edge: 9) {
            content().frame(width: 96, height: 118)
        }
        .frame(width: 96)
    }

    var body: some View {
        ZStack {
            face { Color.clear }.rotationEffect(.degrees(-8)).offset(x: -40, y: 10)
            face { Color.clear }.rotationEffect(.degrees(8)).offset(x: 40, y: 10)
            face {
                VStack(spacing: 2) {
                    Text("E").themeText(.tileLetter, color: Theme.tileRed)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    TileArt(name: "wind-east", ink: Theme.red).padding(.horizontal, 6)
                }
                .padding(8)
            }
            .zIndex(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 170)
        .accessibilityHidden(true)
    }
}

/// "14  sessions": a big number in brass beside what it counts.
private struct CountRow: View {
    let figure: String
    let text: String

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(figure)
                    .themeText(.lettering, color: Theme.heroAmount)
                    .font(AppFonts.marcellus(40, relativeTo: .title))
                    .minimumScaleFactor(0.6).lineLimit(1)
                    .frame(width: 112, alignment: .trailing)
                Text(text).themeText(.name).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 14)
            HairLine()
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 17 Send the book

struct SendBookView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var file: URL?

    var body: some View {
        let counts = store.bookCounts
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Pass on the scores").themeText(.title).minimumScaleFactor(0.5).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button("Cancel") { dismiss() }.buttonStyle(BrassLinkStyle())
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

            if let file {
                ShareLink(item: file) { Text("Pass on the scores") }
                    .buttonStyle(LacquerButtonStyle())
            } else {
                Button("Pass on the scores") {}.buttonStyle(LacquerButtonStyle()).disabled(true)
            }
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.bottom, 16)
        .tableScreen()
        .task { file = prepare() }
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
