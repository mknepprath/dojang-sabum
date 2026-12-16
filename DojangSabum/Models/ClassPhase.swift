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

    /// Seconds of real time.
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

    /// Students get restless past this point.
    var overtimeStart: TimeInterval { targetDuration * 1.2 }

    /// The class moves on by itself here, so an unattended class still ends.
    var hardLimit: TimeInterval { targetDuration * 1.5 }

    /// Leaving a phase before this forfeits the improvement earned in it.
    var minimumDuration: TimeInterval { targetDuration * 0.5 }

    /// Orders that suit this phase. "Attention" and "Line up" suit all of them.
    var commands: [Command.Kind] {
        switch self {
        case .warmUp: return [.attention, .lineUp, .bow, .jog, .jumpingJacks]
        case .stretching: return [.attention, .lineUp, .stretch]
        case .patterns: return [.attention, .lineUp, .poomsae]
        case .bagWork: return [.attention, .lineUp, .backKickBag]
        // Back kicks give belts too low to spar something to do.
        case .sparring: return [.attention, .lineUp, .bow, .freeSpar, .backKickBag]
        case .coolDown: return [.attention, .lineUp, .bow, .bowOut]
        }
    }
}
