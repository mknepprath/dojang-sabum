import Foundation

/// An order from the Head Sabum, called to students by one Kyosanim or all of them.
struct Command: Equatable {
    /// Declared in the order the palette shows them.
    enum Kind: String, CaseIterable, Codable, Identifiable {
        case attention, lineUp, bow, jog, jumpingJacks, stretch, poomsae, backKickBag, freeSpar, bowOut

        var id: String { rawValue }

        var title: String {
            switch self {
            case .attention: return "Charyut!"
            case .lineUp: return "Line up"
            case .bow: return "Kyungye!"
            case .jog: return "Jog"
            case .jumpingJacks: return "Jacks"
            case .stretch: return "Stretch"
            case .poomsae: return "Poomsae"
            case .backKickBag: return "Back kick"
            case .freeSpar: return "Free spar"
            case .bowOut: return "Bow out"
            }
        }

        /// Ordering one of these before everyone addressed is ready counts as unclear.
        var requiresEveryoneReady: Bool { self != .lineUp && self != .attention }

        /// Drills build fitness or skill; the rest only organize the class.
        var isDrill: Bool {
            switch self {
            case .attention, .lineUp, .bow, .bowOut: return false
            case .jog, .jumpingJacks, .stretch, .poomsae, .backKickBag, .freeSpar: return true
            }
        }

        /// Techniques can be mastered, and can be fumbled.
        var isTechnique: Bool { self == .poomsae || self == .backKickBag || self == .freeSpar }

        var minimumBelt: Belt { self == .freeSpar ? .yellow : .white }

        /// Seconds a student with no archetype takes to carry this out.
        var baseResponseTime: TimeInterval {
            switch self {
            case .attention: return 1.0
            case .bow: return 1.5
            case .lineUp: return 2.5
            case .jog: return 4.0
            case .jumpingJacks: return 3.5
            case .stretch: return 5.0
            case .poomsae: return 5.0
            case .backKickBag: return 3.0
            case .freeSpar: return 6.0
            case .bowOut: return 2.0
            }
        }

        /// Tiredness added by one repetition. Stretching rests the body.
        var effort: Double {
            switch self {
            case .attention, .lineUp, .bow, .bowOut: return 0
            case .jog: return 0.04
            case .jumpingJacks: return 0.05
            case .stretch: return -0.10
            case .poomsae: return 0.04
            case .backKickBag: return 0.06
            case .freeSpar: return 0.09
            }
        }
    }

    let kind: Kind
    let target: CommandTarget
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

    /// Going over a Kyosanim's head always costs them some hold on the group. Correcting
    /// a student undercuts them; praise barely does.
    var authorityCost: Double { self == .recognize ? 0.05 : 0.2 }
}
