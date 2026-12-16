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

    /// The simulation ticks at a fixed rate so SwiftUI is not invalidated every frame.
    private let tick: TimeInterval = 0.1
    private var pendingTime: TimeInterval = 0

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
        state = .running
    }

    func togglePause() {
        switch state {
        case .running: state = .paused
        case .paused: state = .running
        case .notStarted, .finished: break
        }
    }

    /// The design doc leaves open whether phases are planned before class or chosen live;
    /// this accepts any phase so either can be built on it.
    func move(to newPhase: ClassPhase) {
        guard state == .running, newPhase != phase else { return }
        phaseDurations[phase, default: 0] += phaseTime
        phase = newPhase
        phaseTime = 0
        feedback = newPhase.displayName
        // TODO: Lower execution quality later in class if warm-up or stretching was
        // skipped, and forfeit improvement when a phase is left too early.
    }

    func finish() {
        guard state == .running else { return }
        phaseDurations[phase, default: 0] += phaseTime
        state = .finished
    }

    func update(deltaTime: TimeInterval) {
        guard state == .running else { return }
        pendingTime += deltaTime
        while pendingTime >= tick {
            pendingTime -= tick
            step(tick)
        }
    }

    private func step(_ deltaTime: TimeInterval) {
        classTime += deltaTime
        phaseTime += deltaTime

        var updated = students
        for index in updated.indices {
            updated[index].readyIn = max(updated[index].readyIn - deltaTime, 0)
            guard let teacher = kyosanim(teaching: updated[index].id) else { continue }
            moraleSystem.update(
                &updated[index],
                under: teacher.personality,
                idleTime: commandSystem.idleTime(for: teacher.id, at: classTime),
                deltaTime: deltaTime
            )
            disciplineSystem.notice(updated[index], by: teacher)
        }
        students = updated
        // TODO: Generate faults here: Class Clown misbehavior, Little Kids wandering in long
        // drills, careless technique at low morale. Until then no Kyosanim has anything to
        // discipline.

        for teacher in kyosanim {
            commandSystem.updateWindow(for: teacher.id, students: students(in: teacher), at: classTime)
        }

        let changes = disciplineSystem.update(deltaTime: deltaTime)
        changes.started.forEach(beginDiscipline)
        changes.finished.forEach(endDiscipline)
        refreshKyosanimActions()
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
                    if student.archetype?.canDrift ?? true {
                        student.drift = min(student.drift + 0.1, moraleSystem.maximumDrift)
                    }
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
                let growth = teacher.personality.skillGrowthMultiplier(in: phase)
                student.improveSkill(by: 0.002 * growth * student.executionQuality)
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

        if kind == .bowOut, selectedTarget == .everyone { finish() }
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
            students[studentIndex].fault = nil
            judgedResponses += 1
            let verdict = disciplineSystem.judge(response, for: students[studentIndex])
            if verdict != .fair { fairResponses += 1 }
            feedback = verdict == .fair ? "Overrode a fair call" : "Good override"
        case .escalate:
            // TODO: Settle neighboring students as well, with less effect on each use.
            _ = disciplineSystem.override(studentID: studentID)
            students[studentIndex].activeDiscipline = nil
            students[studentIndex].fault = nil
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
        if address.weakensKyosanim {
            kyosanim[teacherIndex].authority = max(kyosanim[teacherIndex].authority - 0.2, 0)
        }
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
        students[index].fault = nil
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
            phaseDurations[$0, default: 0] >= $0.targetDuration * 0.5
        }
        let overrun = max(classTime / totalTargetDuration - 1, 0)

        // TODO: Include time spent in sync and idle time, and name the single moment that
        // cost the most so a low score can be acted on.
        return ClassReport(
            improvement: min(averageGain / 0.1, 1),
            discipline: commandSystem.punctuality * 0.7 + fairness * 0.3,
            timeManagement: max(Double(completed.count) / Double(ClassPhase.allCases.count) - overrun, 0)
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
