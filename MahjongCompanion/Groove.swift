import SwiftUI

/// Lays items out in rows, wrapping when a row is full, and shares each row's spare width
/// between its items. A single long item takes a whole row.
struct FlowRows: Layout {
    var spacing: CGFloat = 4
    var minHeight: CGFloat = Theme.minTouch + 4

    private struct Row {
        var indices: [Int] = []
        var widths: [CGFloat] = []
        var height: CGFloat = 0
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        var used: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            let ideal = min(subview.sizeThatFits(.unspecified).width, width)
            let needed = current.indices.isEmpty ? ideal : used + spacing + ideal
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
                used = 0
            }
            used = current.indices.isEmpty ? ideal : used + spacing + ideal
            current.indices.append(index)
            current.widths.append(ideal)
        }
        if !current.indices.isEmpty { rows.append(current) }

        // Share spare width equally, then measure each row at its final widths.
        for r in rows.indices {
            let count = CGFloat(rows[r].indices.count)
            let spare = max(0, width - rows[r].widths.reduce(0, +) - spacing * (count - 1))
            rows[r].widths = rows[r].widths.map { $0 + spare / count }
            rows[r].height = max(minHeight, zip(rows[r].indices, rows[r].widths).map { index, w in
                subviews[index].sizeThatFits(ProposedViewSize(width: w, height: nil)).height
            }.max() ?? 0)
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +)
        let laidOut = rows(width: width, subviews: subviews)
        let height = laidOut.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, laidOut.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for (index, width) in zip(row.indices, row.widths) {
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                                      proposal: ProposedViewSize(width: width, height: row.height))
                x += width + spacing
            }
            y += row.height + spacing
        }
    }
}

/// A recessed dark track for a set of choices. Unselected options are plain ivory lettering;
/// the selected one is a single ivory tile that slides along the groove.
struct Groove<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option?
    let title: (Option) -> String
    /// What VoiceOver says, when the title alone isn't clear (e.g. "$7" on the Other tile).
    var spoken: ((Option) -> String)?

    @Namespace private var chip
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FlowRows {
            ForEach(options, id: \.self) { option in cell(option) }
        }
        .padding(6)
        .padding(.bottom, 4)
        .background { GrooveTrack() }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0.2), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }

    private func cell(_ option: Option) -> some View {
        let selected = selection == option
        return Button {
            selection = option
        } label: {
            Text(title(option))
                .themeText(.option, color: selected ? Theme.navy : Theme.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: Theme.minTouch + 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background { if selected { selectedChip } }
        .accessibilityLabel(spoken?(option) ?? title(option))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// The ivory tile. It slides between options, or fades if Reduce Motion is on.
    @ViewBuilder
    private var selectedChip: some View {
        let tile = TileSurface(corner: 14, edge: 6, reserveEdge: false) { Color.clear }
        if reduceMotion {
            tile.transition(.opacity)
        } else {
            tile.matchedGeometryEffect(id: "chip", in: chip)
        }
    }
}

/// The recessed dark track behind a set of choices.
struct GrooveTrack: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        shape
            .fill(Theme.groove)
            .overlay {
                // Inner shadow: a blurred dark edge, pushed down and clipped to the track.
                shape.strokeBorder(Theme.grooveInnerShadow, lineWidth: 6)
                    .blur(radius: 5)
                    .offset(y: 3)
                    .clipShape(shape)
            }
            .overlay { shape.strokeBorder(Theme.grooveRim, lineWidth: 1) }
    }
}
