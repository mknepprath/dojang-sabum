import Combine
import Foundation

struct ClassReport: Equatable {
    /// Each measure is 0...1.
    let improvement: Double
    let discipline: Double
    let timeManagement: Double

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

    @Published private(set) var state: State = .notStarted
    @Published private(set) var phase: ClassPhase = .warmUp
    @Published private(set) var classTime: TimeInterval = 0
    @Published private(set) var phaseTime: TimeInterval = 0
    @Published private(set) var students: [Student]
    @Published private(set) var kyosanim: [Kyosanim]
    @Published private(set) var feedback = "Line up to begin"
    @Published private(set) var lastCalled: CalledCommand?
    @Published var selectedTarget: Command.Target = .everyone
    @Published var selectedStudentID: Student.ID?

    private(set) var commandSystem = CommandSystem()
    private(set) var disciplineSystem = DisciplineSystem()
    let moraleSystem = MoraleSystem()

    private let startingSkill: [Student.ID: Double]
    private var phaseDurations: [ClassPhase: TimeInterval] = [:]
    private var directAddressCount = 0
    private var fairResponses = 0
    private var judgedResponses = 0
    /// Class time weighted by the share of students in sync, and of groups left idle.
    private var syncedTime: TimeInterval = 0
    private var idleTime: TimeInterval = 0

    /// The simulation ticks at a fixed rate so SwiftUI is not invalidated every frame.
    private let tickLength: TimeInterval = 0.1
    private var pendingTime: TimeInterval = 0

    // Untested starting values.
    private let restlessLossPerSecond = 0.01
    private let faultChangePerSecond = 0.05
    /// Seconds before a student who was just corrected can slip again.
    private let settledTime: TimeInterval = 10

    init(students: [Student], kyosanim: [Kyosanim]) {
        self.students = students
        self.kyosanim = kyosanim
        startingSkill = Dictionary(uniqueKeysWithValues: students.map { ($0.id, $0.skill) })
    }

    var totalTargetDuration: TimeInterval {
        ClassPhase.allCases.map(\.targetDuration).reduce(0, +)
    }

    var classMorale: Double { moraleSystem.groupMorale(of: students) }

    var nextPhase: ClassPhase? {
        let phases = ClassPhase.allCases
        guard let index = phases.firstIndex(of: phase), index + 1 < phases.count else { return nil }
        return phases[index + 1]
    }

    var availableCommands: [Command.Kind] { commandSystem.availableCommands(in: phase) }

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

    /// Frame callback from the scene.
    func update(deltaTime: TimeInterval) { tick(deltaTime: deltaTime) }

    /// Banks elapsed time and runs the simulation in fixed steps.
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

        var updated = students
        var breakthroughs: [String] = []
        for index in updated.indices {
            guard let teacher = kyosanim(teaching: updated[index].id) else { continue }
            let idle = commandSystem.idleTime(for: teacher.id, at: classTime)
            updated[index].readyIn = max(updated[index].readyIn - deltaTime, 0)
            updated[index].leniency = max(updated[index].leniency - deltaTime, 0)
            if updated[index].isReady, let kind = updated[index].currentCommand {
                updated[index].currentCommand = nil
                if complete(kind, by: &updated[index], under: teacher.personality) {
                    breakthroughs.append(updated[index].name)
                }
            }
            moraleSystem.update(
                &updated[index],
                under: teacher.personality,
                idleTime: idle,
                deltaTime: deltaTime
            )
            if phaseTime > phase.overtimeStart {
                let loss = restlessLossPerSecond * teacher.personality.moraleLossMultiplier
                updated[index].adjustMorale(by: -loss * deltaTime)
            }
            updateFault(of: &updated[index], idleTime: idle, deltaTime: deltaTime)
            if let fault = updated[index].fault, updated[index].leniency <= 0,
               updated[index].faultSeverity >= teacher.personality.disciplineThreshold(for: fault) {
                disciplineSystem.notice(updated[index], by: teacher)
            }
        }
        students = updated
        for name in breakthroughs { celebrate(name) }

        for teacher in kyosanim {
            commandSystem.updateWindow(for: teacher.id, students: students(in: teacher), at: classTime)
        }
        measure(deltaTime)

        let changes = disciplineSystem.update(deltaTime: deltaTime)
        changes.started.forEach(beginDiscipline)
        changes.finished.forEach(endDiscipline)
        refreshKyosanimActions()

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
        return student.practice(kind, patience: personality.patience)
    }

    private func celebrate(_ name: String) {
        feedback = "\(name) finally gets it!"
        for teacher in kyosanim {
            forEachStudent(of: teacher) { student in
                moraleSystem.apply(.sawRecognition, to: &student, under: teacher.personality)
            }
        }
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
        let addressed = kyosanim.filter {
            selectedTarget == .everyone || selectedTarget == .kyosanim($0.id)
        }
        let ids = addressed.map(\.id)
        let command = Command(kind: kind, target: selectedTarget, issuedAt: classTime)
        var timing = commandSystem.timing(of: kind, for: ids, at: classTime)
        if commandSystem.isMissingSetup(kind) { timing = .early }
        feedback = "\(kind.title) \(timing.rawValue)"

        if timing == .early {
            // An order given before everyone is ready does not start; it only confuses.
            for teacher in addressed {
                forEachStudent(of: teacher) { student in
                    guard !student.isReady else { return }
                    moraleSystem.apply(.unclearCommand, to: &student, under: teacher.personality)
                    student.addDrift(0.1, maximum: moraleSystem.maximumDrift)
                }
            }
            commandSystem.recordEarly(command)
            return
        }

        for teacher in addressed {
            forEachStudent(of: teacher) { student in
                guard student.activeDiscipline == nil else { return }
                moraleSystem.apply(
                    timing == .late ? .commandLate : .commandInWindow,
                    to: &student,
                    under: teacher.personality
                )
                if kind == .attention { moraleSystem.resetDrift(&student) }
                student.readyIn = commandSystem.responseTime(of: student, to: kind)
                student.currentCommand = kind
            }
        }
        commandSystem.record(command, timing: timing, for: ids)
        lastCalled = CalledCommand(
            command: command,
            studentIDs: addressed.flatMap(\.studentIDs).filter { id in
                students.first { $0.id == id }?.activeDiscipline == nil
            }
        )
        refreshKyosanimActions()

        if kind == .bowOut, selectedTarget == .everyone { endClass() }
    }

    func address(_ studentID: Student.ID, with address: DirectAddress) {
        guard state == .running,
              let teacherIndex = kyosanim.firstIndex(where: { $0.studentIDs.contains(studentID) }),
              let studentIndex = students.firstIndex(where: { $0.id == studentID }) else { return }
        let personality = kyosanim[teacherIndex].personality

        switch address {
        case .override:
            guard let response = disciplineSystem.override(studentID: studentID) else {
                feedback = "Nothing to override"
                return
            }
            students[studentIndex].activeDiscipline = nil
            students[studentIndex].clearFault()
            students[studentIndex].leniency = settledTime
            judgedResponses += 1
            let verdict = disciplineSystem.judge(response, for: students[studentIndex])
            if verdict != .fair { fairResponses += 1 }
            feedback = verdict == .fair ? "Overrode a fair call" : "Good override"
        case .escalate:
            // TODO: Settle neighboring students as well, with less effect on each use.
            _ = disciplineSystem.override(studentID: studentID)
            students[studentIndex].activeDiscipline = nil
            students[studentIndex].clearFault()
            students[studentIndex].leniency = settledTime
            feedback = "\(students[studentIndex].name) settles down"
        case .recognize:
            // TODO: Scale by whether the student has done something worth recognizing.
            moraleSystem.apply(.recognized, to: &students[studentIndex], under: personality)
            forEachStudent(of: kyosanim[teacherIndex]) { classmate in
                guard classmate.id != studentID else { return }
                moraleSystem.apply(.sawRecognition, to: &classmate, under: personality)
            }
            feedback = "\(students[studentIndex].name) is recognized"
        }

        directAddressCount += 1
        kyosanim[teacherIndex].loseAuthority(address.authorityCost)
        refreshKyosanimActions()
        selectedStudentID = nil
    }

    func move(_ studentID: Student.ID, to kyosanimID: Kyosanim.ID) {
        // TODO: Reassign a student to another Kyosanim mid-class, at the cost of class time.
    }

    // MARK: - Discipline

    private func beginDiscipline(_ response: DisciplineSystem.Response) {
        guard let index = students.firstIndex(where: { $0.id == response.studentID }),
              let teacher = kyosanim(teaching: response.studentID) else { return }
        let verdict = disciplineSystem.judge(response, for: students[index])
        judgedResponses += 1
        if verdict == .fair { fairResponses += 1 }

        students[index].currentCommand = nil
        students[index].activeDiscipline = response.action
        students[index].timesDisciplined += 1
        moraleSystem.apply(.disciplined(response.action), to: &students[index], under: teacher.personality)
        if verdict == .unfair {
            forEachStudent(of: teacher) { student in
                moraleSystem.apply(.unfairPunishment, to: &student, under: teacher.personality)
            }
        }
    }

    private func endDiscipline(_ response: DisciplineSystem.Response) {
        guard let index = students.firstIndex(where: { $0.id == response.studentID }) else { return }
        students[index].activeDiscipline = nil
        students[index].clearFault()
        students[index].leniency = settledTime
        students[index].tire(by: response.action.effort)
        students[index].improveSkill(by: response.action.skillGain)
    }

    private func refreshKyosanimActions() {
        var updated = kyosanim
        for index in updated.indices {
            let id = updated[index].id
            let response = disciplineSystem.responses.first { $0.kyosanimID == id && $0.stage != .noticing }
            if let response {
                updated[index].action = response.stage == .signaled
                    ? .signaling(response.action, studentID: response.studentID)
                    : .disciplining(response.action, studentID: response.studentID)
            } else if let called = lastCalled,
                      classTime - called.command.issuedAt < 2,
                      called.command.target == .everyone || called.command.target == .kyosanim(id) {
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

        // TODO: Name the single moment that cost the most so a low score can be acted on.
        return ClassReport(
            improvement: min(max(averageGain / 0.1, 0), 1),
            discipline: commandSystem.punctuality * 0.5 + fairness * 0.3 + sync * 0.2,
            timeManagement: max(coverage - overrun - idleShare, 0)
        )
    }
}

extension ClassController {
    /// Placeholder roster covering every belt, archetype and personality.
    static func sample() -> ClassController {
        // TODO: Load rosters from save data and stage definitions from data files.
        let groups: [(String, Kyosanim.Personality, [Student])] = [
            ("Park", .encouraging, [
                Student(name: "Mina", belt: .white, archetype: .littleKid),
                Student(name: "Theo", belt: .white, archetype: .littleKid),
                Student(name: "June", belt: .yellow, archetype: .awkward),
                Student(name: "Omar", belt: .white),
                Student(name: "Iris", belt: .yellow),
                Student(name: "Cole", belt: .white)
            ]),
            ("Lee", .strict, [
                Student(name: "Rafi", belt: .green, archetype: .classClown),
                Student(name: "Nora", belt: .yellow, archetype: .teachersPet),
                Student(name: "Eli", belt: .yellow),
                Student(name: "Sana", belt: .green),
                Student(name: "Hugo", belt: .yellow),
                Student(name: "Wren", belt: .green)
            ]),
            ("Choi", .byTheBook, [
                Student(name: "Lena", belt: .green),
                Student(name: "Ravi", belt: .blue),
                Student(name: "Tess", belt: .green),
                Student(name: "Amir", belt: .blue),
                Student(name: "Faye", belt: .green),
                Student(name: "Noel", belt: .blue)
            ]),
            ("Kang", .competitor, [
                Student(name: "Yuna", belt: .blue, archetype: .shiningstar),
                Student(name: "Dean", belt: .red),
                Student(name: "Cleo", belt: .blue),
                Student(name: "Marc", belt: .red),
                Student(name: "Vera", belt: .red),
                Student(name: "Finn", belt: .blue)
            ])
        ]
        return ClassController(
            students: groups.flatMap(\.2),
            kyosanim: groups.map { Kyosanim(name: $0.0, personality: $0.1, studentIDs: $0.2.map(\.id)) }
        )
    }
}
