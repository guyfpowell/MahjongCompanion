import SwiftUI
import MessageUI
import UIKit

/// The multi-table trial invite: what it says, the email it opens, and whether Home still shows it.
nonisolated enum TrialInvite {
    static let title = "Play at more than one table?"
    static let subtitle = "Join the multi-table trial"
    static let address = "mahjtally@codexaltd.co.uk"
    static let subject = "Multi-table trial"
    static let body = "How many tables do you usually play?\n\nHow often?\n\n"

    /// The UserDefaults key behind "hide the Home card for good".
    static let hiddenKey = "multiTableInviteHidden"

    /// A mailto: link with the subject and body filled in.
    static var mailtoURL: URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = address
        parts.queryItems = [URLQueryItem(name: "subject", value: subject),
                            URLQueryItem(name: "body", value: body)]
        return parts.url
    }
}

// MARK: - Sending the email

/// How the email will be sent on this phone, best way first.
enum TrialMailRoute: Equatable {
    case composer, mailto, alert

    static func choose(canSendMail: Bool, canOpenMailto: Bool) -> TrialMailRoute {
        if canSendMail { return .composer }
        if canOpenMailto { return .mailto }
        return .alert
    }
}

/// The system mail sheet, filled in.
private struct MailComposer: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let composer = MFMailComposeViewController()
        composer.setToRecipients([TrialInvite.address])
        composer.setSubject(TrialInvite.subject)
        composer.setMessageBody(TrialInvite.body, isHTML: false)
        composer.mailComposeDelegate = context.coordinator
        return composer
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: { dismiss() }) }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let dismiss: () -> Void
        init(dismiss: @escaping () -> Void) { self.dismiss = dismiss }
        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            dismiss()
        }
    }
}

extension View {
    /// Opens the trial email whenever `trigger` turns true: the mail sheet if this phone can send
    /// mail, else a mailto: link if it can be opened, else an alert with the address to copy.
    func trialEmail(trigger: Binding<Bool>) -> some View {
        modifier(TrialEmail(trigger: trigger))
    }
}

private struct TrialEmail: ViewModifier {
    @Binding var trigger: Bool
    @Environment(\.openURL) private var openURL
    @State private var composing = false
    @State private var showingAddress = false

    func body(content: Content) -> some View {
        content
            .onChange(of: trigger) { _, requested in
                guard requested else { return }
                trigger = false
                send()
            }
            .sheet(isPresented: $composing) { MailComposer().ignoresSafeArea() }
            .alert("Email us", isPresented: $showingAddress) {
                Button("Copy address") { UIPasteboard.general.string = TrialInvite.address }
                Button("OK", role: .cancel) {}
            } message: {
                Text(TrialInvite.address)
            }
    }

    private func send() {
        let url = TrialInvite.mailtoURL
        let route = TrialMailRoute.choose(
            canSendMail: MFMailComposeViewController.canSendMail(),
            canOpenMailto: url.map { UIApplication.shared.canOpenURL($0) } ?? false)
        switch route {
        case .composer: composing = true
        case .mailto: if let url { openURL(url) }
        case .alert: showingAddress = true
        }
    }
}

// MARK: - The card on Home

/// "Play at more than one table?": tapping the card or the × hides it for good.
struct TrialInviteCard: View {
    let onOpen: () -> Void
    let onClose: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 2) {
                Text(TrialInvite.title)
                    .font(AppFonts.marcellus(28, relativeTo: .title2))
                    .foregroundStyle(Theme.text)
                    .minimumScaleFactor(0.6)
                    .lineLimit(2)
                    .padding(.trailing, 44)
                Text(TrialInvite.subtitle).themeText(.label)
                Text(TrialInvite.address).themeText(.label, color: Theme.brassLink)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Theme.brassLine, lineWidth: 1.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(TrialInvite.title) \(TrialInvite.subtitle). \(TrialInvite.address)")
        .accessibilityHint("Opens an email")
        .accessibilityAddTraits(.isButton)
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Theme.brassLink)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide this")
            .padding(.top, 4)
            .padding(.trailing, 4)
        }
    }
}

// MARK: - The row in Settings

/// The same invite as a Settings row, styled like the others. Always shown.
struct TrialInviteRow: View {
    let onOpen: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HairLine()
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TrialInvite.title).themeText(.heading, color: Theme.text)
                        .font(AppFonts.marcellus(32, relativeTo: .title))
                        .minimumScaleFactor(0.6)
                        .lineLimit(2)
                    Text(TrialInvite.subtitle).themeText(.label)
                    Text(TrialInvite.address).themeText(.label, color: Theme.brassLink)
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens an email")
            HairLine()
        }
    }
}
