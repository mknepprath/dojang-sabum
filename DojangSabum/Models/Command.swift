import Foundation

/// An order from the Head Sabum, called to students by one Kyosanim or all of them.
struct Command: Equatable {
    enum Kind: String, CaseIterable, Codable, Identifiable {
        case lineUp, attention, bow, backKickBag, freeSpar, bowOut

        var id: String { rawValue }

        var title: String {
            switch self {
            case .lineUp: return "Line up"
            case .attention: return "Charyut!"
            case .bow: return "Kyungye!"
            case .backKickBag: return "Back kick — bag!"
            case .freeSpar: return "Free spar"
            case .bowOut: return "Bow out"
            }
        }

        /// Ordering one of these before everyone addressed is ready counts as unclear.
        var requiresEveryoneReady: Bool {
            switch self {
            case .lineUp, .attention: return false
            case .bow, .backKickBag, .freeSpar, .bowOut: return true
            }
        }

        /// Seconds a student with no archetype takes to carry this out.
        var baseResponseTime: TimeInterval {
            switch self {
            case .attention: return 1.0
            case .bow: return 1.5
            case .lineUp: return 2.5
            case .backKickBag: return 3.0
            case .bowOut: return 2.0
            case .freeSpar: return 6.0
            }
        }
    }

    enum Target: Equatable, Hashable {
        case everyone
        case kyosanim(Kyosanim.ID)
    }

    let kind: Kind
    let target: Target
    /// Class clock, in seconds since the class began.
    let issuedAt: TimeInterval
}

/// The exception to working through the Kyosanim: the Head Sabum speaks to one student.
enum DirectAddress: String, CaseIterable, Identifiable {
    case override, escalate, recognize

    var id: String { rawValue }

    var title: String {
        switch self {
        case .override: return "Override"
        case .escalate: return "Escalate"
        case .recognize: return "Recognize"
        }
    }

    /// Recognition does not undercut the Kyosanim; correction does.
    var weakensKyosanim: Bool { self != .recognize }
}
