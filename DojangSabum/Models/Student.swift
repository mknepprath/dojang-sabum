import Foundation

enum Belt: Int, CaseIterable, Codable, Comparable {
    /// Poom is the junior black belt: a student rank, unlike the Kyosanim's black.
    case white, yellow, green, blue, red, poom

    /// Best execution a student of this rank can reach, however well the class is run.
    var skillCap: Double {
        switch self {
        case .white: return 0.40
        case .yellow: return 0.55
        case .green: return 0.70
        case .blue: return 0.85
        case .red, .poom: return 1.00
        }
    }

    var displayName: String {
        switch self {
        case .white: return "White"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .red: return "Red"
        case .poom: return "Poom"
        }
    }

    /// Second rank cue, so reading the floor does not depend on color vision.
    var letter: String { String(displayName.prefix(1)) }

    var next: Belt? { Belt(rawValue: rawValue + 1) }

    static func < (lhs: Belt, rhs: Belt) -> Bool { lhs.rawValue < rhs.rawValue }
}

struct Student: Identifiable, Equatable, Codable {
    enum Archetype: String, CaseIterable, Codable {
        case teachersPet, classClown, shiningStar, littleKid, awkward

        var displayName: String {
            switch self {
            case .teachersPet: return "Teacher's Pet"
            case .classClown: return "Class Clown"
            case .shiningStar: return "Shining Star"
            case .littleKid: return "Little Kid"
            case .awkward: return "Awkward One"
            }
        }

        var responseTimeMultiplier: Double {
            switch self {
            case .teachersPet: return 0.5
            case .classClown: return 1.2
            case .shiningStar: return 0.8
            case .littleKid: return 1.6
            case .awkward: return 1.3
            }
        }

        var skillGrowthMultiplier: Double {
            self == .shiningStar ? 1.5 : 1.0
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

    /// Drift past this is visible on the floor and counts as out of sync.
    static let outOfSyncThreshold: TimeInterval = 0.2

    let id: UUID
    let name: String
    /// `nil` for students who follow rank and morale alone.
    let archetype: Archetype?

    // MARK: Kept between classes

    private(set) var belt: Belt
    /// 0...`belt.skillCap`.
    private(set) var skill: Double
    /// Techniques the Awkward One has finally nailed.
    private(set) var mastered: Set<Command.Kind> = []
    private var awkwardProgress: [Command.Kind: Double] = [:]
    /// 0...1. At 1 a Class Clown turns into a positive force.
    private(set) var clownProgress = 0.2
    private var failedLastTest = false

    // MARK: Reset for every class

    /// 0...1.
    private(set) var morale: Double
    private(set) var tiredness = 0.0
    /// How prepared the body is, 0...1, from warm-up and stretching drills.
    private(set) var warmth = 0.0
    private(set) var limberness = 0.0
    /// Seconds until the student can act on the next command.
    var readyIn: TimeInterval = 0
    /// The command being carried out, until `readyIn` runs out.
    var currentCommand: Command.Kind?
    /// Seconds behind the beat caused by drift; cleared by "Attention".
    private(set) var drift: TimeInterval = 0
    private(set) var fault: Fault?
    /// 0...1. The student's own faults get worse until someone steps in; others fade.
    private(set) var faultSeverity = 0.0
    var activeDiscipline: DisciplineAction?
    var timesDisciplined = 0
    /// Seconds the Kyosanim holds off after being told to let something go.
    var leniency: TimeInterval = 0
    /// Seconds left in which recognition would be well earned.
    var praiseworthyFor: TimeInterval = 0
    private var lastDrill: Command.Kind?
    private var drillStreak = 0
    /// Skill earned in the current phase, forfeited by leaving it too early.
    private var skillGainedThisPhase = 0.0

    init(id: UUID = UUID(), name: String, belt: Belt, archetype: Archetype? = nil) {
        self.id = id
        self.name = name
        self.belt = belt
        self.archetype = archetype
        skill = belt.skillCap * 0.6
        morale = MoraleSystem.startingMorale
    }

    /// The same student at the start of their next class.
    func startingNewClass() -> Student {
        var fresh = Student(id: id, name: name, belt: belt, archetype: archetype)
        fresh.skill = skill
        fresh.mastered = mastered
        fresh.awkwardProgress = awkwardProgress
        fresh.clownProgress = clownProgress
        fresh.morale = failedLastTest ? 0.55 : MoraleSystem.startingMorale
        return fresh
    }

    // MARK: Reading

    var isReady: Bool { readyIn <= 0 }
    var isOutOfSync: Bool { drift > Self.outOfSyncThreshold }
    var isMisbehaving: Bool { fault == .misbehavior }
    var isTurnedClown: Bool { archetype == .classClown && clownProgress >= 1 }

    /// Shining Stars lose interest in a drill they are made to repeat.
    var isComplacent: Bool { archetype == .shiningStar && drillStreak >= 4 }

    /// Seconds behind the beat when carrying out `kind`.
    func syncOffset(for kind: Command.Kind) -> TimeInterval {
        drift + (mastered.contains(kind) ? 0 : archetype?.constantSyncOffset ?? 0)
    }

    /// Quality of `kind` carried out right now, 0...1.
    func executionQuality(of kind: Command.Kind) -> Double {
        if archetype == .teachersPet { return belt.skillCap }
        var quality = skill * (0.5 + morale * 0.5)
        // Skipping warm-up or stretching shows in every technique after it.
        if kind.isTechnique { quality *= 0.7 + 0.15 * warmth + 0.15 * limberness }
        if belt < kind.minimumBelt { quality *= 0.5 }
        if isComplacent { quality *= 0.7 }
        quality *= 1 - 0.2 * tiredness
        return min(quality, belt.skillCap)
    }

    // MARK: Changing

    mutating func adjustMorale(by delta: Double) {
        morale = min(max(morale + delta, 0), 1)
    }

    mutating func tire(by amount: Double) {
        tiredness = min(max(tiredness + amount, 0), 1)
    }

    /// `maximum` limits this push only; it never lowers drift already there.
    mutating func addDrift(_ amount: TimeInterval, maximum: TimeInterval) {
        guard archetype?.canDrift ?? true else { return }
        drift = max(drift, min(drift + amount, maximum))
    }

    mutating func reduceDrift(by amount: TimeInterval = .infinity) {
        drift = max(drift - amount, 0)
    }

    mutating func improveSkill(by amount: Double) {
        guard !isComplacent else { return }
        let before = skill
        skill = min(skill + amount * (archetype?.skillGrowthMultiplier ?? 1), belt.skillCap)
        skillGainedThisPhase += skill - before
    }

    mutating func endPhase(forfeitingImprovement: Bool) {
        if forfeitingImprovement { skill -= skillGainedThisPhase }
        skillGainedThisPhase = 0
    }

    mutating func commit(_ newFault: Fault, severity: Double) {
        guard fault == nil, activeDiscipline == nil else { return }
        // A Teacher's Pet never does wrong, but can still be given a bad order.
        if archetype == .teachersPet, newFault.isStudentsFault { return }
        fault = newFault
        faultSeverity = severity
    }

    mutating func clearFault() {
        fault = nil
        faultSeverity = 0
    }

    mutating func settle(by amount: Double) {
        faultSeverity -= amount
        if faultSeverity <= 0 { clearFault() }
    }

    mutating func worsenFault(by amount: Double) {
        faultSeverity = min(faultSeverity + amount, 1)
    }

    /// A clown who has turned stays turned unless pushed well back.
    mutating func adjustClownProgress(by delta: Double) {
        guard archetype == .classClown else { return }
        clownProgress = min(max(clownProgress + delta, 0), 1)
    }

    /// Books a finished drill's effect on the body and on habit.
    mutating func finishDrill(_ kind: Command.Kind, pace: Double) {
        switch kind {
        case .jog, .jumpingJacks: warmth = min(warmth + 0.5, 1)
        case .stretch: limberness = min(limberness + 0.5, 1)
        default: break
        }
        tire(by: kind.effort > 0 ? kind.effort * pace : kind.effort)
        drillStreak = kind == lastDrill ? drillStreak + 1 : 1
        lastDrill = kind
    }

    /// The Competitor keeps raising the bar, so a talented student never settles.
    mutating func challenge() { drillStreak = 0 }

    /// Hidden progress on one technique. Returns true at the breakthrough.
    mutating func practice(_ kind: Command.Kind, patience: Double) -> Bool {
        guard archetype == .awkward, kind.isTechnique, !mastered.contains(kind) else { return false }
        awkwardProgress[kind, default: 0] += 0.12 * patience
        guard awkwardProgress[kind, default: 0] >= 1 else { return false }
        mastered.insert(kind)
        return true
    }

    /// Records a belt test. A pass raises the cap; a fail is felt at the next class.
    mutating func takeTest(passed: Bool) {
        failedLastTest = !passed
        if passed, let next = belt.next { belt = next }
    }
}
