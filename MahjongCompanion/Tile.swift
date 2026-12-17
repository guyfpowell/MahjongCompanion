import SwiftUI

// MARK: - The felt

/// Very fine felt grain, generated once and tiled.
private enum FeltGrain {
    static let image: Image = {
        let side = 96
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        var seed: UInt64 = 0x9E3779B97F4A7C15
        for i in 0..<(side * side) {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let bright = (seed >> 33) & 1 == 1
            let level: UInt8 = bright ? 255 : 0
            let alpha = UInt8(truncatingIfNeeded: 10 + Int((seed >> 40) % 26))
            // Premultiplied RGBA.
            let premultiplied = UInt8(Int(level) * Int(alpha) / 255)
            pixels[i * 4] = premultiplied
            pixels[i * 4 + 1] = premultiplied
            pixels[i * 4 + 2] = premultiplied
            pixels[i * 4 + 3] = alpha
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let cgImage = pixels.withUnsafeMutableBytes { buffer -> CGImage? in
            CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                      bytesPerRow: side * 4, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
        guard let cgImage else { return Image(systemName: "circle") }
        return Image(decorative: cgImage, scale: 2)
    }()
}

/// Green baize under one lamp. It never changes, so it is flattened once and reused.
struct TableBackground: View {
    var body: some View {
        ZStack {
            Rectangle().fill(Theme.felt)
            FeltGrain.image
                .resizable(resizingMode: .tile)
                .blendMode(.overlay)
                .opacity(0.5)
        }
        .drawingGroup()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Tile

enum TileFace {
    /// Fresh ivory.
    case ivory
    /// Dropped back into shadow, because another tile has been picked.
    case shaded
}

/// A mahjong tile: ivory face, 4pt ivory side, 6pt butterscotch back, a deep soft shadow
/// and a white highlight along the top edge. Content is drawn on the face.
struct TileSurface<Content: View>: View {
    var corner: CGFloat = Theme.tileCorner
    var face: TileFace = .ivory
    /// Visible edge when standing: 4pt side plus 6pt back (scaled down for small tiles).
    var edge: CGFloat = Theme.tileSide + Theme.tileBack
    /// Pushed into the table.
    var pressed = false
    /// Raised off the table, e.g. a picked card value.
    var lift: CGFloat = 0
    /// Grown slightly, e.g. a picked card value.
    var grow: CGFloat = 0
    /// Whether the edge takes up layout space. Turn off for a tile drawn behind other content.
    var reserveEdge = true
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var side: CGFloat { edge * Theme.tileSide / (Theme.tileSide + Theme.tileBack) }
    private var drop: CGFloat { pressed ? edge * 0.7 : 0 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: corner, style: .continuous) }

    var body: some View {
        content
            .background {
                shape.fill(face == .ivory ? Theme.tileFace : Theme.tileFaceShaded)
                    .overlay { shape.strokeBorder(Theme.tileHighlight, lineWidth: 1.5) }
            }
            .offset(y: drop)
            .background(alignment: .top) {
                shape.fill(Theme.ivorySide).offset(y: side)
            }
            .background(alignment: .top) {
                shape.fill(Theme.butterscotch)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Theme.butterscotchBase).frame(height: 1.5)
                    }
                    .clipShape(shape)
                    .offset(y: edge)
                    .shadow(color: Theme.tileShadow,
                            radius: pressed ? 5 : (lift > 0 ? 18 : 14),
                            y: pressed ? 3 : (lift > 0 ? 16 : 12))
            }
            .padding(.bottom, reserveEdge ? edge : 0)
            .scaleEffect(1 + grow, anchor: .bottom)
            .offset(y: -lift)
            .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.3), value: lift)
            .animation(reduceMotion ? nil : .snappy(duration: 0.12), value: pressed)
    }
}

/// Pressing a tile pushes it into the table, with a light tap.
struct TileButtonStyle: ButtonStyle {
    var face: TileFace = .ivory
    var corner: CGFloat = Theme.tileCorner
    var lift: CGFloat = 0
    var grow: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        TileSurface(corner: corner, face: face, pressed: configuration.isPressed, lift: lift, grow: grow) {
            configuration.label
        }
        .sensoryFeedback(trigger: configuration.isPressed) { _, pressed in
            pressed ? .impact(weight: .light) : nil
        }
    }
}

// MARK: - Engraved artwork

/// Wind and dragon artwork from TileArt.xcassets, engraved into the tile:
/// a thin light line below and a faint dark line above.
struct TileArt: View {
    let name: String
    var ink: Color = Theme.navy
    /// Keep the artwork's own colours (the one-dot) instead of tinting it.
    var original = false

    var body: some View {
        ZStack {
            if original {
                art
            } else {
                art.foregroundStyle(Theme.engraveLight).offset(y: 1)
                art.foregroundStyle(Theme.engraveDark).offset(y: -0.75)
                art.foregroundStyle(ink)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var art: some View {
        Image(name)
            .resizable()
            .renderingMode(original ? .original : .template)
            .scaledToFit()
    }
}

extension HandArt {
    /// The artwork for a ledger row or problem tile.
    var assetName: String {
        switch self {
        case .wind(let wind): wind.artName
        case .oneDot: "one-dot"
        case .dragonRed: "dragon-red"
        case .dragonGreen: "dragon-green"
        case .dragonWhite: "dragon-white"
        }
    }

    var ink: Color {
        switch self {
        case .wind(let wind): wind == .east ? Theme.red : Theme.navy
        case .oneDot: Theme.green
        case .dragonRed: Theme.red
        case .dragonGreen: Theme.green
        case .dragonWhite: Theme.navy
        }
    }

    var keepsOwnColours: Bool { self == .oneDot }

    var isWind: Bool {
        if case .wind = self { true } else { false }
    }
}

/// A small tile with artwork, as in the ledger.
struct MiniTile: View {
    let art: HandArt

    var body: some View {
        TileSurface(corner: 9, edge: 6) {
            // In the ledger every wind is navy; only the table marks East in red.
            TileArt(name: art.assetName, ink: art.isWind ? Theme.navy : art.ink, original: art.keepsOwnColours)
                .padding(8)
                .frame(width: 48, height: 52)
        }
        .frame(width: 48)
        .accessibilityHidden(true)
    }
}

// MARK: - Card values

/// One of the eight card values. Once any is picked, the one picked rises, grows and turns red,
/// and the others drop back into shadow.
struct ValueTile: View {
    enum Mood { case waiting, picked, dropped }

    let value: Int
    let mood: Mood
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("\(value)")
                .themeText(.cardValue, color: mood == .picked ? Theme.red : Theme.navy)
                .frame(maxWidth: .infinity, minHeight: 62)
                .padding(.vertical, 2)
        }
        .buttonStyle(TileButtonStyle(face: mood == .dropped ? .shaded : .ivory,
                                     corner: 14,
                                     lift: mood == .picked ? 5 : 0,
                                     grow: mood == .picked ? 0.06 : 0))
        .zIndex(mood == .picked ? 1 : 0)
        .accessibilityLabel("\(value)")
        .accessibilityAddTraits(mood == .picked ? .isSelected : [])
    }
}

/// The eight card values in two rows of four (one column at the biggest text sizes).
struct ValueGrid: View {
    static let values = [25, 30, 35, 40, 45, 50, 60, 75]

    @Binding var selection: Int?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 2 : 4)
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(Self.values, id: \.self) { value in
                ValueTile(value: value, mood: mood(of: value)) { selection = value }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func mood(of value: Int) -> ValueTile.Mood {
        guard let selection else { return .waiting }
        return selection == value ? .picked : .dropped
    }
}
