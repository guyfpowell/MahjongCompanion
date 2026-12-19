import SwiftUI

/// Settings. In debug builds it can also wipe everything.
struct SettingsView: View {
    @Environment(GameStore.self) private var store
    @Environment(Access.self) private var access
    @Environment(\.dismiss) private var dismiss
    let onReset: () -> Void
    @State private var emailing = false

    #if DEBUG
    @State private var confirmingReset = false
    @State private var pretendPaid = DebugTools.pretendPaid
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Settings")
                        .themeText(.title)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Done") { dismiss() }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 8)

                extras

                TrialInviteRow { emailing = true }.padding(.top, 28)

                #if DEBUG
                testing
                #endif
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .tableScreen()
        .trialEmail(trigger: $emailing)
        #if DEBUG
        .confirmationDialog("Reset everything?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Reset everything", role: .destructive) { onReset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes all data and the free session count, then goes Home.")
        }
        #endif
    }

    #if DEBUG
    /// Debug builds only: tools for testing both versions without buying anything.
    private var testing: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairLine().padding(.top, 28)
            Text("Testing").themeText(.heading).padding(.top, 16)
            Text("Debug builds only.").themeText(.label).padding(.top, 2)

            Toggle(isOn: Binding(get: { pretendPaid },
                                 set: { pretendPaid = $0; access.debugSetPretendPaid($0) })) {
                Text("Pretend paid").themeText(.name)
            }
            .tint(Theme.brassLink)
            .frame(minHeight: Theme.minTouch)
            .padding(.top, 12)

            Text("Free sessions used").themeText(.label).padding(.top, 14)
            Groove(options: [0, 1, 2],
                   selection: Binding(get: { access.freeSessionsUsed },
                                      set: { access.debugSetFreeSessionsUsed($0 ?? 0) })) { "\($0)" }
                .padding(.top, 8)

            Button("Reset everything") { confirmingReset = true }
                .buttonStyle(BrassLinkStyle())
                .padding(.top, 20)
            Text("Deletes every session, your group, the free session count and the purchase state, then goes Home.")
                .themeText(.body)
        }
    }
    #endif

    /// The full version: owned, or how to get or restore it.
    @ViewBuilder private var extras: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairLine().padding(.top, 28)
            LineRow(title: "Full version",
                    subtitle: access.isFull ? "Unlocked. Thank you." : access.allowanceText) {
                if access.isFull {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 24)).foregroundStyle(Theme.brassLink)
                        .accessibilityHidden(true)
                }
            }
            HairLine()
            if !access.isFull {
                Button("See the full version") { access.requestPaywall() }
                    .buttonStyle(BrassLinkStyle())
                    .padding(.top, 8)
            }
            Button("Restore Purchases") { Task { await access.restore() } }
                .buttonStyle(BrassLinkStyle())
                .disabled(access.isWorking)
            if access.isFull {
                HairLine().padding(.top, 8)
                Text("Your name").themeText(.label).padding(.top, 14)
                TextField("Shown when you pass on the scores", text: Binding(
                    get: { store.library.ownerName ?? "" }, set: { store.setOwnerName($0) }))
                    .themeText(.name)
                    .textInputAutocapitalization(.words)
                    .frame(minHeight: Theme.minTouch)
                HairLine()
            }
            if let problem = access.problem, !access.paywallShowing {
                Text(problem).themeText(.body)
            }
        }
    }
}

#Preview("Settings") {
    NavigationStack { SettingsView(onReset: {}) }
        .environment(GameStore.sampleFresh)
        .environment(Access.sample())
        .phonePreview()
}
