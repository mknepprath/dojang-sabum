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
    private var shownPhase: ClassPhase
    private var hasFinished = false

    init(size: CGSize, controller: ClassController, onFinish: @escaping () -> Void) {
        classController = controller
        shownPhase = controller.phase
        self.onFinish = onFinish
        super.init(size: size)
        backgroundColor = .black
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

    override func didMove(to view: SKView) { layoutFloor() }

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

        headSabum.position = floor.headSabumPosition
        for (groupIndex, kyosanim) in classController.kyosanim.enumerated() {
            kyosanimNodes[kyosanim.id]?.moveHome(to: floor.kyosanimPosition(group: groupIndex))
            for (slot, studentID) in kyosanim.studentIDs.enumerated() {
                studentNodes[studentID]?.moveHome(
                    to: floor.studentPosition(group: groupIndex, slot: slot),
                    sideline: floor.sidelinePosition(group: groupIndex, slot: slot)
                )
            }
        }
        // TODO: Lay out pairs for sparring and bag lines for bag work when the phase changes.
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
            run(.sequence([.wait(forDuration: 1.5), .run { [onFinish] in onFinish() }]))
        }
    }

    private func syncNodes() {
        for student in classController.students {
            studentNodes[student.id]?.update(
                with: student,
                isSelected: classController.selectedStudentID == student.id
            )
        }

        for kyosanim in classController.kyosanim {
            kyosanimNodes[kyosanim.id]?.update(
                with: kyosanim,
                isSelected: classController.selectedTarget.includes(kyosanim.id)
            )
        }
        for (id, node) in studentNodes {
            node.showCountdown(for: classController.disciplineSystem.intent(for: id))
        }

        if classController.phase != shownPhase {
            shownPhase = classController.phase
            floor.showsBags = shownPhase == .bagWork
            showPhaseBanner(shownPhase.displayName)
        }

        if let called = classController.lastCalled, called.id != lastPerformedCommand {
            lastPerformedCommand = called.id
            perform(called)
        }
        // TODO: When a student is addressed directly, call headSabum.step(toward:) and turn
        // the other students to look.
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
