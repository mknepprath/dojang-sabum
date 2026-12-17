import Foundation

/// Tracks student and group morale, and the drift that low morale causes.
struct MoraleSystem {
    enum Event {
        case commandInWindow
        case commandLate
        case unclearCommand
        case disciplined(DisciplineAction)
        case unfairPunishment
        case recognized
        case sawRecognition
        case sawKindnessToLittleKid

        var moraleDelta: Double {
            switch self {
            case .commandInWindow: return 0.02
            case .commandLate: return -0.03
            case .unclearCommand: return -0.04
            case .disciplined(let action): return -action.moraleCost
            case .unfairPunishment: return -0.06
            case .recognized: return 0.20
            case .sawRecognition: return 0.04
            case .sawKindnessToLittleKid: return 0.02
            }
        }
    }

    /// What a student's group contributes to how they take good and bad moments.
    struct Group {
        let personality: Kyosanim.Personality
        let hasLittleKid: Bool

        init(personality: Kyosanim.Personality, students: [Student]) {
            self.personality = personality
            hasLittleKid = students.contains { $0.archetype == .littleKid }
        }
    }

    struct Snapshot: Equatable {
        let classTime: TimeInterval
        let classMorale: Double
        let groupMorale: [Kyosanim.ID: Double]
    }

    static let startingMorale = 0.7

    // Untested starting values.

    /// Seconds a group holds its last drill before morale starts to fall.
    var idleGracePeriod: TimeInterval = 8
    var idleLossPerSecond = 0.01
    var overtimeLossPerSecond = 0.01
    var driftThreshold = 0.4
    var driftPerSecond = 0.02
    var unclearCommandDrift: TimeInterval = 0.1
    var maximumDrift: TimeInterval = 0.6
    /// Share of every morale loss that a group with a Little Kid in it shrugs off.
    var littleKidBuffer = 0.25
    var clownLossPerSecond = 0.01
    var turnedClownGainPerSecond = 0.003
    var snapshotInterval: TimeInterval = 10

    private(set) var groupMorale: [Kyosanim.ID: Double] = [:]
    private(set) var history: [Snapshot] = []

    // MARK: - Moments

    func apply(_ event: Event, to student: inout Student, in group: Group, scale: Double = 1) {
        adjustMorale(of: &student, by: event.moraleDelta * scale, in: group)
    }

    func applyCommandEffect(_ result: CommandResult, to student: inout Student, in group: Group) {
        if result.confusedStudentIDs.contains(student.id) {
            apply(.unclearCommand, to: &student, in: group)
            student.addDrift(unclearCommandDrift, maximum: maximumDrift)
        } else if result.performingStudentIDs.contains(student.id) {
            apply(result.timing == .late ? .commandLate : .commandInWindow, to: &student, in: group)
            if result.command.kind == .attention { student.reduceDrift() }
        }
    }

    /// `students` is the whole group, because an unfair punishment is felt by all of it.
    func applyDisciplineEffect(
        of action: DisciplineAction,
        verdict: DisciplineSystem.Verdict,
        on studentID: Student.ID,
        among students: inout [Student],
        in group: Group
    ) {
        for index in students.indices {
            if students[index].id == studentID {
                apply(.disciplined(action), to: &students[index], in: group)
                // Punishing the same student over and over costs twice as much.
                if verdict == .excessive { apply(.disciplined(action), to: &students[index], in: group) }
            }
            if verdict == .unfair { apply(.unfairPunishment, to: &students[index], in: group) }
        }
    }

    /// Everyone has a soft spot for the Little Kids, so bad moments land softer around them.
    func applyLittleKidBuffer(to delta: Double, in group: Group) -> Double {
        delta < 0 && group.hasLittleKid ? delta * (1 - littleKidBuffer) : delta
    }

    private func adjustMorale(of student: inout Student, by delta: Double, in group: Group) {
        let multiplier = delta < 0
            ? group.personality.moraleLossMultiplier
            : group.personality.moraleGainMultiplier
        student.adjustMorale(by: applyLittleKidBuffer(to: delta, in: group) * multiplier)
    }

    // MARK: - Over time

    func update(
        _ student: inout Student,
        in group: Group,
        idleTime: TimeInterval,
        isOvertime: Bool,
        deltaTime: TimeInterval
    ) {
        if idleTime > idleGracePeriod {
            adjustMorale(of: &student, by: -idleLossPerSecond * deltaTime, in: group)
        }
        if isOvertime {
            adjustMorale(of: &student, by: -overtimeLossPerSecond * deltaTime, in: group)
        }
        if student.morale < driftThreshold {
            student.addDrift(driftPerSecond * deltaTime, maximum: maximumDrift)
        }
    }

    /// A misbehaving Class Clown drags down the students around them; a turned one lifts
    /// them. `students` is the whole group in formation order.
    func applyClownInfluence(among students: inout [Student], in group: Group, deltaTime: TimeInterval) {
        for slot in students.indices where students[slot].archetype == .classClown {
            let neighbors = Formation.neighbors(of: slot, count: students.count)
            if students[slot].isTurnedClown {
                for index in neighbors {
                    adjustMorale(of: &students[index], by: turnedClownGainPerSecond * deltaTime, in: group)
                }
            } else if students[slot].isMisbehaving, students[slot].activeDiscipline == nil {
                let isContained = neighbors.contains { students[$0].archetype == .teachersPet }
                let strength = (isContained ? 0.5 : 1) * deltaTime
                for index in neighbors {
                    adjustMorale(of: &students[index], by: -clownLossPerSecond * strength, in: group)
                    students[index].addDrift(driftPerSecond * strength, maximum: maximumDrift)
                }
            }
        }
    }

    // MARK: - Tracking

    /// A group that hasn't been tracked yet is at `startingMorale`.
    func morale(ofGroup id: Kyosanim.ID) -> Double {
        groupMorale[id] ?? Self.startingMorale
    }

    func averageMorale(of students: [Student]) -> Double {
        guard !students.isEmpty else { return 0 }
        let average = students.map(\.morale).reduce(0, +) / Double(students.count)
        return min(max(average, 0), 1)
    }

    /// Updates every group's morale, and adds to `history` once per `snapshotInterval`.
    mutating func track(_ groups: [Kyosanim.ID: [Student]], at classTime: TimeInterval) {
        groupMorale = groups.mapValues { averageMorale(of: $0) }
        if let last = history.last, classTime - last.classTime < snapshotInterval { return }
        history.append(Snapshot(
            classTime: classTime,
            classMorale: averageMorale(of: groups.values.flatMap { $0 }),
            groupMorale: groupMorale
        ))
    }
}
