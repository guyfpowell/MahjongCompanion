import SwiftUI

/// The Quick Look card: the top half of "Scores from Priya", without buttons.
/// With `nil` (a file that can't be read) it is the same card with a plain heading and only the instruction.
struct PreviewCard: View {
    let preview: BookPreview?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(preview?.heading ?? "MahjTally scores")
                .themeText(.longTitle)
                .minimumScaleFactor(0.6)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 28)
            if let preview {
                Text(preview.sentText)
                    .themeText(.label, color: Theme.brassLink)
                    .padding(.top, 4)
            }

            BookTiles().padding(.top, 12)

            if let preview {
                HairLine().padding(.top, 8)
                CountRow(figure: "\(preview.sessionCount)", text: preview.sessionsText)
                if preview.owedTotal > 0 {
                    CountRow(figure: Money.plain(preview.owedTotal), text: "still owed")
                }
            }

            Spacer(minLength: 16)

            Text("To add these, tap Share \(Image(systemName: "square.and.arrow.up")), then MahjTally.")
                .themeText(.body)
                .accessibilityLabel(BookPreview.instruction)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 40)
        }
        .padding(.horizontal, Theme.pagePadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { TableBackground() }
    }
}

#Preview("Preview card") {
    PreviewCard(preview: nil)
}
