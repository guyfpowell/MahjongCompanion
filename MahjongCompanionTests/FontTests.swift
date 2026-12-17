import CoreText
import Testing
@testable import MahjongCompanion

@MainActor
@Suite("Fonts")
struct FontTests {
    @Test func bundledFontsLoadWithoutFallback() {
        #expect(AppFonts.loaded.problems.isEmpty, "\(AppFonts.loaded.problems)")
    }

    @Test func eachFontResolvesToItsOwnFamily() {
        let loaded = AppFonts.loaded
        func family(_ postScript: String) -> String {
            CTFontCopyFamilyName(CTFontCreateWithName(postScript as CFString, 12, nil)) as String
        }
        #expect(family(loaded.marcellus) == "Marcellus")
        #expect(family(loaded.jostRegular) == "Jost")
        #expect(family(loaded.jostMedium) == "Jost")
        #expect(loaded.jostRegular != loaded.jostMedium)
    }
}
