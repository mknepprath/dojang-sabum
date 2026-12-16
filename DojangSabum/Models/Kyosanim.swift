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
    /// Hold on the group, 0...1. Drops when the Head Sabum corrects a student over
    /// this Kyosanim's head.
    var authority: Double = 1

    init(id: UUID = UUID(), name: String, personality: Personality, studentIDs: [Student.ID]) {
        self.id = id
        self.name = name
        self.personality = personality
        self.studentIDs = studentIDs
    }
}
