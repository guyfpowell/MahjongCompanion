import SwiftUI

/// A dark panel with a brass line along its top. Holds the result on Record and Problem.
struct Rack<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 16)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                Rectangle().fill(Theme.rack)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.rackEdge).frame(height: 1.5) }
                    .ignoresSafeArea(edges: .bottom)
            }
    }
}

/// The bar the four wind tiles stand on, on Setup.
struct RackRail: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        shape.fill(Theme.rack)
            .frame(height: 30)
            .overlay(alignment: .top) {
                Rectangle().fill(Theme.rackEdge).frame(height: 1.5).clipShape(shape)
            }
            .shadow(color: Theme.tileShadow, radius: 10, y: 8)
            .accessibilityHidden(true)
    }
}

/// An amount that rolls to its new value when it changes.
struct RollingAmount: View {
    let cents: Int
    var style: ThemeText = .hero

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(Money.plain(cents))
            .themeText(style)
            .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(cents)))
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.4), value: cents)
            .accessibilityLabel(Money.plain(cents))
    }
}
