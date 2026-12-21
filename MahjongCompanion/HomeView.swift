import SwiftUI

/// Home: opens on launch when no session is running. Three tiles, the one red action,
/// then the lists.
struct HomeView: View {
    @Environment(GameStore.self) private var store
    @Environment(Access.self) private var access
    let onStart: () -> Void
    @State private var sendingBook = false
    /// Once the trial card has been closed or tapped it stays hidden for good.
    @AppStorage(TrialInvite.hiddenKey) private var inviteHidden = false
    @State private var emailing = false
    /// When the greeting was last worked out; refreshed when the app returns to the foreground.
    @State private var greetingTime: Date?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 0) {
                header
                fan.padding(.top, compact ? 8 : 20)
                Button("Start a session", action: onStart)
                    .buttonStyle(LacquerButtonStyle())
                    .padding(.top, compact ? 20 : 28)
                rows
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 28)
        }
        .tableScreen()
        .sheet(isPresented: $sendingBook) { SendBookView() }
        .trialEmail(trigger: $emailing)
    }

    /// The trial card is showing, so the tiles and rows are a little smaller to make room.
    private var compact: Bool { !inviteHidden }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                NavigationLink(value: Route.settings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 24, weight: .regular))
                        .foregroundStyle(Theme.brassLink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
            Text(Greeting.text(at: greetingTime ?? store.now()))
                .themeText(.title)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.top, 8)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { greetingTime = store.now() }
        }
    }

    // MARK: Three tiles

    private var fan: some View {
        let scale: CGFloat = compact ? 0.82 : 1
        return ZStack {
            face { TileArt(name: "one-dot", original: true).padding(14) }
                .rotationEffect(.degrees(-8))
                .offset(x: -86, y: 26)
            face {
                VStack(spacing: 2) {
                    Text("E").themeText(.tileLetter, color: Theme.tileRed)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    TileArt(name: "wind-east", ink: Theme.red).padding(.horizontal, 6)
                }
                .padding(10)
            }
            .zIndex(1)
            face { TileArt(name: "dragon-red", ink: Theme.red).padding(14) }
                .rotationEffect(.degrees(8))
                .offset(x: 86, y: 26)
        }
        .scaleEffect(scale)
        .frame(maxWidth: .infinity)
        .frame(height: 210 * scale)
        .accessibilityHidden(true)
    }

    private func face<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        TileSurface(corner: 18, edge: 12) {
            content().frame(width: 112, height: 138)
        }
        .frame(width: 112)
    }

    // MARK: Lists

    @ViewBuilder
    private var rows: some View {
        if !access.isFull {
            Text(access.freeSessionsLeft > 0 ? access.allowanceText : "No free sessions left")
                .themeText(.label, color: Theme.heroAmount)
                .frame(maxWidth: .infinity)
                .padding(.top, compact ? 12 : 18)
        }
        fullRows.padding(.top, access.isFull ? 0 : 10)
        if compact {
            TrialInviteCard(onOpen: { inviteHidden = true; emailing = true },
                            onClose: { inviteHidden = true })
        }
        if !access.isFull {
            Button("See the full version") { access.requestPaywall() }
                .buttonStyle(BrassLinkStyle())
                .frame(maxWidth: .infinity)
                .padding(.top, compact ? 12 : 28)
        }
    }

    /// The full version's rows: each opens its screen.
    @ViewBuilder
    private var fullRows: some View {
        let owed = store.owedSummary
        let ended = store.endedSessions.count
        VStack(spacing: 0) {
            HairLine()
            fullRow("Still owed",
                    subtitle: owed.count == 0 ? "Everyone is square"
                                              : "\(owed.count) payment\(owed.count == 1 ? "" : "s") not yet made",
                    route: .owed) {
                if owed.count > 0 { Text(Money.plain(owed.total)).themeText(.money, color: Theme.heroAmount) }
            }
            fullRow("Standings", subtitle: standingsSubtitle, route: .standings) {
                if let top = store.standings(for: .year(Calendar.current.component(.year, from: store.now()))).first,
                   top.net > 0 {
                    Text(Money.signed(top.net)).themeText(.money, color: Theme.heroAmount)
                }
            }
            fullRow("History", subtitle: ended == 0 ? "Every session kept"
                                                    : "\(ended) session\(ended == 1 ? "" : "s") kept",
                    route: .history) { EmptyView() }
            fullRow("Your group", subtitle: crewSubtitle, route: .crew) { EmptyView() }
            VStack(spacing: 0) {
                Button { if access.canUseBook { sendingBook = true } else { access.requestPaywall() } } label: {
                    LineRow(title: "Pass on the scores", subtitle: "For whoever tracks next time", compact: compact) {
                        if !access.canUseBook { LockIcon() }
                    }
                }
                .buttonStyle(.plain)
                HairLine()
            }
        }
        .padding(.top, compact ? 24 : 28)
    }

    private func fullRow<T: View>(_ title: String, subtitle: String, route: Route,
                                  @ViewBuilder trailing: () -> T) -> some View {
        VStack(spacing: 0) {
            NavigationLink(value: route) {
                LineRow(title: title, subtitle: subtitle, compact: compact, trailing: trailing)
            }
            .buttonStyle(.plain)
            HairLine()
        }
    }

    private var standingsSubtitle: String {
        let year = Calendar.current.component(.year, from: store.now())
        guard let top = store.standings(for: .year(year)).first, top.net > 0 else { return "Who\u{2019}s up this year" }
        return "\(top.name) leads this year"
    }

    private var crewSubtitle: String {
        let count = store.crew.count
        return count == 0 ? "Add the people you play with" : "\(count) player\(count == 1 ? "" : "s")"
    }
}

#Preview("Home, free version") {
    NavigationStack { HomeView(onStart: {}) }
        .environment(GameStore.sampleFresh)
        .environment(Access.sample())
        .phonePreview()
}
