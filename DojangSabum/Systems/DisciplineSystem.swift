import Foundation

/// Kyosanim notice faults and respond on their own judgment. The Head Sabum can step in
/// while a response is still only signaled.
struct DisciplineSystem {
    enum Stage: Equatable {
        case noticing
        case signaled
        case carryingOut
    }

    struct Response: Identifiable, Equatable {
        let id = UUID()
        let kyosanimID: Kyosanim.ID
        let studentID: Student.ID
        let fault: Student.Fault
        var action: DisciplineAction
        var stage: Stage
        var timeRemaining: TimeInterval
    }

    enum Verdict {
        case fair, unfair, excessive
    }

    /// Seconds the Head Sabum has to override before a signaled response is carried out.
    var interventionWindow: TimeInterval = 3
    var excessiveCount = 3

    private(set) var responses: [Response] = []

    func response(for studentID: Student.ID) -> Response? {
        responses.first { $0.studentID == studentID }
    }

    /// What a Kyosanim chooses for a fault, or `nil` if they let it go.
    func decide(
        _ personality: Kyosanim.Personality,
        for student: Student,
        fault: Student.Fault
    ) -> DisciplineAction? {
        let choice: DisciplineAction?
        switch personality {
        case .strict:
            // Reads a lack of coordination as a lack of care.
            switch fault {
            case .misbehavior: choice = student.timesDisciplined >= 2 ? .sittingOut : .pushups
            default: choice = .horseStance
            }
        case .encouraging:
            choice = fault.isStudentsFault ? .redirection : nil
        case .byTheBook:
            // Same response to the same offense, whoever commits it.
            switch fault {
            case .misbehavior: choice = .pushups
            case .carelessTechnique, .lowEffort: choice = .horseStance
            case .unclearCommand, .aboveRank, .coordination: choice = nil
            }
        case .competitor:
            switch fault {
            case .lowEffort, .carelessTechnique: choice = .pushups
            case .misbehavior: choice = student.timesDisciplined > 0 ? .sittingOut : nil
            case .unclearCommand, .aboveRank, .coordination: choice = nil
            }
        }
        guard let choice, let archetype = student.archetype else { return choice }
        return archetype.allowedDiscipline.contains(choice) ? choice : archetype.allowedDiscipline.first
    }

    mutating func notice(_ student: Student, by kyosanim: Kyosanim) {
        guard let fault = student.fault,
              response(for: student.id) == nil,
              let action = decide(kyosanim.personality, for: student, fault: fault) else { return }
        responses.append(Response(
            kyosanimID: kyosanim.id,
            studentID: student.id,
            fault: fault,
            action: action,
            stage: .noticing,
            timeRemaining: kyosanim.personality.reactionTime
        ))
        // TODO: Slow noticing for large groups and for Kyosanim with reduced authority.
    }

    /// Advances every response. Returns those that just started and just finished.
    mutating func update(deltaTime: TimeInterval) -> (started: [Response], finished: [Response]) {
        var started: [Response] = []
        var finished: [Response] = []
        for index in responses.indices {
            responses[index].timeRemaining -= deltaTime
            guard responses[index].timeRemaining <= 0 else { continue }
            switch responses[index].stage {
            case .noticing:
                responses[index].stage = .signaled
                responses[index].timeRemaining = interventionWindow
            case .signaled:
                responses[index].stage = .carryingOut
                responses[index].timeRemaining = responses[index].action.duration
                started.append(responses[index])
            case .carryingOut:
                finished.append(responses[index])
            }
        }
        let finishedIDs = Set(finished.map(\.id))
        responses.removeAll { finishedIDs.contains($0.id) }
        return (started, finished)
    }

    /// Cancels a response. Returns it so the caller can judge whether the override was right.
    mutating func override(studentID: Student.ID) -> Response? {
        guard let index = responses.firstIndex(where: { $0.studentID == studentID }) else { return nil }
        // TODO: Support replacing the response with another action, not only canceling it.
        return responses.remove(at: index)
    }

    func judge(_ response: Response, for student: Student) -> Verdict {
        if !response.fault.isStudentsFault { return .unfair }
        if student.timesDisciplined >= excessiveCount { return .excessive }
        return .fair
        // TODO: Treat a fair punishment of a Class Clown as progress toward their turned
        // state, and an excessive one as a step back.
    }

    func spreadMisbehavior(from studentID: Student.ID, in group: [Student]) -> [Student.ID] {
        // TODO: Return neighbors who pick up ignored misbehavior, based on formation
        // position, group size and the Kyosanim's authority.
        []
    }
}
