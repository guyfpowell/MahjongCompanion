import SwiftUI

/// A fine brass line.
struct HairLine: View {
    var vertical = false

    var body: some View {
        Rectangle().fill(Theme.brassLine)
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .accessibilityHidden(true)
    }
}
