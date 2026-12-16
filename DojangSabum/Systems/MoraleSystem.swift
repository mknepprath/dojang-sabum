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

        var moraleDelta: Double {
            switch self {
            case .commandInWindow: return 0.02
            case .commandLate: return -0.03
            case .unclearCommand: return -0.04
            case .disciplined(let action): return -action.moraleCost
            case .unfairPunishment: return -0.06
            case .recognized: return 0.20
            case .sawRecognition: return 0.04
            }
        }
    }

    /// Seconds a group holds its last drill before morale starts to fall.
    var idleGracePeriod: TimeInterval = 8
    var idleLossPerSecond = 0.01
    var driftThreshold = 0.4
    var driftPerSecond = 0.02
    var maximumDrift: TimeInterval = 0.6

    func apply(_ event: Event, to student: inout Student, under personality: Kyosanim.Personality) {
        let delta = event.moraleDelta
        let multiplier = delta < 0 ? personality.moraleLossMultiplier : personality.moraleGainMultiplier
        student.adjustMorale(by: delta * multiplier)
    }

    func update(
        _ student: inout Student,
        under personality: Kyosanim.Personality,
        idleTime: TimeInterval,
        deltaTime: TimeInterval
    ) {
        if idleTime > idleGracePeriod {
            student.adjustMorale(by: -idleLossPerSecond * personality.moraleLossMultiplier * deltaTime)
        }
        if student.morale < driftThreshold, student.archetype?.canDrift ?? true {
            student.drift = min(student.drift + driftPerSecond * deltaTime, maximumDrift)
        }
        // TODO: Let an unmanaged Class Clown drain neighbors' morale, limited by a
        // Teacher's Pet standing beside them.
        // TODO: Lower morale when a phase runs well past its target duration.
    }

    func resetDrift(_ student: inout Student) {
        student.drift = 0
    }

    func groupMorale(of students: [Student]) -> Double {
        guard !students.isEmpty else { return 0 }
        return students.map(\.morale).reduce(0, +) / Double(students.count)
    }

    func celebrateBreakthrough(of student: inout Student, classmates: inout [Student]) {
        // TODO: When the Awkward One nails a technique, raise morale across the room and
        // remove their constant sync offset for that technique permanently.
    }
}
