import SpriteKit

/// Draws the class from above. Holds no rules: it feeds time to `ClassController` and
/// shows whatever state comes back.
final class ClassScene: SKScene {
    private let classController: ClassController
    private let onFinish: () -> Void

    private let floor = DojangFloorNode()
    private let headSabum = HeadSabumNode()
    private let phaseBanner = SKSpriteNode(color: .black.withAlphaComponent(0.8), size: CGSize(width: 240, height: 44))
    private let phaseLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private var kyosanimNodes: [Kyosanim.ID: KyosanimNode] = [:]
    private var studentNodes: [Student.ID: StudentNode] = [:]

    private var lastUpdateTime: TimeInterval?
    private var lastPerformedCommand: UUID?
    private var lastShownAddress: UUID?
    private var shownPhase: ClassPhase
    private var hasFinished = false

    init(size: CGSize, controller: ClassController, onFinish: @escaping () -> Void) {
        classController = controller
        shownPhase = controller.phase
        self.onFinish = onFinish
        super.init(size: size)
        backgroundColor = UIColor(named: "FloorWall") ?? .black
        buildNodes()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - Layout

    private func buildNodes() {
        addChild(floor)
        headSabum.zPosition = 20
        floor.addChild(headSabum)
        for kyosanim in classController.kyosanim {
            let node = KyosanimNode(kyosanim: kyosanim)
            node.zPosition = 15
            kyosanimNodes[kyosanim.id] = node
            floor.addChild(node)
            for student in classController.students(in: kyosanim) {
                let studentNode = StudentNode(student: student)
                studentNode.zPosition = 10
                studentNodes[student.id] = studentNode
                floor.addChild(studentNode)
            }
        }

        phaseLabel.fontSize = 22
        phaseLabel.verticalAlignmentMode = .center
        phaseLabel.zPosition = 1
        phaseBanner.addChild(phaseLabel)
        phaseBanner.zPosition = 50
        phaseBanner.isHidden = true
        addChild(phaseBanner)
    }

    override func didMove(to view: SKView) {
        layoutFloor()
        enterThroughDoors()
    }

    override func didChangeSize(_ oldSize: CGSize) { layoutFloor() }

    private func layoutFloor() {
        guard let view else { return }
        let safeArea = view.safeAreaInsets
        let safeHeight = size.height - safeArea.top - safeArea.bottom
        let top = safeArea.top + OverlayLayout.topHeight
        let bottom = safeArea.bottom + OverlayLayout.bottomHeight(in: safeHeight)
        let floorSize = CGSize(width: size.width, height: size.height - top - bottom)
        guard floorSize.width > 0, floorSize.height > 0 else { return }

        floor.position = CGPoint(x: size.width / 2, y: bottom + floorSize.height / 2)
        floor.layout(size: floorSize, groupSizes: classController.kyosanim.map(\.studentIDs.count))

        headSabum.moveHome(to: floor.headSabumPosition(in: shownPhase))
        for (groupIndex, kyosanim) in classController.kyosanim.enumerated() {
            kyosanimNodes[kyosanim.id]?.moveHome(to: floor.kyosanimPosition(group: groupIndex, in: shownPhase))
            for (slot, studentID) in kyosanim.studentIDs.enumerated() {
                studentNodes[studentID]?.moveHome(
                    to: floor.studentPosition(group: groupIndex, slot: slot, in: shownPhase),
                    sideline: floor.sidelinePosition(group: groupIndex, slot: slot, in: shownPhase)
                )
            }
        }
    }

    /// The Kyosanim are already on the mat; everyone else comes in through the nearest door.
    private func enterThroughDoors() {
        let spot = floor.headSabumPosition(in: shownPhase)
        headSabum.walkHome(to: spot, from: floor.doorPosition(nearest: spot.x))
        for node in studentNodes.values {
            node.enter(from: floor.doorPosition(nearest: node.position.x))
        }
    }

    private func leaveThroughDoors() {
        headSabum.walkHome(to: floor.doorPosition(nearest: headSabum.position.x))
        for node in studentNodes.values {
            node.leave(through: floor.doorPosition(nearest: node.position.x))
        }
    }

    /// Walks everyone to where they stand for the phase now shown. Kyosanim follow their
    /// `station`.
    private func rearrangeClass() {
        headSabum.walkHome(to: floor.headSabumPosition(in: shownPhase))
        for (groupIndex, kyosanim) in classController.kyosanim.enumerated() {
            for (slot, studentID) in kyosanim.studentIDs.enumerated() {
                studentNodes[studentID]?.walkHome(
                    to: floor.studentPosition(group: groupIndex, slot: slot, in: shownPhase),
                    sideline: floor.sidelinePosition(group: groupIndex, slot: slot, in: shownPhase)
                )
            }
        }
    }

    // MARK: - Frame update

    override func update(_ currentTime: TimeInterval) {
        // The clamp keeps a return from the background from skipping through class.
        let deltaTime = min(currentTime - (lastUpdateTime ?? currentTime), 0.25)
        lastUpdateTime = currentTime
        classController.tick(deltaTime: deltaTime)
        syncNodes()

        if classController.state == .finished, !hasFinished {
            hasFinished = true
            leaveThroughDoors()
            run(.sequence([.wait(forDuration: 1.5), .run { [onFinish] in onFinish() }]))
        }
    }

    private func syncNodes() {
        floor.isPaused = classController.state == .paused

        for student in classController.students {
            studentNodes[student.id]?.update(
                with: student,
                isSelected: classController.selectedStudentID == student.id
            )
        }

        for (id, node) in studentNodes {
            node.showCountdown(for: classController.disciplineSystem.intent(for: id))
        }

        if classController.phase != shownPhase {
            shownPhase = classController.phase
            rearrangeClass()
            showPhaseBanner(shownPhase.displayName)
        }

        for (groupIndex, kyosanim) in classController.kyosanim.enumerated() {
            kyosanimNodes[kyosanim.id]?.update(
                with: kyosanim,
                isSelected: classController.selectedTarget.includes(kyosanim.id),
                station: station(of: kyosanim, group: groupIndex)
            )
        }

        if let called = classController.lastCalled, called.id != lastPerformedCommand {
            lastPerformedCommand = called.id
            perform(called)
        }
        if let addressed = classController.lastAddressed, addressed.id != lastShownAddress {
            lastShownAddress = addressed.id
            showAddress(of: addressed.studentID)
        }
    }

    /// Beside the student a Kyosanim is dealing with, or in front of their group. A student
    /// sitting out is left to it.
    private func station(of kyosanim: Kyosanim, group: Int) -> CGPoint {
        switch kyosanim.action {
        case .signaling(_, let studentID), .disciplining(.pushups, let studentID),
             .disciplining(.horseStance, let studentID), .disciplining(.redirection, let studentID):
            guard let slot = kyosanim.studentIDs.firstIndex(of: studentID) else { break }
            return floor.besideStudent(group: group, slot: slot, in: shownPhase)
        case .observing, .calling, .disciplining(.sittingOut, _):
            break
        }
        return floor.kyosanimPosition(group: group, in: shownPhase)
    }

    /// The Head Sabum steps onto the floor and the room turns to look.
    private func showAddress(of studentID: Student.ID) {
        guard let addressed = studentNodes[studentID] else { return }
        headSabum.step(toward: addressed.position)
        for (id, node) in studentNodes where id != studentID {
            node.look(toward: addressed.position)
        }
    }

    private func perform(_ called: ClassController.CalledCommand) {
        headSabum.giveOrder()
        for (id, node) in kyosanimNodes where called.command.target.includes(id) {
            node.callCommand()
        }
        for student in classController.students where called.studentIDs.contains(student.id) {
            studentNodes[student.id]?.executeCommand(
                called.command.kind,
                syncOffset: student.syncOffset(for: called.command.kind),
                quality: student.executionQuality(of: called.command.kind)
            )
        }
    }

    /// Slides in from the left, holds long enough to read, and leaves to the right.
    private func showPhaseBanner(_ title: String) {
        phaseLabel.text = title
        let offscreen = phaseBanner.size.width / 2
        let slideIn = SKAction.moveTo(x: size.width / 2, duration: 0.3)
        slideIn.timingMode = .easeOut
        let slideOut = SKAction.moveTo(x: size.width + offscreen, duration: 0.3)
        slideOut.timingMode = .easeIn

        phaseBanner.removeAllActions()
        phaseBanner.position = CGPoint(x: -offscreen, y: floor.position.y)
        phaseBanner.isHidden = false
        phaseBanner.run(.sequence([slideIn, .wait(forDuration: 1.2), slideOut, .hide()]))
    }

    // MARK: - Input

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let point = touch.location(in: floor)
        let reach: CGFloat = 26

        let kyosanim = kyosanimNodes.min { distance($0.value, point) < distance($1.value, point) }
        let student = studentNodes.min { distance($0.value, point) < distance($1.value, point) }

        if let kyosanim, distance(kyosanim.value, point) <= reach,
           distance(kyosanim.value, point) <= (student.map { distance($0.value, point) } ?? .infinity) {
            classController.selectedStudentID = nil
            classController.selectedTarget = .kyosanim(kyosanim.key)
        } else if let student, distance(student.value, point) <= reach {
            classController.selectedStudentID = student.key
        } else {
            classController.selectedStudentID = nil
            classController.selectedTarget = .everyone
        }
    }

    private func distance(_ node: SKNode, _ point: CGPoint) -> CGFloat {
        hypot(node.position.x - point.x, node.position.y - point.y)
    }
}
