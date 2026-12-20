import Foundation

/// A seat's wind. Winds move round with East: the dealer is East, the next seat South, and so on.
nonisolated enum Wind: Int, CaseIterable, Equatable {
    case east, south, west, north

    /// The wind of `seat` when `east` is dealing.
    init(seat: Int, east: Int) {
        let count = Wind.allCases.count
        self = Wind(rawValue: ((seat - east) % count + count) % count) ?? .east
    }

    var letter: String {
        switch self {
        case .east: "E"
        case .south: "S"
        case .west: "W"
        case .north: "N"
        }
    }

    var name: String {
        switch self {
        case .east: "East"
        case .south: "South"
        case .west: "West"
        case .north: "North"
        }
    }

    /// Name of the engraved character in TileArt.xcassets.
    var artName: String { "wind-\(name.lowercased())" }
}

/// The tile artwork shown beside a line in "Tonight's hands".
nonisolated enum HandArt: Equatable {
    case wind(Wind)
    case oneDot, dragonRed, dragonGreen, dragonWhite
}
