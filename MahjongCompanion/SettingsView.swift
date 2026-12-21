import SwiftUI

/// Settings.
struct SettingsView: View {
    @Environment(GameStore.self) private var store
    @Environment(Access.self) private var access
    @Environment(\.dismiss) private var dismiss
    @State private var emailing = false
    @AppStorage(KeepAwake.enabledKey) private var keepScreenOn = true

    var body: some View {
        PageScroll {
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

                VStack(spacing: 0) {
                    HairLine()
                    LineRow(title: "Keep screen on",
                            subtitle: "Stops your phone locking while you play. Uses more battery.") {
                        Toggle("Keep screen on", isOn: $keepScreenOn)
                            .labelsHidden()
                            .tint(Theme.brassLink)
                    }
                    .accessibilityElement(children: .contain)
                }
                .padding(.top, 28)

                TrialInviteRow { emailing = true }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .tableScreen()
        .trialEmail(trigger: $emailing)
    }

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
    NavigationStack { SettingsView() }
        .environment(GameStore.sampleFresh)
        .environment(Access.sample())
        .phonePreview()
}
