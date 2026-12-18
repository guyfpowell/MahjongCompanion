import SwiftUI

/// Settings. In debug builds it can also wipe everything.
struct SettingsView: View {
    @Environment(GameStore.self) private var store
    @Environment(Access.self) private var access
    @Environment(\.dismiss) private var dismiss
    let onReset: () -> Void

    #if DEBUG
    @State private var confirmingReset = false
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

                #if DEBUG
                HairLine().padding(.top, 28)
                Button("Reset everything") { confirmingReset = true }
                    .buttonStyle(BrassLinkStyle())
                    .padding(.top, 8)
                Text("Debug builds only. Deletes every session, the crew, and the free session count.")
                    .themeText(.body)
                #endif
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .tableScreen()
        #if DEBUG
        .confirmationDialog("Reset everything?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Reset everything", role: .destructive) { onReset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes all data and the free session count, then goes Home.")
        }
        #endif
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
                TextField("Shown when you send the book", text: Binding(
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
