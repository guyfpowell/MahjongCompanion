import Foundation

/// What the Setup "pie" row shows. It maps five tiles ($3, $5, $10, Other, None)
/// onto the engine's single `lossLimit` (cents, `nil` = no limit), and remembers
/// the last custom amount so it can come back next time.
nonisolated struct LossLimitChoice: Equatable {
    enum Tile: CaseIterable, Hashable {
        case three, five, ten, other, noLimit

        /// The limit in cents for the fixed tiles.
        var presetCents: Int? {
            switch self {
            case .three: 300
            case .five: 500
            case .ten: 1000
            case .other, .noLimit: nil
            }
        }
    }

    /// Custom amounts are whole dollars from $1 to $50.
    static let dollarRange = 1...50
    static let defaultOtherDollars = 5

    /// The engine value, in cents. `nil` means no limit.
    private(set) var limit: Int?
    private(set) var otherSelected: Bool
    /// The last custom amount in dollars, kept even while another tile is selected.
    private(set) var customDollars: Int?

    /// - Parameters:
    ///   - otherSelected: `nil` for games saved before Other existed. A limit that isn't
    ///     $3, $5 or $10 can only have come from Other, so it's treated as Other.
    init(limit: Int?, otherSelected: Bool? = nil, customDollars: Int? = nil) {
        let isPreset = limit.map { cents in Tile.allCases.contains { $0.presetCents == cents } } ?? true
        let selected = limit != nil && (otherSelected ?? !isPreset)
        self.otherSelected = selected
        if selected, let limit {
            let dollars = Self.clamp(limit / 100)
            self.customDollars = dollars
            self.limit = dollars * 100
        } else {
            self.customDollars = customDollars.map(Self.clamp)
            self.limit = limit
        }
    }

    private static func clamp(_ dollars: Int) -> Int {
        min(max(dollars, dollarRange.lowerBound), dollarRange.upperBound)
    }

    /// The amount to show on the Other tile, or `nil` when Other isn't selected.
    var otherDollars: Int? { otherSelected ? customDollars : nil }

    var canLower: Bool { (otherDollars ?? 0) > Self.dollarRange.lowerBound }
    var canRaise: Bool { otherDollars.map { $0 < Self.dollarRange.upperBound } ?? false }

    func isSelected(_ tile: Tile) -> Bool {
        switch tile {
        case .other: otherSelected
        case .noLimit: limit == nil
        case .three, .five, .ten: !otherSelected && limit == tile.presetCents
        }
    }

    /// Choosing Other starts from the last custom amount, else the current limit, else $5.
    mutating func select(_ tile: Tile) {
        switch tile {
        case .three, .five, .ten:
            limit = tile.presetCents
            otherSelected = false
        case .noLimit:
            limit = nil
            otherSelected = false
        case .other:
            guard !otherSelected else { return }
            let start = customDollars ?? limit.map { Self.clamp($0 / 100) } ?? Self.defaultOtherDollars
            setCustom(start)
            otherSelected = true
        }
    }

    mutating func lower() {
        guard let dollars = otherDollars, canLower else { return }
        setCustom(dollars - 1)
    }

    mutating func raise() {
        guard let dollars = otherDollars, canRaise else { return }
        setCustom(dollars + 1)
    }

    private mutating func setCustom(_ dollars: Int) {
        let clamped = Self.clamp(dollars)
        customDollars = clamped
        limit = clamped * 100
    }
}
