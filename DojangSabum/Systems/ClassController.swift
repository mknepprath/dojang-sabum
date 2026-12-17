import Combine
import Foundation

extension TimeInterval {
    /// Minutes and seconds, such as "1:05".
    var clockText: String { String(format: "%d:%02d", Int(self) / 60, Int(self) % 60) }
}

/// One order or punishment, and the average morale the class lost to it.
struct CostlyMoment: Equatable {
    let classTime: TimeInterval
    let description: String
    let moraleLost: Double
}

struct ClassReport: Equatable {
    /// Each measure is 0...1.
    let improvement: Double
    let discipline: Double
    let timeManagement: Double
    /// `nil` when nothing the class went through cost it morale at a stroke.
    let costliestMoment: CostlyMoment?

    var average: Double { (improvement + discipline + timeManagement) / 3 }

    var stars: Int {
        switch average {
        case 0.85...: return 3
        case 0.60...: return 2
        default: return 1
        }
    }
}

/// Owns class state and phase sequencing. Has no SpriteKit dependency, so the rules can be
/// unit tested without a scene.
@MainActor
final class ClassController: ObservableObject {
    enum State: Equatable {
        case notStarted, running, paused, finished
    }

    struct CalledCommand: Equatable {
        let id = UUID()
        let command: Command
        let studentIDs: [Student.ID]
    }

    struct AddressedStudent: Equatable {
        let id = UUID()
        let studentID: Student.ID
    }

    @Published private(set) var state: State = .notStarted
    @Published private(set) var phase: ClassPhase = .warmUp
    @Published private(set) var classTime: TimeInterval = 0
    @Published private(set) var phaseTime: TimeInterval = 0
    @Published private(set) var students: [Student]
    @Published private(set) var kyosanim: [Kyosanim]
    @Published private(set) var feedback = "Line up to begin"
    @Published private(set) var lastCalled: CalledCommand?
    @Published private(set) var lastAddressed: AddressedStudent?
    @Published var selectedTarget: CommandTarget = .everyone
    @Published var selectedStudentID: Student.ID?

    private(set) var commandSystem = CommandSystem()
    private(set) var disciplineSystem = DisciplineSystem()
    private(set) var moraleSystem = MoraleSystem()

    private let startingSkill: [Student.ID: Double]
    private var phaseDurations: [ClassPhase: TimeInterval] = [:]
    private var directAddressCount = 0
    private var fairResponses = 0
    private var judgedResponses = 0
    private var costliestMoment: CostlyMoment?
    /// Class time weighted by the share of students in sync, and of groups left idle.
    private var syncedTime: TimeInterval = 0
    private var idleTime: TimeInterval = 0

    /// The simulation ticks at a fixed rate so SwiftUI is not invalidated every frame.
    private let tickLength: TimeInterval = 0.1
    private var pendingTime: TimeInterval = 0

    // Untested starting values.
    private let faultChangePerSecond = 0.05
    /// How bad a mistake that was not the student's fault looks. Only the Strict One minds.
    private let blamelessSeverity = 0.3
    /// Seconds a breakthrough stays fresh enough to recognize.
    private let praiseworthyTime: TimeInterval = 15
    /// Share of the effect left when a student is recognized for nothing in particular.
    private let unearnedRecognition = 0.4
    private let escalationSettling = 0.5

    init(students: [Student], kyosanim: [Kyosanim]) {
        self.students = students
        self.kyosanim = kyosanim
        startingSkill = Dictionary(uniqueKeysWithValues: students.map { ($0.id, $0.skill) })
    }

    var totalTargetDuration: TimeInterval {
        ClassPhase.allCases.map(\.targetDuration).reduce(0, +)
    }

    var classMorale: Double { moraleSystem.averageMorale(of: students) }

    var nextPhase: ClassPhase? {
        let phases = ClassPhase.allCases
        guard let index = phases.firstIndex(of: phase), index + 1 < phases.count else { return nil }
        return phases[index + 1]
    }

    var availableCommands: [Command.Kind] {
        let addressed = kyosanim.filter { selectedTarget.includes($0.id) }.flatMap(students(in:))
        return commandSystem.availableCommands(in: phase, for: addressed)
    }

    var selectedStudent: Student? { students.first { $0.id == selectedStudentID } }

    func students(in kyosanim: Kyosanim) -> [Student] {
        kyosanim.studentIDs.compactMap { id in students.first { $0.id == id } }
    }

    func kyosanim(teaching studentID: Student.ID) -> Kyosanim? {
        kyosanim.first { $0.studentIDs.contains(studentID) }
    }

    // MARK: - Class flow

    func start() {
        guard state == .notStarted else { return }
        students = students.map { $0.startingNewClass() }
        trackMorale()
        feedback = phase.displayName
        state = .running
    }

    func togglePause() {
        switch state {
        case .running: state = .paused
        case .paused: state = .running
        case .notStarted, .finished: break
        }
    }

    /// Moves to the next phase in order, or ends class after the last one.
    func advancePhase() {
        guard state == .running else { return }
        if let nextPhase { move(to: nextPhase) } else { endClass() }
    }

    /// The design doc leaves open whether phases are planned before class or chosen live;
    /// this accepts any phase so either can be built on it.
    func move(to newPhase: ClassPhase) {
        guard state == .running, newPhase != phase else { return }
        closePhase()
        phase = newPhase
        phaseTime = 0
        feedback = newPhase.displayName
    }

    func endClass() {
        guard state == .running || state == .paused else { return }
        closePhase()
        state = .finished
        feedback = "Class dismissed"
    }

    private func closePhase() {
        phaseDurations[phase, default: 0] += phaseTime
        let leftEarly = phaseDurations[phase, default: 0] < phase.minimumDuration
        for index in students.indices {
            students[index].endPhase(forfeitingImprovement: leftEarly)
        }
    }

    /// Frame callback from the scene. Banks elapsed time and runs the simulation in fixed steps.
    func tick(deltaTime: TimeInterval) {
        guard state == .running else { return }
        pendingTime += deltaTime
        while state == .running, pendingTime >= tickLength {
            pendingTime -= tickLength
            step(tickLength)
        }
    }

    private func step(_ deltaTime: TimeInterval) {
        classTime += deltaTime
        phaseTime += deltaTime

        var updated: [Student.ID: Student] = [:]
        var breakthroughs: [String] = []
        for teacher in kyosanim {
            var group = students(in: teacher)
            let mood = MoraleSystem.Group(personality: teacher.personality, students: group)
            let idle = commandSystem.idleTime(for: teacher.id, at: classTime)
            for index in group.indices {
                group[index].readyIn = max(group[index].readyIn - deltaTime, 0)
                group[index].leniency = max(group[index].leniency - deltaTime, 0)
                group[index].praiseworthyFor = max(group[index].praiseworthyFor - deltaTime, 0)
                if group[index].isReady, let kind = group[index].currentCommand {
                    group[index].currentCommand = nil
                    if complete(kind, by: &group[index], under: teacher.personality) {
                        breakthroughs.append(group[index].name)
                    }
                }
                moraleSystem.update(
                    &group[index],
                    in: mood,
                    idleTime: idle,
                    isOvertime: phaseTime > phase.overtimeStart,
                    deltaTime: deltaTime
                )
                updateFault(of: &group[index], idleTime: idle, deltaTime: deltaTime)
            }
            moraleSystem.applyClownInfluence(among: &group, in: mood, deltaTime: deltaTime)
            let reached = disciplineSystem.spreadMisbehavior(among: group, under: teacher)
            for index in group.indices {
                if reached.contains(group[index].id) { group[index].commit(.misbehavior, severity: 0.1) }
                disciplineSystem.notice(group[index], by: teacher)
                updated[group[index].id] = group[index]
            }
            commandSystem.updateWindow(for: teacher.id, students: group, at: classTime)
        }
        students = students.map { updated[$0.id] ?? $0 }
        for name in breakthroughs { celebrate(name) }
        measure(deltaTime)

        let changes = disciplineSystem.update(deltaTime: deltaTime)
        changes.started.forEach(beginDiscipline)
        changes.finished.forEach(endDiscipline)
        refreshKyosanimActions()
        trackMorale()

        if phaseTime >= phase.hardLimit { advancePhase() }
    }

    /// Books a command the student just finished. Returns true at a breakthrough.
    private func complete(
        _ kind: Command.Kind,
        by student: inout Student,
        under personality: Kyosanim.Personality
    ) -> Bool {
        guard kind.isDrill else { return false }
        if kind.isTechnique, student.leniency <= 0 {
            if student.belt < kind.minimumBelt {
                student.commit(.aboveRank, severity: 0.4)
            } else if student.morale < moraleSystem.driftThreshold {
                student.commit(.carelessTechnique, severity: 0.4)
            }
        }
        if personality == .competitor { student.challenge() }
        let growth = personality.skillGrowthMultiplier(in: phase)
        student.improveSkill(by: 0.002 * growth * student.executionQuality(of: kind))
        student.finishDrill(kind, pace: personality.pace)
        if student.practice(kind, patience: personality.patience) {
            student.praiseworthyFor = praiseworthyTime
            return true
        }
        if kind.isTechnique, student.leniency <= 0, student.archetype == .awkward, !student.mastered.contains(kind) {
            student.commit(.coordination, severity: blamelessSeverity)
        }
        return false
    }

    /// Keeps the moment since `moraleBefore` if it cost the class more than any other.
    private func recordCost(of description: String, moraleBefore: Double) {
        let lost = moraleBefore - classMorale
        guard lost > max(costliestMoment?.moraleLost ?? 0, 0.001) else { return }
        costliestMoment = CostlyMoment(classTime: classTime, description: description, moraleLost: lost)
    }

    private func celebrate(_ name: String) {
        feedback = "\(name) finally gets it!"
        applyToClass(.sawRecognition)
    }

    private func applyToClass(_ event: MoraleSystem.Event) {
        for teacher in kyosanim {
            let mood = mood(of: teacher)
            forEachStudent(of: teacher) { moraleSystem.apply(event, to: &$0, in: mood) }
        }
    }

    private func mood(of teacher: Kyosanim) -> MoraleSystem.Group {
        MoraleSystem.Group(personality: teacher.personality, students: students(in: teacher))
    }

    private func trackMorale() {
        let groups = Dictionary(uniqueKeysWithValues: kyosanim.map { ($0.id, students(in: $0)) })
        moraleSystem.track(groups, at: classTime)
    }

    private func updateFault(of student: inout Student, idleTime: TimeInterval, deltaTime: TimeInterval) {
        guard student.activeDiscipline == nil else { return }
        if let fault = student.fault {
            if fault.isStudentsFault {
                student.worsenFault(by: faultChangePerSecond * deltaTime)
            } else {
                student.settle(by: faultChangePerSecond * deltaTime)
            }
            return
        }
        guard student.leniency <= 0 else { return }
        switch student.archetype {
        case .classClown where !student.isTurnedClown && idleTime > moraleSystem.idleGracePeriod:
            student.commit(.misbehavior, severity: 0.1)
        case .littleKid where phaseTime > phase.targetDuration:
            student.commit(.lowEffort, severity: 0.1)
        default:
            break
        }
    }

    private func measure(_ deltaTime: TimeInterval) {
        let synced = students.filter { !$0.isOutOfSync }.count
        syncedTime += deltaTime * Double(synced) / Double(max(students.count, 1))
        let idle = kyosanim.filter {
            commandSystem.idleTime(for: $0.id, at: classTime) > moraleSystem.idleGracePeriod
        }.count
        idleTime += deltaTime * Double(idle) / Double(max(kyosanim.count, 1))
    }

    // MARK: - Orders

    func issue(_ kind: Command.Kind) {
        guard state == .running, availableCommands.contains(kind) else { return }
        let result = commandSystem.issue(
            kind,
            to: selectedTarget,
            kyosanim: kyosanim,
            students: students,
            at: classTime
        )
        feedback = result.feedback
        let moraleBefore = classMorale

        for teacher in kyosanim where selectedTarget.includes(teacher.id) {
            let mood = mood(of: teacher)
            forEachStudent(of: teacher) { student in
                moraleSystem.applyCommandEffect(result, to: &student, in: mood)
                if result.confusedStudentIDs.contains(student.id), student.leniency <= 0 {
                    student.commit(.unclearCommand, severity: blamelessSeverity)
                }
                guard result.performingStudentIDs.contains(student.id) else { return }
                student.readyIn = commandSystem.responseTime(of: student, to: kind, authority: teacher.authority)
                student.currentCommand = kind
            }
        }
        recordCost(
            of: result.missingSetup.map { "\(kind.title) without \($0.title)" } ?? result.feedback,
            moraleBefore: moraleBefore
        )
        guard result.didStart else { return }
        lastCalled = CalledCommand(
            command: result.command,
            studentIDs: students.map(\.id).filter(result.performingStudentIDs.contains)
        )
        refreshKyosanimActions()

        if kind == .bowOut, selectedTarget == .everyone { endClass() }
    }

    func address(_ studentID: Student.ID, with address: DirectAddress) {
        guard state == .running,
              let teacherIndex = kyosanim.firstIndex(where: { $0.studentIDs.contains(studentID) }),
              let studentIndex = students.firstIndex(where: { $0.id == studentID }) else { return }
        let mood = mood(of: kyosanim[teacherIndex])
        var overruled: DisciplineSystem.Verdict?
        // Stepping in is an exception, and works less well the more it is used.
        let weight = 1 / (1 + 0.5 * Double(directAddressCount))

        switch address {
        case .override:
            guard let canceled = disciplineSystem.overrideDiscipline(of: &students[studentIndex]) else {
                feedback = "Nothing to override"
                return
            }
            overruled = canceled.verdict
            judgedResponses += 1
            if canceled.verdict != .fair { fairResponses += 1 }
            feedback = canceled.verdict == .fair ? "Overrode a fair call" : "Good override"
        case .escalate:
            let student = students[studentIndex]
            guard student.fault != nil || student.activeDiscipline != nil
                || disciplineSystem.intent(for: studentID) != nil else {
                feedback = "Nothing to escalate"
                return
            }
            disciplineSystem.cancelDiscipline(of: &students[studentIndex])
            settleNeighbors(of: studentID, in: kyosanim[teacherIndex], by: escalationSettling * weight)
            feedback = "\(students[studentIndex].name) settles down"
        case .recognize:
            let isEarned = students[studentIndex].praiseworthyFor > 0
            let scale = weight * (isEarned ? 1 : unearnedRecognition)
            students[studentIndex].praiseworthyFor = 0
            moraleSystem.apply(.recognized, to: &students[studentIndex], in: mood, scale: scale)
            forEachStudent(of: kyosanim[teacherIndex]) { classmate in
                guard classmate.id != studentID else { return }
                moraleSystem.apply(.sawRecognition, to: &classmate, in: mood, scale: scale)
            }
            feedback = "\(students[studentIndex].name) is recognized"
        }

        directAddressCount += 1
        lastAddressed = AddressedStudent(studentID: studentID)
        commandSystem.chargeAuthority(of: &kyosanim[teacherIndex], for: address, overruled: overruled)
        refreshKyosanimActions()
        selectedStudentID = nil
    }

    /// Leaves alone anyone their Kyosanim is already dealing with.
    private func settleNeighbors(of studentID: Student.ID, in teacher: Kyosanim, by amount: Double) {
        guard let slot = teacher.studentIDs.firstIndex(of: studentID) else { return }
        let neighborIDs = Formation.neighbors(of: slot, count: teacher.studentIDs.count)
            .map { teacher.studentIDs[$0] }
        forEachStudent(of: teacher) { student in
            guard neighborIDs.contains(student.id), disciplineSystem.intent(for: student.id) == nil else { return }
            student.settle(by: amount)
        }
    }

    // MARK: - Discipline

    private func beginDiscipline(_ intent: DisciplineIntent) {
        guard let index = students.firstIndex(where: { $0.id == intent.studentID }),
              let teacher = kyosanim(teaching: intent.studentID) else { return }
        let moraleBefore = classMorale
        let verdict = disciplineSystem.executeDiscipline(intent, on: &students[index])
        judgedResponses += 1
        if verdict == .fair { fairResponses += 1 }

        var group = students(in: teacher)
        moraleSystem.applyDisciplineEffect(
            of: intent.action,
            verdict: verdict,
            on: intent.studentID,
            among: &group,
            in: mood(of: teacher)
        )
        let updated = Dictionary(uniqueKeysWithValues: group.map { ($0.id, $0) })
        students = students.map { updated[$0.id] ?? $0 }
        let judgment = verdict == .fair ? "" : " (\(verdict.rawValue))"
        recordCost(
            of: "\(intent.action.displayName) for \(students[index].name)\(judgment)",
            moraleBefore: moraleBefore
        )
    }

    private func endDiscipline(_ intent: DisciplineIntent) {
        guard let index = students.firstIndex(where: { $0.id == intent.studentID }),
              let teacher = kyosanim(teaching: intent.studentID) else { return }
        let classmates = students(in: teacher).filter { $0.id != intent.studentID }
        let isDrifting = classmates.filter(\.isOutOfSync).count * 2 > classmates.count
        let worked = disciplineSystem.finishDiscipline(
            intent,
            on: &students[index],
            groupIsDrifting: isDrifting
        )
        guard worked else {
            feedback = "\(students[index].name) ignores the redirect"
            return
        }
        if students[index].archetype == .littleKid, intent.action == .redirection {
            applyToClass(.sawKindnessToLittleKid)
        }
    }

    private func refreshKyosanimActions() {
        var updated = kyosanim
        for index in updated.indices {
            let id = updated[index].id
            let intent = disciplineSystem.intents.first { $0.kyosanimID == id && $0.stage != .noticing }
            if let intent {
                updated[index].action = intent.stage == .signaled
                    ? .signaling(intent.action, studentID: intent.studentID)
                    : .disciplining(intent.action, studentID: intent.studentID)
            } else if let called = lastCalled,
                      classTime - called.command.issuedAt < 2,
                      called.command.target.includes(id) {
                updated[index].action = .calling(called.command.kind)
            } else {
                updated[index].action = .observing
            }
        }
        if updated != kyosanim { kyosanim = updated }
    }

    private func forEachStudent(of teacher: Kyosanim, _ body: (inout Student) -> Void) {
        for index in students.indices where teacher.studentIDs.contains(students[index].id) {
            body(&students[index])
        }
    }

    // MARK: - Report

    func makeReport() -> ClassReport {
        let gains = students.map { student -> Double in
            let start = startingSkill[student.id] ?? student.skill
            let room = student.belt.skillCap - start
            return room > 0 ? (student.skill - start) / room : 1
        }
        // A full class is expected to close about a tenth of the gap to the skill cap.
        let averageGain = gains.reduce(0, +) / Double(max(gains.count, 1))
        let fairness = judgedResponses == 0 ? 1 : Double(fairResponses) / Double(judgedResponses)
        let completed = ClassPhase.allCases.filter {
            phaseDurations[$0, default: 0] >= $0.minimumDuration
        }
        let overrun = max(classTime / totalTargetDuration - 1, 0)

        let sync = classTime > 0 ? syncedTime / classTime : 1
        let idleShare = classTime > 0 ? idleTime / classTime : 0
        let coverage = Double(completed.count) / Double(ClassPhase.allCases.count)

        return ClassReport(
            improvement: min(max(averageGain / 0.1, 0), 1),
            discipline: commandSystem.punctuality * 0.5 + fairness * 0.3 + sync * 0.2,
            timeManagement: max(coverage - overrun - idleShare, 0),
            costliestMoment: costliestMoment
        )
    }
}

extension ClassController {
    /// The only roster until there is save data to load one from. Covers every belt and
    /// archetype, and every personality but the By-the-Book One.
    static func sample() -> ClassController {
        let groups: [(String, Kyosanim.Personality, [Student])] = [
            ("Park", .encouraging, [
                Student(name: "Mina", belt: .white, archetype: .littleKid),
                Student(name: "Theo", belt: .white, archetype: .littleKid),
                Student(name: "June", belt: .yellow, archetype: .awkward),
                Student(name: "Omar", belt: .white)
            ]),
            ("Lee", .strict, [
                Student(name: "Rafi", belt: .green, archetype: .classClown),
                Student(name: "Nora", belt: .yellow, archetype: .teachersPet),
                Student(name: "Eli", belt: .yellow, archetype: .awkward),
                Student(name: "Sana", belt: .green)
            ]),
            ("Kang", .competitor, [
                Student(name: "Yuna", belt: .blue, archetype: .shiningStar),
                Student(name: "Dean", belt: .red, archetype: .shiningStar),
                Student(name: "Cleo", belt: .blue, archetype: .classClown),
                Student(name: "Marc", belt: .red)
            ])
        ]
        return ClassController(
            students: groups.flatMap(\.2),
            kyosanim: groups.map { Kyosanim(name: $0.0, personality: $0.1, studentIDs: $0.2.map(\.id)) }
        )
    }
}
