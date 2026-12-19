import SwiftUI

/// "The full card room": what the full version adds, one red action with the price from
/// StoreKit, and the quiet ways out.
struct PaywallView: View {
    @Environment(Access.self) private var access
    @Environment(\.dismiss) private var dismiss

    private static let features: [(title: String, detail: String)] = [
        ("Unlimited sessions", "Play every week, as long as you like"),
        ("Your group", "Everyone saved, ready to seat"),
        ("Every session kept", "Games, winners and payments"),
        ("Who still owes whom", "Tick payments off as they\u{2019}re made"),
        ("Standings", "Who\u{2019}s up this year and all time"),
        ("Pass on the scores", "Whoever tracks next gets everything"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Button("Not now") { access.paywallShowing = false; dismiss() }
                    .buttonStyle(BrassLinkStyle())
            }
            .padding(.top, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("The full card room")
                        .themeText(.title)
                        .minimumScaleFactor(0.6)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text("One payment. Yours for good.")
                        .themeText(.label)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 22) {
                        ForEach(Self.features, id: \.title) { feature in
                            HStack(alignment: .top, spacing: 16) {
                                DotBullet().padding(.top, 5)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(feature.title).themeText(.lettering)
                                        .font(AppFonts.marcellus(26, relativeTo: .title2))
                                    Text(feature.detail).themeText(.label)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, 34)
                }
                .padding(.bottom, 16)
            }

            VStack(spacing: 6) {
                if let problem = access.problem {
                    Text(problem).themeText(.small, color: Theme.warningOnRack)
                        .multilineTextAlignment(.center)
                }
                Button { Task { await access.buy() } } label: {
                    Text(buyTitle)
                }
                .buttonStyle(LacquerButtonStyle())
                .disabled(access.isWorking)

                Text("Shared with your family").themeText(.label)
                    .padding(.top, 4)
                Button("Restore purchase") { Task { await access.restore() } }
                    .buttonStyle(BrassLinkStyle())
                    .disabled(access.isWorking)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 8)
        }
        .padding(.horizontal, Theme.pagePadding)
        .background { TableBackground() }
        .preferredColorScheme(.dark)
        .task { await access.refresh() }
    }

    private var buyTitle: String {
        // The price is the StoreKit product's displayPrice, never typed in here.
        access.priceText.map { "Unlock for \($0)" } ?? "Unlock the full version"
    }
}

/// A round dot tile in miniature: ivory disc, green ring, red centre.
private struct DotBullet: View {
    var body: some View {
        Circle().fill(Theme.tileFace)
            .overlay { Circle().strokeBorder(Theme.green, lineWidth: 3) }
            .overlay { Circle().fill(Theme.red).frame(width: 10, height: 10) }
            .frame(width: 30, height: 30)
            .accessibilityHidden(true)
    }
}

#Preview("Paywall") {
    PaywallView()
        .environment(Access.sample())
        .phonePreview()
}
