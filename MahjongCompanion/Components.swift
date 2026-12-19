import SwiftUI

// Small pieces shared by the new screens, all drawn from the Theme.

// MARK: - Lock

/// A brass padlock: this is in the full version.
struct LockIcon: View {
    var body: some View {
        Image(systemName: "lock")
            .font(.system(size: 24, weight: .regular))
            .foregroundStyle(Theme.brassLink)
            .accessibilityLabel("In the full version")
    }
}

// MARK: - Rows between brass lines

/// A row on Home and the lists: a title, a line under it, and something on the right.
struct LineRow<Trailing: View>: View {
    let title: String
    var subtitle: String?
    /// Home squeezes its rows a little while the trial card is showing.
    var compact = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).themeText(.heading, color: Theme.text)
                    .font(AppFonts.marcellus(32, relativeTo: .title))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle).themeText(.label)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.vertical, compact ? 10 : 16)
        .frame(minHeight: compact ? 66 : 84)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Standing tile back

/// A tile stood with its butterscotch back to us: someone sitting out.
struct TileBackSmall: View {
    var width: CGFloat = 54
    var height: CGFloat = 68

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        shape.fill(Theme.butterscotch)
            .frame(width: width, height: height)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.butterscotchBase).frame(height: 1.5) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Theme.ivorySide, lineWidth: 3) }
            .shadow(color: Theme.tileShadow, radius: 8, y: 6)
            .accessibilityHidden(true)
    }
}

// MARK: - Tick

/// The round box beside a payment. Ticked: a brass disc with a tick.
struct TickCircle: View {
    let ticked: Bool

    var body: some View {
        ZStack {
            if ticked {
                Circle().fill(Theme.brassLink)
                Image(systemName: "checkmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.navy)
            } else {
                Circle().strokeBorder(Theme.brassLink, lineWidth: 1.5)
            }
        }
        .frame(width: 40, height: 40)
        .frame(width: Theme.minTouch, height: Theme.minTouch)
        .accessibilityHidden(true)
    }
}

// MARK: - A payment line

/// "Bev pays Joan  $4.40  (o)". With a tick box it can be marked paid; ticked ones are struck
/// through in brass. Without `ticked` (the free version) it is just the line.
struct PaymentLine: View {
    let text: String
    let amount: Int
    var subtitle: String?
    var ticked: Bool?
    var onToggle: (() -> Void)?

    var body: some View {
        let done = ticked == true
        let row = HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                    .themeText(.money, color: done ? Theme.brassLink.opacity(0.75) : Theme.text)
                    .strikethrough(done, color: Theme.brassLink)
                    .minimumScaleFactor(0.7)
                    .lineLimit(2)
                if let subtitle { Text(subtitle).themeText(.label) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Money.plain(amount))
                .themeText(.money, color: done ? Theme.brassLink.opacity(0.75) : Theme.text)
                .strikethrough(done, color: Theme.brassLink)
            if let ticked { TickCircle(ticked: ticked) }
        }
        .padding(.vertical, 14)
        .frame(minHeight: Theme.minTouch)
        .contentShape(Rectangle())

        if let onToggle {
            Button(action: onToggle) { row }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: ticked)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(text) \(Money.plain(amount))" + (done ? ", paid" : ", not paid"))
                .accessibilityHint(done ? "Marks it not paid" : "Marks it paid")
                .accessibilityAddTraits(done ? .isSelected : [])
        } else {
            row.accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Greeting

enum Greeting {
    /// "Good morning", "Good afternoon" or "Good evening", by the phone's local time (5am, 12pm, 5pm).
    static func text(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        switch calendar.component(.hour, from: date) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }
}

// MARK: - Dates

enum Dates {
    /// "Tue 9 Dec"
    static func short(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// "Thursday 18 Dec"
    static func long(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }

    /// "today", "Thursday" (within the last week) or "12 Mar".
    static func lastPlayed(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        if days <= 0 { return "today" }
        if days == 1 { return "yesterday" }
        if days < 7 { return date.formatted(.dateTime.weekday(.wide)) }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }

    /// "7:40pm"
    static func clock(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute()).lowercased().replacingOccurrences(of: " ", with: "")
    }
}
