import SwiftUI
import UIKit
import Testing
@testable import MahjongCompanion

/// Draws screens to PNG files so they can be compared with the designs without a simulator session.
/// It does nothing unless SCREENSHOT_DIR is set:
/// `TEST_RUNNER_SCREENSHOT_DIR=/some/folder xcodebuild test -only-testing:MahjongCompanionTests/ScreenshotTests ...`
@MainActor
@Suite("Screenshots")
struct ScreenshotTests {
    private var folder: URL? {
        ProcessInfo.processInfo.environment["SCREENSHOT_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    /// Hosts the view in a real window, lets it settle, and saves what is on screen.
    private func shoot<V: View>(_ name: String, _ view: V) {
        guard let folder else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let size = CGSize(width: 390, height: 844)
        let host = UIHostingController(rootView: view.phonePreview())
        host.view.frame = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            host.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
        }
        try? image.pngData()?.write(to: folder.appendingPathComponent("\(name).png"))
        window.isHidden = true
    }

    @Test func screens() {
        let full = Access.sample(full: true)
        let free = Access.sample()
        let sample = GameStore.sample
        shoot("01-home-free", NavigationStack { HomeView(onStart: {}) }.environment(GameStore.sampleFresh).environment(free))
        shoot("02-home-full", NavigationStack { HomeView(onStart: {}) }.environment(GameStore.sampleOwing).environment(full))
        shoot("03-setup", NavigationStack { SetupView(store: .sampleFresh) }.environment(free))
        shoot("04-table-five", NavigationStack { TableView() }.environment(GameStore.sampleFive).environment(free))
        shoot("05-bet", BetSheet().environment(GameStore.sampleFive))
        shoot("06-settle", NavigationStack { SettleView(onLeave: {}) }.environment(sample).environment(full))
        shoot("09-owed", NavigationStack { StillOwedView() }.environment(GameStore.sampleOwing))
        shoot("10-history", NavigationStack { HistoryView() }.environment(GameStore.sampleHistory))
        shoot("13-show-results", ShowResultsView().environment(sample))

        let three = GameStore.sample
        for (i, names) in [["Ruth", "Carol", "Miriam", "Sandy"], ["Dot", "Bev P", "Ann", "Lou"]].enumerated() {
            let players = names.map { Player(name: $0) }
            var p = TablePayload(v: 1, s: UUID(), t: UUID(), e: 1_800_000_000,
                                 p: players.indices.map { .init(i: players[$0].id, n: players[$0].name, b: [300, -100, -100, -100][$0], w: 0) },
                                 h: 9 + i * 2, f: true, c: "")
            p.c = TableShare.checksum(of: p)
            three.addTable(p, choices: [:])
        }
        shoot("14-add-table", AddTableView().environment(three))
        var m = TablePayload(v: 1, s: UUID(), t: UUID(), e: 1_800_000_000,
                             p: [.init(i: UUID(), n: "Bev P", b: 100, w: 0)], h: 9, f: true, c: "")
        m.c = TableShare.checksum(of: m)
        shoot("15-match", MatchPlayersView(payload: m, onFinish: { _ in }, onSkip: {}).environment(sample))
        let four = GameStore.sampleOwing
        four.library.ownerName = "Priya"
        shoot("17-send-book", SendBookView().environment(four))
        let book = four.makeBook()
        shoot("18-receive-book", ReceiveBookView(book: book).environment(GameStore.sampleFresh))
        shoot("08-paywall", PaywallView().environment(free))
        let table4 = GameStore.sample
        for i in 0..<3 {
            let players = ["Ruth", "Carol", "Miriam", "Sandy"].map { Player(name: $0 + "\(i)") }
            var p = TablePayload(v: 1, s: UUID(), t: UUID(), e: 1_800_000_000,
                                 p: players.indices.map { .init(i: players[$0].id, n: players[$0].name, b: [300, -100, -100, -100][$0], w: 0) },
                                 h: 9 + i, f: true, c: "")
            p.c = TableShare.checksum(of: p)
            table4.addTable(p, choices: [:])
        }
        shoot("16-settle-four", NavigationStack { SettleView(onLeave: {}) }.environment(table4).environment(full))
        shoot("16-settle-tables", NavigationStack { SettleView(onLeave: {}) }.environment(three).environment(full))
    }
}
