import SwiftUI

// MARK: - The tiles

/// Three tiles with the East wind on top, as on Home but smaller.
struct BookTiles: View {
    private func face<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        TileSurface(corner: 14, edge: 9) {
            content().frame(width: 96, height: 118)
        }
        .frame(width: 96)
    }

    var body: some View {
        ZStack {
            face { Color.clear }.rotationEffect(.degrees(-8)).offset(x: -40, y: 10)
            face { Color.clear }.rotationEffect(.degrees(8)).offset(x: 40, y: 10)
            face {
                VStack(spacing: 2) {
                    Text("E").themeText(.tileLetter, color: Theme.tileRed)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    TileArt(name: "wind-east", ink: Theme.red).padding(.horizontal, 6)
                }
                .padding(8)
            }
            .zIndex(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 170)
        .accessibilityHidden(true)
    }
}

/// "14  sessions": a big number in brass beside what it counts.
struct CountRow: View {
    let figure: String
    let text: String

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(figure)
                    .themeText(.lettering, color: Theme.heroAmount)
                    .font(AppFonts.marcellus(40, relativeTo: .title))
                    .minimumScaleFactor(0.6).lineLimit(1)
                    .frame(width: 112, alignment: .trailing)
                Text(text).themeText(.name).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 14)
            HairLine()
        }
        .accessibilityElement(children: .combine)
    }
}
