import Foundation

/// Money is whole cents everywhere; this only turns it into text.
nonisolated enum Money {
    /// "$4.40"
    static func plain(_ cents: Int) -> String {
        let magnitude = abs(cents)
        return "$\(magnitude / 100).\(String(format: "%02d", magnitude % 100))"
    }

    /// "+$4.40", "−$1.65" (a real minus sign), or "$0.00".
    static func signed(_ cents: Int) -> String {
        if cents > 0 { return "+" + plain(cents) }
        if cents < 0 { return "\u{2212}" + plain(cents) }
        return plain(0)
    }

    /// For VoiceOver: "up $4.40", "down $1.65", "even".
    static func spoken(_ cents: Int) -> String {
        if cents > 0 { return "up " + plain(cents) }
        if cents < 0 { return "down " + plain(cents) }
        return "even"
    }
}
