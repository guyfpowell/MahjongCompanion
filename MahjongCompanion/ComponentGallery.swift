import SwiftUI

/// Every building block on one screen, for checking the look in a preview.
struct ComponentGallery: View {
    @State private var limit: LossLimitChoice.Tile? = .five
    @State private var jokers: JokerType? = .jokerless
    @State private var value: Int? = 30

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Take your seats").themeText(.title)
                    Spacer()
                    Button("Cancel") {}.buttonStyle(BrassLinkStyle())
                }

                HStack(spacing: 12) {
                    ForEach(Wind.allCases, id: \.self) { wind in
                        TileSurface {
                            VStack(spacing: 6) {
                                Text(wind.letter).themeText(.tileLetter, color: Theme.tileRed)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                                TileArt(name: wind.artName, ink: wind == .east ? Theme.red : Theme.navy)
                                    .frame(height: 44)
                                Text("Name").themeText(.name, color: Theme.navy)
                            }
                            .padding(10)
                        }
                    }
                }

                Groove(options: LossLimitChoice.Tile.allCases, selection: $limit) { tile in
                    switch tile {
                    case .three: "$3"
                    case .five: "$5"
                    case .ten: "$10"
                    case .other: "Other"
                    case .noLimit: "None"
                    }
                }

                Groove(options: [JokerType.withJokers, .jokerless, .singlesAndPairs], selection: $jokers) {
                    switch $0 {
                    case .withJokers: "Some"
                    case .jokerless: "None"
                    case .singlesAndPairs: "Singles & pairs"
                    }
                }

                ValueGrid(selection: $value)

                Button("Deal the first hand") {}.buttonStyle(LacquerButtonStyle())

                Rack {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Joan collects").themeText(.heading)
                        Spacer()
                        RollingAmount(cents: 140)
                    }
                    HairLine()
                    Text("Bev pays $0.40").themeText(.body)
                    Text("Pie\u{2019}s empty").themeText(.small, color: Theme.warningOnRack)
                }
                .padding(.horizontal, -Theme.pagePadding)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 40)
        }
        .tableScreen()
    }
}

#Preview("All components") {
    NavigationStack { ComponentGallery() }
        .phonePreview()
}
