import Foundation

/// Judges the timing of Head Sabum orders and decides who can carry them out.
struct CommandSystem {
    enum Timing: String {
        case early = "Too early"
        case inWindow = "On time"
        case late = "Late"
    }

    /// Seconds a group stays sharp after its last student becomes ready.
    var windowLength: TimeInterval = 5

    /// Class time at which each group last became fully ready.
    private var windowOpenedAt: [Kyosanim.ID: TimeInterval] = [:]
    private(set) var lastOrderAt: [Kyosanim.ID: TimeInterval] = [:]
    private(set) var history: [(command: Command, timing: Timing)] = []

    func availableCommands(in phase: ClassPhase) -> [Command.Kind] {
        // TODO: Filter by unlocked commands and by what the selected group's belts can do.
        [.attention] + phase.commands
    }

    mutating func updateWindow(for kyosanimID: Kyosanim.ID, students: [Student], at time: TimeInterval) {
        if students.allSatisfy(\.isReady) {
            if windowOpenedAt[kyosanimID] == nil { windowOpenedAt[kyosanimID] = time }
        } else {
            windowOpenedAt[kyosanimID] = nil
        }
    }

    func timing(of kind: Command.Kind, for kyosanimIDs: [Kyosanim.ID], at time: TimeInterval) -> Timing {
        let openings = kyosanimIDs.map { windowOpenedAt[$0] }
        if openings.contains(where: { $0 == nil }) {
            return kind.requiresEveryoneReady ? .early : .inWindow
        }
        // The first order of class has nothing to be late for.
        guard kyosanimIDs.contains(where: { lastOrderAt[$0] != nil }),
              let earliest = openings.compactMap({ $0 }).min() else { return .inWindow }
        return time - earliest > windowLength ? .late : .inWindow
    }

    mutating func record(_ command: Command, timing: Timing, for kyosanimIDs: [Kyosanim.ID]) {
        history.append((command, timing))
        for id in kyosanimIDs {
            lastOrderAt[id] = command.issuedAt
            windowOpenedAt[id] = nil
        }
    }

    /// The order did not start, so the groups' windows and idle clocks are untouched.
    mutating func recordEarly(_ command: Command) {
        history.append((command, .early))
    }

    func idleTime(for kyosanimID: Kyosanim.ID, at time: TimeInterval) -> TimeInterval {
        time - (lastOrderAt[kyosanimID] ?? 0)
    }

    func responseTime(of student: Student, to kind: Command.Kind) -> TimeInterval {
        // TODO: Slow down for low morale, tiredness and commands above the student's belt.
        kind.baseResponseTime * (student.archetype?.responseTimeMultiplier ?? 1)
    }

    /// Share of orders given in their window, 0...1.
    var punctuality: Double {
        guard !history.isEmpty else { return 0 }
        return Double(history.filter { $0.timing == .inWindow }.count) / Double(history.count)
    }

    func isMissingSetup(_ kind: Command.Kind) -> Bool {
        // TODO: Return true when a required setup command was skipped, such as bowing
        // before "Attention", so the order counts as unclear.
        false
    }
}
