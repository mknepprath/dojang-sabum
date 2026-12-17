import Foundation

/// Who an order is for.
enum CommandTarget: Equatable, Hashable {
    case everyone
    case kyosanim(Kyosanim.ID)

    func includes(_ id: Kyosanim.ID) -> Bool { self == .everyone || self == .kyosanim(id) }
}

/// What came of one order.
struct CommandResult: Equatable {
    let command: Command
    let timing: CommandSystem.Timing
    /// The order that should have come first, if it was skipped.
    let missingSetup: Command.Kind?
    let kyosanimIDs: [Kyosanim.ID]
    let performingStudentIDs: Set<Student.ID>
    let confusedStudentIDs: Set<Student.ID>

    /// An order given too early confuses students instead of starting.
    var didStart: Bool { timing != .early }

    var feedback: String {
        if let missingSetup { return "\(missingSetup.title) first" }
        return "\(command.kind.title) \(timing.rawValue)"
    }
}

/// Judges the timing of Head Sabum orders, decides who can carry them out, and sets what
/// going over a Kyosanim's head costs them.
struct CommandSystem {
    enum Timing: String {
        case early = "Too early"
        case inWindow = "On time"
        case late = "Late"
    }

    // Untested starting values.

    /// Seconds a group stays sharp after its last student becomes ready.
    var windowLength: TimeInterval = 5
    /// Extra authority lost when the Head Sabum overrules a Kyosanim who was right.
    var fairOverrideCost = 0.1

    /// Class time at which each group last became fully ready.
    private var windowOpenedAt: [Kyosanim.ID: TimeInterval] = [:]
    private(set) var lastOrder: [Kyosanim.ID: Command] = [:]
    private(set) var history: [CommandResult] = []

    /// Leaves out orders that nobody addressed has the rank for.
    func availableCommands(in phase: ClassPhase, for students: [Student]) -> [Command.Kind] {
        phase.commands.filter { kind in students.contains { $0.belt >= kind.minimumBelt } }
    }

    // MARK: - Orders

    /// Judges an order and records it. The caller applies the result to the students.
    mutating func issue(
        _ kind: Command.Kind,
        to target: CommandTarget,
        kyosanim: [Kyosanim],
        students: [Student],
        at time: TimeInterval
    ) -> CommandResult {
        let ids = kyosanim.map(\.id).filter(target.includes)
        let memberIDs = Set(kyosanim.filter { target.includes($0.id) }.flatMap(\.studentIDs))
        let available = students.filter { memberIDs.contains($0.id) && $0.activeDiscipline == nil }

        let missingSetup = missingSetup(for: kind, kyosanimIDs: ids)
        let timing = missingSetup == nil ? timing(of: kind, for: ids, at: time) : .early
        // Without its setup an order makes sense to nobody; otherwise only students still
        // busy with the last one are thrown.
        let confused = timing == .early ? available.filter { missingSetup != nil || !$0.isReady } : []

        let result = CommandResult(
            command: Command(kind: kind, target: target, issuedAt: time),
            timing: timing,
            missingSetup: missingSetup,
            kyosanimIDs: ids,
            performingStudentIDs: timing == .early ? [] : Set(available.map(\.id)),
            confusedStudentIDs: Set(confused.map(\.id))
        )
        history.append(result)
        // An order that did not start leaves the groups' windows and idle clocks alone.
        if result.didStart {
            for id in ids {
                lastOrder[id] = result.command
                windowOpenedAt[id] = nil
            }
        }
        return result
    }

    /// Bowing starts from attention.
    private func missingSetup(for kind: Command.Kind, kyosanimIDs: [Kyosanim.ID]) -> Command.Kind? {
        guard kind == .bow || kind == .bowOut else { return nil }
        let isSetUp = kyosanimIDs.allSatisfy { id in
            lastOrder[id]?.kind == .attention || lastOrder[id]?.kind == .bow
        }
        return isSetUp ? nil : .attention
    }

    // MARK: - Timing

    mutating func updateWindow(for kyosanimID: Kyosanim.ID, students: [Student], at time: TimeInterval) {
        if students.allSatisfy(\.isReady) {
            if windowOpenedAt[kyosanimID] == nil { windowOpenedAt[kyosanimID] = time }
        } else {
            windowOpenedAt[kyosanimID] = nil
        }
    }

    private func timing(of kind: Command.Kind, for kyosanimIDs: [Kyosanim.ID], at time: TimeInterval) -> Timing {
        let openings = kyosanimIDs.map { windowOpenedAt[$0] }
        if openings.contains(where: { $0 == nil }) {
            return kind.requiresEveryoneReady ? .early : .inWindow
        }
        // The first order of class has nothing to be late for.
        guard kyosanimIDs.contains(where: { lastOrder[$0] != nil }),
              let earliest = openings.compactMap({ $0 }).min() else { return .inWindow }
        return time - earliest > windowLength ? .late : .inWindow
    }

    func idleTime(for kyosanimID: Kyosanim.ID, at time: TimeInterval) -> TimeInterval {
        time - (lastOrder[kyosanimID]?.issuedAt ?? 0)
    }

    /// Seconds a student takes to carry out `kind` when their Kyosanim calls it.
    func responseTime(of student: Student, to kind: Command.Kind, authority: Double) -> TimeInterval {
        var time = kind.baseResponseTime * (student.archetype?.responseTimeMultiplier ?? 1)
        if student.belt < kind.minimumBelt { time *= 1.3 }
        time *= 1 + 0.3 * max(0.5 - student.morale, 0) / 0.5
        time *= 1 + 0.3 * student.tiredness
        // A group that has seen its Kyosanim overruled drags its feet.
        time *= 1 + 0.5 * (1 - authority)
        return time
    }

    /// Share of orders given in their window, 0...1.
    var punctuality: Double {
        guard !history.isEmpty else { return 0 }
        return Double(history.filter { $0.timing == .inWindow }.count) / Double(history.count)
    }

    // MARK: - Authority

    /// Charges a Kyosanim for the Head Sabum going to a student over their head.
    /// `overruled` is the verdict on the call that was overridden, if there was one.
    func chargeAuthority(
        of kyosanim: inout Kyosanim,
        for address: DirectAddress,
        overruled: DisciplineSystem.Verdict? = nil
    ) {
        kyosanim.loseAuthority(address.authorityCost + (overruled == .fair ? fairOverrideCost : 0))
    }
}
