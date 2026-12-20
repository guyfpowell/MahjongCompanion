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
        shoot("01-home-free", NavigationStack { HomeView(onStart: {}) }.environment(GameStore.sampleOwing).environment(Access.sample(full: false, used: 2)))
        shoot("02-home-full", NavigationStack { HomeView(onStart: {}) }.environment(GameStore.sampleOwing).environment(full))
        shoot("03-setup", NavigationStack { SetupView(store: .sampleFive) }.environment(Access.sample(full: true)).environment(GameStore.sampleFive))
        shoot("04-table-five", NavigationStack { TableView() }.environment(GameStore.sampleFive).environment(free))
        shoot("05-bet", BetSheet().environment(GameStore.sampleFive))
        shoot("06-settle", NavigationStack { SettleView(onLeave: {}) }.environment(sample).environment(full))
        shoot("09-owed", NavigationStack { StillOwedView() }.environment(GameStore.sampleOwing))
        shoot("10-history", NavigationStack { HistoryView() }.environment(GameStore.sampleHistory))
        let four = GameStore.sampleOwing
        four.library.ownerName = "Priya"
        shoot("17-send-book", SendBookView().environment(four))
        let book = four.makeBook()
        shoot("18-receive-book", ReceiveBookView(book: book).environment(GameStore.sampleFresh))
        shoot("08-paywall", PaywallView().environment(free))
        shoot("19-preview-card", PreviewCard(preview: BookPreview(book)))
        shoot("20-preview-card-unreadable", PreviewCard(preview: nil))
    }
}
