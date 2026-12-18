import SwiftUI

/// Home: opens on launch when no session is running. Three tiles, the one red action,
/// then the lists.
struct HomeView: View {
    @Environment(GameStore.self) private var store
    @Environment(Access.self) private var access
    let onStart: () -> Void
    @State private var sendingBook = false
    /// When the greeting was last worked out; refreshed when the app returns to the foreground.
    @State private var greetingTime: Date?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                fan.padding(.top, 20)
                Button("Start a session", action: onStart)
                    .buttonStyle(LacquerButtonStyle())
                    .padding(.top, 28)
                rows
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 28)
        }
        .tableScreen()
        .sheet(isPresented: $sendingBook) { SendBookView() }
    }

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
        ZStack {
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
        .frame(maxWidth: .infinity)
        .frame(height: 210)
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
        if access.isFull {
            fullRows
        } else {
            Text(access.freeSessionsLeft > 0 ? access.allowanceText : "No free sessions left")
                .themeText(.label, color: Theme.heroAmount)
                .frame(maxWidth: .infinity)
                .padding(.top, 18)
            VStack(spacing: 0) {
                HairLine()
                lockedRow("Still owed", "Track who has paid")
                lockedRow("Standings", "Who\u{2019}s up this year")
                lockedRow("History", "Every session kept")
            }
            .padding(.top, 28)
            Button("See the full version") { access.requestPaywall() }
                .buttonStyle(BrassLinkStyle())
                .frame(maxWidth: .infinity)
                .padding(.top, 36)
        }
    }

    /// A row the free version can see but not open: it opens the paywall.
    private func lockedRow(_ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 0) {
            Button { access.requestPaywall() } label: {
                LineRow(title: title, subtitle: subtitle) { LockIcon() }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the full version")
            HairLine()
        }
    }

    /// The full version's rows: each opens its screen.
    @ViewBuilder
    private var fullRows: some View {
        let owed = store.owedSummary
        let ended = store.endedSessions.count
        return VStack(spacing: 0) {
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
            fullRow("Crew", subtitle: crewSubtitle, route: .crew) { EmptyView() }
            VStack(spacing: 0) {
                Button { sendingBook = true } label: {
                    LineRow(title: "Send the book", subtitle: "For whoever tracks next time") { EmptyView() }
                }
                .buttonStyle(.plain)
                HairLine()
            }
        }
        .padding(.top, 28)
    }

    private func fullRow<T: View>(_ title: String, subtitle: String, route: Route,
                                  @ViewBuilder trailing: () -> T) -> some View {
        VStack(spacing: 0) {
            NavigationLink(value: route) {
                LineRow(title: title, subtitle: subtitle, trailing: trailing)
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
