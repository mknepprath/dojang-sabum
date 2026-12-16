import Foundation

enum ClassPhase: String, CaseIterable, Codable, Identifiable {
    case warmUp, stretching, patterns, bagWork, sparring, coolDown

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .warmUp: return "Warm-up"
        case .stretching: return "Stretching"
        case .patterns: return "Patterns"
        case .bagWork: return "Bag work"
        case .sparring: return "Sparring"
        case .coolDown: return "Cool-down"
        }
    }

    /// Untested starting values, in seconds of real time.
    var targetDuration: TimeInterval {
        switch self {
        case .warmUp: return 30
        case .stretching: return 25
        case .patterns: return 45
        case .bagWork: return 45
        case .sparring: return 45
        case .coolDown: return 20
        }
    }

    /// Skipping one of these lowers execution quality in later phases.
    var preparesBody: Bool { self == .warmUp || self == .stretching }

    /// Orders the palette offers in this phase, besides "Attention".
    var commands: [Command.Kind] {
        switch self {
        case .warmUp: return [.lineUp, .bow]
        case .stretching, .patterns: return [.lineUp]
        case .bagWork: return [.lineUp, .backKickBag]
        case .sparring: return [.lineUp, .bow, .freeSpar]
        case .coolDown: return [.lineUp, .bow, .bowOut]
        }
        // TODO: Add jogging, jumping jack, stretch and poomsae orders once the design
        // doc's command table names them.
    }
}
