import Foundation
import Testing
import UniformTypeIdentifiers
import UIKit
@testable import MahjongCompanion

/// Sending the scores as a real file, and the Quick Look card for it.
@MainActor
@Suite("Sharing the scores file")
struct BookSharingTests {
    private func writeExported(_ book: Book) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("sharing-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(book.fileName)
        try book.fileData().write(to: url)
        return url
    }

    @Test func theFileIsNamedForTheDay() {
        var book = GameStore.sampleOwing.makeBook()
        book.sentAt = Date(timeIntervalSince1970: 1_797_682_500)            // 20 Dec 2026, 12:15 UTC
        let name = book.fileName
        #expect(name.hasPrefix("MahjTally scores ") && name.hasSuffix(".mahjtally"))
        #expect(name == "MahjTally scores 19 Dec.mahjtally" || name == "MahjTally scores 20 Dec.mahjtally")   // the local day
        #expect(!name.contains("json") && !name.contains(".txt"))
    }

    @Test func anExportedFileIsRecognisedAsTheBookType() throws {
        let book = GameStore.sampleOwing.makeBook()
        let url = try writeExported(book)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let type = try #require(try url.resourceValues(forKeys: [.contentTypeKey]).contentType)
        #expect(type.identifier == "com.mahjtally.book")
        #expect(UTType.mahjongBook.identifier == "com.mahjtally.book")
        #expect(type.conforms(to: .data) && type.conforms(to: .content))
        #expect(!type.conforms(to: .json) && !type.conforms(to: .text))
    }

    @Test func anExportedFileImportsThroughTheInbox() throws {
        let store = GameStore.sampleOwing
        let book = store.makeBook()
        let url = try writeExported(book)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let inbox = BookInbox()
        inbox.open(url, access: Access.sample(full: true))
        #expect(inbox.problem == nil)
        // Dates in the file are whole seconds, so compare with the book as read back.
        #expect(inbox.pending == (try Book.read(book.fileData())))
        #expect(inbox.pending?.sessions.map(\.id) == book.sessions.map(\.id))
        // A free phone gets the paywall instead, and nothing is read.
        let free = Access.sample()
        let other = BookInbox()
        other.open(url, access: free)
        #expect(other.pending == nil && free.paywallShowing)
        // The original file is left where it was.
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func theCardSaysWhatTheAppSays() throws {
        let store = GameStore.sampleOwing
        let book = store.makeBook()
        store.library.ownerName = "Priya"
        let data = try store.makeBook().fileData()
        let preview = try #require(BookPreview(data: data))
        let counts = store.bookCounts
        #expect(preview.sessionCount == counts.sessions && preview.sessionCount == book.sessions.count)
        #expect(preview.owedTotal == counts.owedTotal && preview.owedCount == counts.owedCount)
        #expect(preview.owedTotal > 0)
        // And what the app would show on receiving the same file into an empty library.
        #expect(Library().merged(with: try Book.read(data)).summary.owedTotal == preview.owedTotal)
        #expect(preview.heading == "Scores from Priya")
        #expect(BookPreview.instruction == "To add these, tap Share, then MahjTally.")
        #expect(preview.sessionsText == (preview.sessionCount == 1 ? "session" : "sessions"))
    }

    @Test func theSentLineIsDayMonthAndTime() {
        var book = GameStore.sampleOwing.makeBook()
        book.sentAt = Date(timeIntervalSince1970: 1_797_682_500)
        let text = BookPreview(book).sentText
        let pattern = /Sent \d{1,2} [A-Z][a-z]{2}, \d{1,2}:\d{2}(am|pm)/
        #expect(text.wholeMatch(of: pattern) != nil)
    }

    @Test func anUnreadableFileGivesNoPreview() {
        #expect(BookPreview(data: Data("not scores".utf8)) == nil)
        #expect(BookPreview(data: Data()) == nil)
    }

    @Test func nothingOwedMeansNoOwedFigure() throws {
        let book = GameStore.sampleFresh.makeBook()
        let preview = BookPreview(book)
        #expect(preview.owedTotal == 0 && preview.sessionCount == 0)
    }
}

/// Why a received file must open as a MahjTally file and not as JSON text.
@MainActor
@Suite("How iOS identifies the scores file")
struct BookFileTypeTests {
    @Test func theExtensionResolvesToTheBookTypeAndNotToTextOrJson() throws {
        let type = try #require(UTType(filenameExtension: "mahjtally"))
        #expect(type.identifier == "com.mahjtally.book")
        #expect(type.conforms(to: .data) && type.conforms(to: .content))
        #expect(!type.conforms(to: .json))
        #expect(!type.conforms(to: .text))
        #expect(!type.conforms(to: .plainText))
        #expect(!type.conforms(to: UTType("public.source-code")!))
        // The old extension from the first TestFlight builds is the same type.
        #expect(UTType(filenameExtension: "mahjongbook")?.identifier == "com.mahjtally.book")
    }

    @Test func theTypeClaimsNoMimeType() throws {
        let type = try #require(UTType("com.mahjtally.book"))
        #expect(type.tags[.mimeType] ?? [] == [])
        // And JSON's own MIME type still means JSON.
        #expect(UTType(mimeType: "application/json") == .json)
        #expect(UTType(mimeType: "application/json")?.identifier != "com.mahjtally.book")
    }

    @Test func theShareSheetGetsTheFileAsTheBookType() throws {
        let book = GameStore.sampleOwing.makeBook()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("share-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(book.fileName)
        try book.fileData().write(to: url)

        let item = ScoresFileItem(file: url)
        let controller = UIActivityViewController(activityItems: ["Scores", item], applicationActivities: nil)
        #expect(item.activityViewController(controller, itemForActivityType: nil) as? URL == url)
        #expect(item.activityViewController(controller, dataTypeIdentifierForActivityType: nil) == "com.mahjtally.book")
        #expect(item.activityViewController(controller, dataTypeIdentifierForActivityType: .message) == "com.mahjtally.book")
        #expect(item.activityViewController(controller, dataTypeIdentifierForActivityType: .mail) == "com.mahjtally.book")
        // What is shared is a file URL, never the JSON as a string or data.
        #expect(url.isFileURL && url.pathExtension == "mahjtally")
        let shared = try #require(item.activityViewController(controller, itemForActivityType: .message))
        #expect(!(shared is String) && !(shared is Data))
    }

    @Test func theExtensionIsAskedForTheBookType() throws {
        let plist = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Config/Info-Preview.plist")
        let info = try #require(NSDictionary(contentsOf: plist) as? [String: Any])
        let ext = try #require(info["NSExtension"] as? [String: Any])
        let attributes = try #require(ext["NSExtensionAttributes"] as? [String: Any])
        #expect(ext["NSExtensionPointIdentifier"] as? String == "com.apple.quicklook.preview")
        #expect(attributes["QLSupportedContentTypes"] as? [String] == ["com.mahjtally.book"])
    }
}
