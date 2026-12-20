import SwiftUI
import CoreText

// MARK: - Theme
//
// Every colour, gradient, font and text style in the app lives here.
// Views and components ask the Theme; they never invent a colour or a size.
//
// A 1930s New York card room at night: ivory and butterscotch Bakelite tiles
// on green baize, one lamp, brass trim.

extension Color {
    /// 0xRRGGBB
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Theme {
    // MARK: The table (green baize under one lamp)

    /// Light centred a third of the way down, falling off to near-black at the edges.
    static let felt = RadialGradient(
        stops: [
            .init(color: Color(hex: 0x22754D), location: 0.0),
            .init(color: Color(hex: 0x14533A), location: 0.35),
            .init(color: Color(hex: 0x08301F), location: 0.70),
            .init(color: Color(hex: 0x041C12), location: 1.0),
        ],
        center: UnitPoint(x: 0.5, y: 0.33),
        startRadius: 0,
        endRadius: 760)

    // MARK: Tiles (ivory face, ivory side, butterscotch Bakelite back)

    static let tileFace = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xFFFEF9), location: 0.0),
            .init(color: Color(hex: 0xFBF5E6), location: 0.5),
            .init(color: Color(hex: 0xEDE0C3), location: 1.0),
        ],
        startPoint: .top, endPoint: .bottom)

    /// A tile that has dropped back into shadow (never grey).
    static let tileFaceShaded = LinearGradient(
        colors: [Color(hex: 0xDDD0AE), Color(hex: 0xB8A67B)],
        startPoint: .top, endPoint: .bottom)

    static let ivorySide = Color(hex: 0xDCCBA2)

    static let butterscotch = LinearGradient(
        colors: [Color(hex: 0xF0B04F), Color(hex: 0xB97322)],
        startPoint: .top, endPoint: .bottom)

    static let butterscotchBase = Color(hex: 0x6B3C0C)

    /// White light catching the top edge of a tile.
    static let tileHighlight = LinearGradient(
        colors: [Color.white.opacity(0.95), Color.white.opacity(0)],
        startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.22))

    static let tileShadow = Color.black.opacity(0.5)

    // Engraved artwork: a thin light line below, a faint dark line above.
    static let engraveLight = Color.white.opacity(0.75)
    static let engraveDark = Color.black.opacity(0.2)

    // MARK: Ink on tiles

    static let navy = Color(hex: 0x182A55)
    static let green = Color(hex: 0x17693F)
    static let red = Color(hex: 0xB01A25)
    /// Small red text on a tile.
    static let tileRed = Color(hex: 0xA01620)
    /// Explanations on a tile.
    static let tileSecondary = Color(hex: 0x5A5240)
    /// The fine line across a tile.
    static let tileRule = Color(hex: 0xD6C59B)

    // MARK: Brass

    static let brassLine = Color(hex: 0xEBCB8F, opacity: 0.38)
    static let brassLink = Color(hex: 0xEBCB8F)
    static let heroAmount = Color(hex: 0xF6DCA8)
    static let rackEdge = Color(hex: 0xC69A55)
    /// The +/- buttons beside the pie label.
    static let brassFill = LinearGradient(
        colors: [Color(hex: 0xEBCB8F), Color(hex: 0xC69A55)],
        startPoint: .top, endPoint: .bottom)

    // MARK: Lettering on the table

    static let text = Color(hex: 0xFFF9EA)
    static let softText = Color(hex: 0xDCEBDD)
    /// "Pie's empty" on the dark rack.
    static let warningOnRack = Color(hex: 0xF4A48F)

    // MARK: Grooves and the rack (recessed dark wood)

    static let groove = LinearGradient(
        colors: [Color(hex: 0x0B3826), Color(hex: 0x04170F)],
        startPoint: .top, endPoint: .bottom)
    static let grooveInnerShadow = Color.black.opacity(0.65)
    static let grooveRim = Color(hex: 0xEBCB8F, opacity: 0.14)

    static let rack = LinearGradient(
        colors: [Color(hex: 0x0B3826), Color(hex: 0x04170F)],
        startPoint: .top, endPoint: .bottom)

    // MARK: The one red action (lacquer)

    static let lacquer = LinearGradient(
        colors: [Color(hex: 0xB3202B), Color(hex: 0x9B1520)],
        startPoint: .top, endPoint: .bottom)
    static let lacquerEdge = Color(hex: 0x5A0910)
    static let lacquerSheen = LinearGradient(
        colors: [Color.white.opacity(0.18), Color.white.opacity(0)],
        startPoint: .top, endPoint: .center)
    static let lacquerLine = Color(hex: 0xEBCB8F, opacity: 0.5)

    // MARK: Pie sticks

    static let stick = Color(hex: 0x17693F)
    static let stickHighlight = Color(hex: 0x2E8B57)
    static let stickLow = Color(hex: 0xB01A25)

    // MARK: Measures

    static let pagePadding: CGFloat = 22
    static let tileCorner: CGFloat = 16
    /// The visible edge of a standing tile: 4pt ivory side plus 6pt butterscotch back.
    static let tileSide: CGFloat = 4
    static let tileBack: CGFloat = 6
    static let minTouch: CGFloat = 44
}

// MARK: - Fonts

/// Marcellus for titles, money, card values, tile letters and main actions.
/// Jost 400 and 500 for names, labels, explanations and links.
///
/// The files in the Fonts folder are registered with the system the first time any
/// font is asked for, and then checked: if one is missing or fails to load,
/// `loaded.problems` says so, instead of the app quietly drawing in the system font.
enum AppFonts {
    struct Loaded {
        let marcellus: String
        let jostRegular: String
        let jostMedium: String
        /// Empty when every font loaded.
        let problems: [String]
    }

    private final class BundleToken {}

    /// Registers each font once, on first use.
    static let loaded: Loaded = load()

    private static func load() -> Loaded {
        var problems: [String] = []

        /// Registers `file` and returns its PostScript name.
        func register(_ file: String, family: String) -> String {
            let bundles = [Bundle(for: BundleToken.self), Bundle.main]
            let url = bundles.lazy.compactMap { bundle in
                bundle.url(forResource: file, withExtension: "ttf")
                    ?? bundle.url(forResource: file, withExtension: "ttf", subdirectory: "Fonts")
            }.first
            guard let url else {
                problems.append("\(file).ttf is not in the app bundle")
                return file
            }
            // Registering twice fails with "already registered", which is fine.
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            guard let provider = CGDataProvider(url: url as CFURL),
                  let font = CGFont(provider),
                  let postScript = font.postScriptName as String? else {
                problems.append("\(file).ttf could not be read")
                return file
            }
            // Confirm the system now resolves the name to the right family, not a fallback.
            let resolved = CTFontCreateWithName(postScript as CFString, 12, nil)
            if (CTFontCopyFamilyName(resolved) as String) != family {
                problems.append("\(postScript) did not load (got \(CTFontCopyFamilyName(resolved)))")
            }
            return postScript
        }

        let marcellus = register("Marcellus_400Regular", family: "Marcellus")
        let jostRegular = register("Jost_400Regular", family: "Jost")
        let jostMedium = register("Jost_500Medium", family: "Jost")
        return Loaded(marcellus: marcellus, jostRegular: jostRegular, jostMedium: jostMedium, problems: problems)
    }

    /// Call at launch so a missing font is loud in debug builds.
    static func confirmLoaded() {
        let problems = loaded.problems
        if !problems.isEmpty {
            print("Font problems: \(problems.joined(separator: "; "))")
            assertionFailure("Fonts failed to load: \(problems.joined(separator: "; "))")
        }
    }

    static func marcellus(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom(loaded.marcellus, size: size, relativeTo: style)
    }

    static func jost(_ size: CGFloat, medium: Bool = false, relativeTo style: Font.TextStyle) -> Font {
        .custom(medium ? loaded.jostMedium : loaded.jostRegular, size: size, relativeTo: style)
    }
}

// MARK: - Text styles

/// Every piece of lettering in the app is one of these. Nothing is smaller than 15pt
/// at the default text size, and everything scales with Dynamic Type.
enum ThemeText {
    /// Screen titles, 42pt.
    case title
    /// Titles that run to two lines, such as "What happened?", 38pt.
    case longTitle
    /// Section titles such as "House rules", 36pt.
    case heading
    /// The amount a screen is about, 56pt.
    case hero
    /// Money and results in lists, 28pt.
    case money
    /// A balance on a player tile, 28pt.
    case tileMoney
    /// The number on a card-value tile, 40pt.
    case cardValue
    /// The little E / S / W / N on a tile, 22pt.
    case tileLetter
    /// The label on the red action, 28pt.
    case action
    /// Lettering between brass lines, 26pt.
    case lettering
    /// Names, 18pt Jost Medium.
    case name
    /// Option text in a groove, 18pt Jost Medium.
    case option
    /// Labels and questions, 19pt Jost.
    case label
    /// Explanations, 17pt Jost.
    case body
    /// Brass links, 18pt Jost Medium.
    case link
    /// The smallest text, 15pt Jost.
    case small

    var font: Font {
        switch self {
        case .title: AppFonts.marcellus(46, relativeTo: .largeTitle)
        case .longTitle: AppFonts.marcellus(38, relativeTo: .largeTitle)
        case .heading: AppFonts.marcellus(36, relativeTo: .title)
        case .hero: AppFonts.marcellus(56, relativeTo: .largeTitle)
        case .money: AppFonts.marcellus(28, relativeTo: .title2)
        case .tileMoney: AppFonts.marcellus(28, relativeTo: .title2)
        case .cardValue: AppFonts.marcellus(40, relativeTo: .title)
        case .tileLetter: AppFonts.marcellus(22, relativeTo: .title3)
        case .action: AppFonts.marcellus(28, relativeTo: .title2)
        case .lettering: AppFonts.marcellus(22, relativeTo: .title3)
        case .name: AppFonts.jost(18, medium: true, relativeTo: .body)
        case .option: AppFonts.jost(18, medium: true, relativeTo: .body)
        case .label: AppFonts.jost(19, relativeTo: .body)
        case .body: AppFonts.jost(17, relativeTo: .body)
        case .link: AppFonts.jost(18, medium: true, relativeTo: .body)
        case .small: AppFonts.jost(15, relativeTo: .footnote)
        }
    }

    /// The colour used on the green table unless a view says otherwise.
    var color: Color {
        switch self {
        case .hero: Theme.heroAmount
        case .link: Theme.brassLink
        case .label, .body, .small: Theme.softText
        default: Theme.text
        }
    }
}

extension View {
    /// Applies a Theme text style. Pass `color` to override the style's default colour.
    func themeText(_ style: ThemeText, color: Color? = nil) -> some View {
        self.font(style.font).foregroundStyle(color ?? style.color)
    }
}
