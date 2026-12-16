import Foundation

enum Belt: Int, CaseIterable, Codable, Comparable {
    case white, yellow, green, blue, red

    /// Best execution a student of this rank can reach, however well the class is run.
    var skillCap: Double {
        switch self {
        case .white: return 0.40
        case .yellow: return 0.55
        case .green: return 0.70
        case .blue: return 0.85
        case .red: return 1.00
        }
    }

    var displayName: String {
        switch self {
        case .white: return "White"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .red: return "Red"
        }
    }

    /// Second rank cue, so reading the floor does not depend on color vision.
    var letter: String { String(displayName.prefix(1)) }

    var next: Belt? { Belt(rawValue: rawValue + 1) }

    static func < (lhs: Belt, rhs: Belt) -> Bool { lhs.rawValue < rhs.rawValue }
}

struct Student: Identifiable, Equatable, Codable {
    enum Archetype: String, CaseIterable, Codable {
        case teachersPet, classClown, shiningstar, littleKid, awkward

        var displayName: String {
            switch self {
            case .teachersPet: return "Teacher's Pet"
            case .classClown: return "Class Clown"
            case .shiningstar: return "Shining Star"
            case .littleKid: return "Little Kid"
            case .awkward: return "Awkward One"
            }
        }

        var responseTimeMultiplier: Double {
            switch self {
            case .teachersPet: return 0.5
            case .classClown: return 1.2
            case .shiningstar: return 0.8
            case .littleKid: return 1.6
            case .awkward: return 1.3
            }
        }

        var skillGrowthMultiplier: Double {
            self == .shiningstar ? 1.5 : 1.0
        }

        /// Seconds behind the beat. Not drift: a reset does not clear it.
        var constantSyncOffset: TimeInterval {
            self == .awkward ? 0.35 : 0
        }

        var canDrift: Bool { self != .teachersPet }

        /// Little Kids are redirected by every Kyosanim, the Strict One included.
        var allowedDiscipline: [DisciplineAction] {
            self == .littleKid ? [.redirection] : DisciplineAction.allCases
        }
    }

    /// Why a student went wrong. Whether a punishment is fair depends on this.
    enum Fault: String, Codable {
        case misbehavior
        case carelessTechnique
        case lowEffort
        case unclearCommand
        case aboveRank
        case coordination

        var isStudentsFault: Bool {
            switch self {
            case .misbehavior, .carelessTechnique, .lowEffort: return true
            case .unclearCommand, .aboveRank, .coordination: return false
            }
        }
    }

    let id: UUID
    var name: String
    var belt: Belt
    /// `nil` for students who follow rank and morale alone.
    var archetype: Archetype?
    /// Persistent, 0...`belt.skillCap`.
    var skill: Double
    /// Per class, 0...1.
    var morale: Double
    /// Seconds until the student can act on the next command.
    var readyIn: TimeInterval = 0
    /// Seconds behind the beat caused by drift; cleared by "Attention".
    var drift: TimeInterval = 0
    var fault: Fault?
    var activeDiscipline: DisciplineAction?
    var timesDisciplined = 0

    init(
        id: UUID = UUID(),
        name: String,
        belt: Belt,
        archetype: Archetype? = nil,
        skill: Double? = nil,
        morale: Double = 0.7
    ) {
        self.id = id
        self.name = name
        self.belt = belt
        self.archetype = archetype
        self.skill = min(skill ?? belt.skillCap * 0.6, belt.skillCap)
        self.morale = morale
    }

    var isReady: Bool { readyIn <= 0 }

    var syncOffset: TimeInterval { drift + (archetype?.constantSyncOffset ?? 0) }

    /// Quality of a command carried out right now, 0...1.
    var executionQuality: Double {
        if archetype == .teachersPet { return belt.skillCap }
        // TODO: Factor in skipped warm-up/stretching, command difficulty against belt,
        // and Shining Star complacency after repeating mastered drills.
        return min(skill * (0.5 + morale * 0.5), belt.skillCap)
    }

    mutating func adjustMorale(by delta: Double) {
        morale = min(max(morale + delta, 0), 1)
    }

    mutating func improveSkill(by amount: Double) {
        // TODO: Stop growth while a Shining Star is complacent, and track the Awkward
        // One's hidden per-technique progress toward the breakthrough moment.
        skill = min(skill + amount * (archetype?.skillGrowthMultiplier ?? 1), belt.skillCap)
    }
}
