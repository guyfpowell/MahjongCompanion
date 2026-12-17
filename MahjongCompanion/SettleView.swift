import SwiftUI

// MARK: - Turning a tile over

/// Shows `back` until `angle` passes 90 degrees, then `face`, turning about the vertical axis.
private struct TurningTile<Face: View, Back: View>: View, Animatable {
    var angle: Double
    let face: Face
    let back: Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            if angle < 90 {
                back
            } else {
                face.rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            }
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    }
}

/// The butterscotch back of a tile, seen before it turns over.
private struct TileBack: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        shape.fill(Theme.butterscotch)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.butterscotchBase).frame(height: 1.5) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Theme.ivorySide, lineWidth: 4) }
            .shadow(color: Theme.tileShadow, radius: 14, y: 12)
    }
}

// MARK: - A dot per win

/// A small disc with a ring and a dot, in the way a circle tile is drawn. Alternates navy and green.
private struct WinDot: View {
    let green: Bool

    var body: some View {
        let ink = green ? Theme.green : Theme.navy
        Circle().fill(Theme.tileFace)
            .overlay { Circle().strokeBorder(ink, lineWidth: 3) }
            .overlay { Circle().fill(ink).frame(width: 7, height: 7) }
            .frame(width: 28, height: 28)
    }
}

// MARK: - Settle up

struct SettleView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dealsIn) private var dealsIn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    let onNewNight: () -> Void

    @State private var turned = false
    @State private var confirmingNewNight = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Button("Keep playing") { dismiss() }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 4)

                hero.padding(.top, 8)

                payments.padding(.top, 36)

                standings.padding(.top, 28)

                ShareLink(item: store.shareText) { Text("Share with the group") }
                    .buttonStyle(LacquerButtonStyle())
                    .padding(.top, 44)

                Button("New night, same table") { confirmingNewNight = true }
                    .buttonStyle(BrassLinkStyle())
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, Theme.pagePadding)
        }
        .tableScreen()
        .confirmationDialog("Start a new night?", isPresented: $confirmingNewNight, titleVisibility: .visible) {
            Button("New night, same table", role: .destructive) {
                store.newNight()
                onNewNight()
            }
            Button("Keep tonight", role: .cancel) {}
        } message: {
            Text("Tonight\u{2019}s hands and money are cleared. The players and house rules stay.")
        }
        .onAppear {
            guard !turned else { return }
            if !dealsIn || reduceMotion {
                turned = true
            } else {
                withAnimation(.easeInOut(duration: 0.55).delay(0.2)) { turned = true }
            }
        }
    }

    // MARK: Hero

    @ViewBuilder
    private var hero: some View {
        switch store.nightResult {
        case let .winner(seat, amount):
            heroRow(title: "\(store.name(seat)) takes the night", amount: amount, seat: seat)
        case let .honoursEven(amount):
            heroRow(title: "Honours even tonight", amount: amount, seat: nil)
        case .allSquare:
            heroRow(title: "All square tonight", amount: nil, seat: nil)
        }
    }

    private func heroRow(title: String, amount: Int?, seat: Int?) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .themeText(.longTitle)
                    .accessibilityAddTraits(.isHeader)
                if let amount {
                    Text(Money.signed(amount))
                        .themeText(.hero)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let seat, !typeSize.isAccessibilitySize {
                winnerTile(seat: seat)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The winner's seat-order wind (first seat East, then South, West, North), tilted 5 degrees.
    private func winnerTile(seat: Int) -> some View {
        let wind = Wind(rawValue: seat) ?? .east
        let face = TileSurface(corner: 18, edge: 12) {
            VStack(spacing: 4) {
                Text(wind.letter)
                    .themeText(.tileLetter, color: Theme.tileRed)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                TileArt(name: wind.artName, ink: Theme.navy)
                    .frame(width: 84)
            }
            .padding(10)
            .frame(width: 120, height: 146)
        }
        return TurningTile(angle: turned ? 180 : 0, face: face, back: TileBack().frame(width: 120, height: 158))
            .frame(width: 120, height: 158)
            .rotationEffect(.degrees(5))
            .accessibilityHidden(true)
    }

    // MARK: Payments

    private var payments: some View {
        VStack(spacing: 0) {
            HairLine()
            ForEach(Array(store.transfers.enumerated()), id: \.offset) { _, transfer in
                HStack(alignment: .firstTextBaseline) {
                    Text("\(store.name(transfer.from)) pays \(store.name(transfer.to))")
                        .themeText(.money)
                    Spacer(minLength: 8)
                    Text(Money.plain(transfer.amount)).themeText(.money)
                }
                .padding(.vertical, 18)
                .accessibilityElement(children: .combine)
                HairLine()
            }
        }
    }

    // MARK: Standings

    private var standings: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(store.standings) { standing in
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(standing.name).themeText(.name)
                        Text("\(winsText(standing.wins)), \(Money.signed(standing.balance))")
                            .themeText(.lettering)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    HStack(spacing: 12) {
                        Text(standing.name).themeText(.name)
                            .frame(width: 84, alignment: .leading)
                        HStack(spacing: 6) {
                            ForEach(0..<standing.wins, id: \.self) { WinDot(green: $0 % 2 == 1) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityHidden(true)
                        Text(winsText(standing.wins)).themeText(.label)
                        Text(Money.signed(standing.balance))
                            .themeText(.lettering)
                            .frame(minWidth: 96, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func winsText(_ wins: Int) -> String { "\(wins) \(wins == 1 ? "win" : "wins")" }
}

#Preview("Settle up") {
    NavigationStack { SettleView(onNewNight: {}) }
        .environment(GameStore.sample)
        .phonePreview()
}

#Preview("All square") {
    NavigationStack { SettleView(onNewNight: {}) }
        .environment(GameStore.sampleFresh)
        .phonePreview()
}
