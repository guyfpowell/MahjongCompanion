import Foundation
import Testing
@testable import MahjongCompanion

@MainActor
@Suite("Multi-table trial invite and keeping the screen on")
struct TrialInviteTests {
    @Test func theInviteSaysWhatTheDesignSays() {
        #expect(TrialInvite.title == "Play at more than one table?")
        #expect(TrialInvite.subtitle == "Join the multi-table trial")
        #expect(TrialInvite.address == "mahjtally@codexaltd.co.uk")
        #expect(TrialInvite.subject == "Multi-table trial")
        #expect(TrialInvite.body == "How many tables do you usually play?\n\nHow often?\n\n")
    }

    @Test func theMailtoLinkCarriesAddressSubjectAndBody() throws {
        let url = try #require(TrialInvite.mailtoURL)
        let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(parts.scheme == "mailto" && parts.path == "mahjtally@codexaltd.co.uk")
        let items = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(items["subject"] == "Multi-table trial")
        #expect(items["body"] == "How many tables do you usually play?\n\nHow often?\n\n")
    }

    @Test func mailIsSentTheBestWayAvailable() {
        #expect(TrialMailRoute.choose(canSendMail: true, canOpenMailto: true) == .composer)
        #expect(TrialMailRoute.choose(canSendMail: false, canOpenMailto: true) == .mailto)
        #expect(TrialMailRoute.choose(canSendMail: false, canOpenMailto: false) == .alert)
    }

    @Test func theHiddenFlagLivesInUserDefaults() {
        #expect(TrialInvite.hiddenKey == "multiTableInviteHidden")
    }

    @Test func theScreenStaysOnOnlyDuringASession() {
        #expect(KeepAwake.shouldStayAwake(enabled: true, sessionOpen: true, inBackground: false))
        #expect(!KeepAwake.shouldStayAwake(enabled: true, sessionOpen: false, inBackground: false))   // Home, or session ended
        #expect(!KeepAwake.shouldStayAwake(enabled: true, sessionOpen: true, inBackground: true))     // app in the background
    }

    @Test func theSettingTurnsItOffAndDefaultsToOn() {
        #expect(!KeepAwake.shouldStayAwake(enabled: false, sessionOpen: true, inBackground: false))
        #expect(KeepAwake.enabledKey == "keepScreenOn")
        let saved = UserDefaults.standard.object(forKey: KeepAwake.enabledKey)
        defer { UserDefaults.standard.set(saved, forKey: KeepAwake.enabledKey) }
        UserDefaults.standard.removeObject(forKey: KeepAwake.enabledKey)
        #expect(KeepAwake.isEnabled)
        UserDefaults.standard.set(false, forKey: KeepAwake.enabledKey)
        #expect(!KeepAwake.isEnabled)
    }
}
