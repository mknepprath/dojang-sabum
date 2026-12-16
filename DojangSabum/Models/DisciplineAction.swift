import Foundation

enum DisciplineAction: String, CaseIterable, Codable, Identifiable {
    case pushups, horseStance, sittingOut, redirection

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pushups: return "Push-ups"
        case .horseStance: return "Horse stance"
        case .sittingOut: return "Sit out"
        case .redirection: return "Redirect"
        }
    }

    /// Placeholder for the sprite shown above a student while a Kyosanim signals.
    var floorSymbol: String {
        switch self {
        case .pushups: return "P"
        case .horseStance: return "H"
        case .sittingOut: return "S"
        case .redirection: return "R"
        }
    }

    var duration: TimeInterval {
        switch self {
        case .pushups: return 4
        case .horseStance: return 8
        case .sittingOut: return 15
        case .redirection: return 6
        }
    }

    var moraleCost: Double {
        switch self {
        case .pushups: return 0.05
        case .horseStance: return 0.04
        case .sittingOut: return 0.08
        case .redirection: return 0
        }
    }

    var skillGain: Double { self == .horseStance ? 0.01 : 0 }
}
