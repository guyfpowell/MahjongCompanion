import UIKit
import SwiftUI
import QuickLook

/// The card Quick Look shows for a MahjTally scores file (Messages, WhatsApp, Mail, Files).
/// Nothing to tap: it only says what the file is.
final class PreviewViewController: UIViewController, QLPreviewingController {
    func preparePreviewOfFile(at url: URL) async throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let preview = (try? Data(contentsOf: url)).flatMap { BookPreview(data: $0) }
        AppFonts.registerForExtension()
        show(PreviewCard(preview: preview))
    }

    private func show(_ card: PreviewCard) {
        let host = UIHostingController(rootView: card.preferredColorScheme(.dark))
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        host.didMove(toParent: self)
    }
}

extension AppFonts {
    /// Fonts are registered on first use; touching them here makes that happen before drawing.
    static func registerForExtension() { _ = loaded }
}
