import SwiftUI

// MARK: - The one red action

/// Red lacquer, with a thin brass line set 5pt inside the edge. One per screen.
struct LacquerButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let corner: CGFloat = 16
    private let edge: CGFloat = 4

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        configuration.label
            .themeText(.action)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                shape.fill(Theme.lacquer)
                    .overlay { shape.fill(Theme.lacquerSheen) }
                    .overlay { shape.inset(by: 5).strokeBorder(Theme.lacquerLine, lineWidth: 1) }
            }
            .offset(y: configuration.isPressed ? 3 : 0)
            .background(alignment: .top) {
                shape.fill(Theme.lacquerEdge).offset(y: edge)
                    .shadow(color: Theme.tileShadow, radius: 10, y: 8)
            }
            .padding(.bottom, edge)
            .saturation(isEnabled ? 1 : 0.35)
            .opacity(isEnabled ? 1 : 0.55)
            .animation(reduceMotion ? nil : .snappy(duration: 0.12), value: configuration.isPressed)
            .sensoryFeedback(trigger: configuration.isPressed) { _, pressed in
                pressed ? .impact(weight: .light) : nil
            }
    }
}

// MARK: - Brass lettering

/// A brass link: Cancel, Done, Settle up, Undo.
struct BrassLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .themeText(.link)
            .frame(minHeight: Theme.minTouch)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// "‹ Home" at the top left of the screens opened from Home.
struct BackHomeButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold))
                Text("Home")
            }
        }
        .buttonStyle(BrassLinkStyle())
        .accessibilityLabel("Home")
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A fine brass line.
struct HairLine: View {
    var vertical = false

    var body: some View {
        Rectangle().fill(Theme.brassLine)
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .accessibilityHidden(true)
    }
}

/// Plain lettering for a choice set between two brass lines, such as "Nobody won | Sort a problem".
struct LetteredChoice: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .themeText(.lettering)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Round brass plus and minus buttons for the custom pie amount. 44pt touch area.
struct BrassStepButton: View {
    let systemName: String
    let label: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.navy)
                .frame(width: Theme.minTouch, height: Theme.minTouch)
                .background(Theme.brassFill, in: Circle())
                .overlay { Circle().strokeBorder(Theme.rackEdge, lineWidth: 1) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .sensoryFeedback(.selection, trigger: enabled)
        .accessibilityLabel(label)
    }
}

// MARK: - Screens

/// Whether tiles deal in when a screen opens. Previews turn this off so snapshots are never mid-deal.
private struct DealsInKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    var dealsIn: Bool {
        get { self[DealsInKey.self] }
        set { self[DealsInKey.self] = newValue }
    }
}

/// Each tile drops 26pt and settles with a soft spring, 60ms after the one before.
/// With Reduce Motion on, it simply fades in.
struct DealIn: ViewModifier {
    let index: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dealsIn) private var dealsIn
    @State private var dealt = false

    func body(content: Content) -> some View {
        content
            .opacity(dealt || !dealsIn ? 1 : 0)
            .offset(y: dealt || !dealsIn || reduceMotion ? 0 : -26)
            .onAppear {
                guard dealsIn, !dealt else { return }
                if reduceMotion {
                    withAnimation(.easeOut(duration: 0.2)) { dealt = true }
                } else {
                    withAnimation(.spring(duration: 0.35, bounce: 0.2).delay(Double(index) * 0.06)) { dealt = true }
                }
            }
    }
}

extension View {
    func dealIn(_ index: Int) -> some View { modifier(DealIn(index: index)) }

    /// The baize, no navigation bar (screens draw their own title and links), light lettering.
    func tableScreen() -> some View {
        self
            .background { TableBackground() }
            .navigationBarBackButtonHidden(true)
            .navigationTitle("")
            .hidingNavigationBar()
    }

    private func hidingNavigationBar() -> some View {
        #if os(iOS)
        self.toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }

    /// Names: capitalise words, "next" on the keyboard.
    func nameFieldTraits() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.words).submitLabel(.next)
        #else
        self
        #endif
    }

    /// Preview frame: iPhone-sized, dark scheme, tiles already dealt.
    func phonePreview() -> some View {
        self.frame(width: 390, height: 844)
            .environment(\.dealsIn, false)
            .preferredColorScheme(.dark)
    }
}
