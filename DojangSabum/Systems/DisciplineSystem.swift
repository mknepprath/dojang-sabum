import Foundation

/// What a Kyosanim means to do about one student's fault, from noticing to done.
struct DisciplineIntent: Identifiable, Equatable {
    enum Stage: Equatable {
        case noticing
        /// Shown on the floor. The Head Sabum can still override.
        case signaled
        case carryingOut
    }

    /// Seconds the Head Sabum has to override a signaled intent.
    static let interventionWindow: TimeInterval = 3

    let id = UUID()
    let kyosanimID: Kyosanim.ID
    let studentID: Student.ID
    let fault: Student.Fault
    let action: DisciplineAction
    private(set) var stage: Stage = .noticing
    /// Seconds left in the current stage.
    private(set) var countdown: TimeInterval

    init(
        kyosanimID: Kyosanim.ID,
        studentID: Student.ID,
        fault: Student.Fault,
        action: DisciplineAction,
        noticingTime: TimeInterval
    ) {
        self.kyosanimID = kyosanimID
        self.studentID = studentID
        self.fault = fault
        self.action = action
        countdown = noticingTime
    }

    enum Change { case signaled, started, finished }

    /// Returns the change of stage when the countdown runs out.
    fileprivate mutating func advance(by deltaTime: TimeInterval) -> Change? {
        countdown -= deltaTime
        guard countdown <= 0 else { return nil }
        switch stage {
        case .noticing:
            stage = .signaled
            countdown = Self.interventionWindow
            return .signaled
        case .signaled:
            stage = .carryingOut
            countdown = action.duration
            return .started
        case .carryingOut:
            return .finished
        }
    }
}

/// Kyosanim notice faults and respond on their own judgment. The Head Sabum can step in
/// while a response is still only signaled.
struct DisciplineSystem {
    enum Verdict: String {
        case fair, unfair, excessive
    }

    // Untested starting values.
    var excessiveCount = 3
    /// Seconds before a student who was just corrected can slip again.
    var settledTime: TimeInterval = 10
    /// Larger groups than this are harder to hold.
    var comfortableGroupSize = 6
    /// Severity at which misbehavior spreads under a Kyosanim with average control.
    var spreadSeverity = 0.9

    private(set) var intents: [DisciplineIntent] = []

    func intent(for studentID: Student.ID) -> DisciplineIntent? {
        intents.first { $0.studentID == studentID }
    }

    // MARK: - Deciding

    /// Whether a fault has become bad enough for this personality to act on.
    func crossesThreshold(_ student: Student, for personality: Kyosanim.Personality) -> Bool {
        guard let fault = student.fault, student.leniency <= 0, student.activeDiscipline == nil else {
            return false
        }
        return student.faultSeverity >= personality.disciplineThreshold(for: fault)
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
        return choice.map { permitted($0, for: student) }
    }

    /// Little Kids are only ever redirected, whoever chose the response.
    private func permitted(_ action: DisciplineAction, for student: Student) -> DisciplineAction {
        guard let allowed = student.archetype?.allowedDiscipline, !allowed.contains(action) else { return action }
        return allowed.first ?? .redirection
    }

    /// Forms an intent if the student's fault is past what this Kyosanim will tolerate.
    mutating func notice(_ student: Student, by kyosanim: Kyosanim) {
        guard let fault = student.fault,
              crossesThreshold(student, for: kyosanim.personality),
              intent(for: student.id) == nil,
              // One bad order can throw a whole group, but only one student is singled out.
              fault.isStudentsFault || !intents.contains(where: { $0.kyosanimID == kyosanim.id }),
              let action = decide(kyosanim.personality, for: student, fault: fault) else { return }
        // A large group, or one that has stopped listening, is slower to read.
        let delay = crowding(of: kyosanim.studentIDs.count) * (2 - kyosanim.authority)
        intents.append(DisciplineIntent(
            kyosanimID: kyosanim.id,
            studentID: student.id,
            fault: fault,
            action: action,
            noticingTime: kyosanim.personality.reactionTime * delay
        ))
    }

    private func crowding(of count: Int) -> Double {
        max(Double(count) / Double(comfortableGroupSize), 1)
    }

    /// Advances every countdown. Returns the intents now due to start and those now done.
    mutating func update(deltaTime: TimeInterval) -> (started: [DisciplineIntent], finished: [DisciplineIntent]) {
        var started: [DisciplineIntent] = []
        var finished: [DisciplineIntent] = []
        for index in intents.indices {
            switch intents[index].advance(by: deltaTime) {
            case .started: started.append(intents[index])
            case .finished: finished.append(intents[index])
            case .signaled, nil: break
            }
        }
        let finishedIDs = Set(finished.map(\.id))
        intents.removeAll { finishedIDs.contains($0.id) }
        return (started, finished)
    }

    // MARK: - Carrying out

    /// Puts a student through the response their Kyosanim chose, and judges it.
    func executeDiscipline(_ intent: DisciplineIntent, on student: inout Student) -> Verdict {
        let verdict = judge(intent, for: student)
        student.currentCommand = nil
        student.activeDiscipline = intent.action
        student.timesDisciplined += 1
        switch verdict {
        // A job to do brings a Class Clown around faster than a punishment.
        case .fair: student.adjustClownProgress(by: intent.action == .redirection ? 0.2 : 0.1)
        case .excessive: student.adjustClownProgress(by: -0.2)
        case .unfair: break
        }
        return verdict
    }

    /// Returns false if a redirection did not take, which leaves the fault standing.
    func finishDiscipline(
        _ intent: DisciplineIntent,
        on student: inout Student,
        groupIsDrifting: Bool
    ) -> Bool {
        if intent.action == .redirection, groupIsDrifting {
            student.activeDiscipline = nil
            // Takes back what `executeDiscipline` gave for a redirection.
            student.adjustClownProgress(by: -0.2)
            return false
        }
        settle(&student)
        student.tire(by: intent.action.effort)
        student.improveSkill(by: intent.action.skillGain)
        return true
    }

    /// Cancels an intent that is still only signaled. Returns `nil` outside that window.
    mutating func overrideDiscipline(of student: inout Student) -> (intent: DisciplineIntent, verdict: Verdict)? {
        guard let intent = intent(for: student.id), intent.stage == .signaled else { return nil }
        let verdict = judge(intent, for: student)
        cancelDiscipline(of: &student)
        return (intent, verdict)
    }

    /// Ends whatever is planned or under way, at any stage.
    mutating func cancelDiscipline(of student: inout Student) {
        let id = student.id
        intents.removeAll { $0.studentID == id }
        settle(&student)
    }

    private func settle(_ student: inout Student) {
        student.activeDiscipline = nil
        student.clearFault()
        student.leniency = settledTime
    }

    func judge(_ intent: DisciplineIntent, for student: Student) -> Verdict {
        // Redirection is not a punishment, so it can be neither unfair nor excessive.
        if intent.action == .redirection { return .fair }
        if !intent.fault.isStudentsFault { return .unfair }
        return student.timesDisciplined >= excessiveCount ? .excessive : .fair
    }

    // MARK: - Spreading

    /// Students who pick up misbehavior left alone beside them. `students` is the whole
    /// group in formation order.
    func spreadMisbehavior(among students: [Student], under kyosanim: Kyosanim) -> Set<Student.ID> {
        let looseness = kyosanim.personality.misbehaviorSpread
            * crowding(of: students.count)
            * (2 - kyosanim.authority)
        var reached: Set<Student.ID> = []
        for slot in students.indices where students[slot].isMisbehaving && students[slot].activeDiscipline == nil {
            let neighbors = Formation.neighbors(of: slot, count: students.count).map { students[$0] }
            // A Teacher's Pet alongside does not join in, which holds the rest back.
            let restraint = neighbors.contains { $0.archetype == .teachersPet } ? 1.25 : 1
            guard students[slot].faultSeverity >= spreadSeverity * restraint / looseness else { continue }
            reached.formUnion(neighbors.filter { $0.fault == nil && $0.leniency <= 0 }.map(\.id))
        }
        return reached
    }
}
