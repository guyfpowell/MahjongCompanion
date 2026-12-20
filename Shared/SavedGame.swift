import Foundation

/// What goes in the save file.
nonisolated struct SavedGame: Codable, Equatable {
    var playerNames: [String]
    var settings: GameSettings
    var events: [GameEvent]
    var inProgress: Bool
    /// The last custom pie amount in dollars, and whether Other is the selected tile.
    /// Optional so games saved before Other existed still load.
    var customLimitDollars: Int?
    var otherLimitSelected: Bool?
}
