import SwiftUI

// MARK: - A page is never wider than the phone

/// A scrolling page. Its content is exactly as wide as the screen, so a row that is too wide for its
/// space can only make itself narrower (a name ends in "…"); it can never stretch the page sideways.
struct PageScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            content.containerRelativeFrame(.horizontal)
        }
    }
}

// MARK: - A name

/// A name at the same size as every other name. If it doesn't fit on one line it breaks at a space or a
/// hyphen onto a second line; a line that is still too long ends in "…". It is never broken mid-word.
struct NameLabel: View {
    let name: String
    var alignment: HorizontalAlignment = .center
    /// Space between the two lines; a little negative keeps two lines inside a one-line-and-a-half slot.
    var lineGap: CGFloat = 0

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(name).lineLimit(1)
            if let split = Self.split(name) {
                VStack(alignment: alignment, spacing: lineGap) {
                    Text(split.first).lineLimit(1)
                    Text(split.second).lineLimit(1)
                }
            } else {
                Text(name).lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }

    /// The most even break after a space or a hyphen, or `nil` if the name has neither.
    static func split(_ name: String) -> (first: String, second: String)? {
        let characters = Array(name)
        var best: (first: String, second: String)?
        var bestLongest = Int.max
        for index in characters.indices where index > 0 && index < characters.count - 1 {
            let before = characters[index - 1], here = characters[index]
            let first: String, second: String
            if here == " " {
                first = String(characters[..<index]); second = String(characters[(index + 1)...])
            } else if before == "-" {
                first = String(characters[..<index]); second = String(characters[index...])
            } else {
                continue
            }
            guard !first.isEmpty, !second.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            let longest = max(first.count, second.count)
            if longest < bestLongest { best = (first, second); bestLongest = longest }
        }
        return best
    }
}
