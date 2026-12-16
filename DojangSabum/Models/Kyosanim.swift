import Foundation

struct Kyosanim: Identifiable, Equatable {
    enum Personality: String, CaseIterable, Codable {
        case strict, encouraging, byTheBook, competitor

        var title: String {
            switch self {
            case .strict: return "The Strict One"
            case .encouraging: return "The Encouraging One"
            case .byTheBook: return "The By-the-Book One"
            case .competitor: return "The Competitor"
            }
        }

        var shortTitle: String {
            switch self {
            case .strict: return "Strict"
            case .encouraging: return "Encouraging"
            case .byTheBook: return "By the Book"
            case .competitor: return "Competitor"
            }
        }

        /// How bad a fault must get, 0...1, before this Kyosanim does something about it.
        func disciplineThreshold(for fault: Student.Fault) -> Double {
            switch self {
            case .strict: return 0.2
            case .encouraging: return 0.6
            case .byTheBook: return 0.4
            // Punishes low effort more than mischief.
            case .competitor: return fault == .misbehavior ? 0.7 : 0.3
            }
        }

        /// Scales how readily ignored misbehavior reaches the next student.
        var misbehaviorSpread: Double {
            switch self {
            case .strict: return 0.3
            case .encouraging: return 1.2
            case .byTheBook: return 1.0
            case .competitor: return 1.2
            }
        }

        /// Scales the Awkward One's progress toward a breakthrough.
        var patience: Double {
            switch self {
            case .strict: return 0.7
            case .encouraging: return 1.5
            case .byTheBook, .competitor: return 1.0
            }
        }

        /// Scales how fast drills tire the group.
        var pace: Double { self == .competitor ? 1.4 : 1.0 }

        /// Seconds before this Kyosanim signals a response to a problem.
        var reactionTime: TimeInterval {
            switch self {
            case .strict: return 1.0
            case .encouraging: return 4.0
            case .byTheBook: return 2.0
            case .competitor: return 2.5
            }
        }

        /// Scales how fast the group loses morale.
        var moraleLossMultiplier: Double {
            switch self {
            case .strict: return 1.3
            case .encouraging: return 0.6
            case .byTheBook: return 1.0
            case .competitor: return 1.2
            }
        }

        /// Scales how much morale the group gains from good moments.
        var moraleGainMultiplier: Double {
            self == .encouraging ? 1.4 : 1.0
        }

        func skillGrowthMultiplier(in phase: ClassPhase) -> Double {
            switch (self, phase) {
            case (.competitor, .sparring), (.competitor, .bagWork): return 1.5
            case (.byTheBook, .patterns): return 1.3
            default: return 1.0
            }
        }
    }

    enum Action: Equatable {
        case observing
        case calling(Command.Kind)
        case signaling(DisciplineAction, studentID: Student.ID)
        case disciplining(DisciplineAction, studentID: Student.ID)

        var description: String {
            switch self {
            case .observing: return "Observing"
            case .calling(let kind): return "Calling \(kind.title)"
            case .signaling(let action, _): return "About to: \(action.displayName)"
            case .disciplining(let action, _): return action.displayName
            }
        }
    }

    let id: UUID
    var name: String
    var personality: Personality
    var studentIDs: [Student.ID]
    var action: Action = .observing
    /// Hold on the group, 0...1. Drops when the Head Sabum goes over this Kyosanim's
    /// head, and does not come back during the class.
    private(set) var authority: Double = 1

    init(id: UUID = UUID(), name: String, personality: Personality, studentIDs: [Student.ID]) {
        self.id = id
        self.name = name
        self.personality = personality
        self.studentIDs = studentIDs
    }

    mutating func loseAuthority(_ amount: Double) {
        authority = max(authority - amount, 0)
    }
}
