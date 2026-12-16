import SpriteKit

/// Draws the class from above. Holds no rules: it feeds time to `ClassController` and
/// shows whatever state comes back.
final class ClassScene: SKScene {
    private let controller: ClassController
    private let onFinish: () -> Void

    private let floor = DojangFloorNode()
    private let headSabum = HeadSabumNode()
    private var kyosanimNodes: [Kyosanim.ID: KyosanimNode] = [:]
    private var studentNodes: [Student.ID: StudentNode] = [:]

    private var lastUpdateTime: TimeInterval?
    private var lastPerformedCommand: UUID?
    private var hasFinished = false

    init(size: CGSize, controller: ClassController, onFinish: @escaping () -> Void) {
        self.controller = controller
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
        for kyosanim in controller.kyosanim {
            let node = KyosanimNode(kyosanim: kyosanim)
            node.zPosition = 15
            kyosanimNodes[kyosanim.id] = node
            floor.addChild(node)
            for student in controller.students(in: kyosanim) {
                let studentNode = StudentNode(student: student)
                studentNode.zPosition = 10
                studentNodes[student.id] = studentNode
                floor.addChild(studentNode)
            }
        }
    }

    override func didMove(to view: SKView) { layoutFloor() }

    override func didChangeSize(_ oldSize: CGSize) { layoutFloor() }

    private func layoutFloor() {
        guard let view else { return }
        let safeArea = view.safeAreaInsets
        let margin: CGFloat = 8
        let safeHeight = size.height - safeArea.top - safeArea.bottom
        let top = safeArea.top + OverlayLayout.topHeight + margin
        let bottom = safeArea.bottom + OverlayLayout.bottomHeight(in: safeHeight) + margin
        let floorSize = CGSize(width: size.width - margin * 2, height: size.height - top - bottom)
        guard floorSize.width > 0, floorSize.height > 0 else { return }

        floor.position = CGPoint(x: size.width / 2, y: bottom + floorSize.height / 2)
        floor.layout(size: floorSize, groupSizes: controller.kyosanim.map(\.studentIDs.count))

        headSabum.position = floor.headSabumPosition
        for (groupIndex, kyosanim) in controller.kyosanim.enumerated() {
            kyosanimNodes[kyosanim.id]?.moveHome(to: floor.kyosanimPosition(group: groupIndex))
            for (slot, studentID) in kyosanim.studentIDs.enumerated() {
                studentNodes[studentID]?.moveHome(to: floor.studentPosition(group: groupIndex, slot: slot))
            }
        }
        // TODO: Lay out pairs for sparring and bag lines for bag work when the phase changes.
    }

    // MARK: - Frame update

    override func update(_ currentTime: TimeInterval) {
        // The clamp keeps a return from the background from skipping through class.
        let deltaTime = min(currentTime - (lastUpdateTime ?? currentTime), 0.25)
        lastUpdateTime = currentTime
        controller.update(deltaTime: deltaTime)
        syncNodes()

        if controller.state == .finished, !hasFinished {
            hasFinished = true
            run(.sequence([.wait(forDuration: 1.5), .run { [onFinish] in onFinish() }]))
        }
    }

    private func syncNodes() {
        for student in controller.students {
            studentNodes[student.id]?.update(
                with: student,
                isSelected: controller.selectedStudentID == student.id
            )
        }

        for kyosanim in controller.kyosanim {
            let isSelected = controller.selectedTarget == .everyone
                || controller.selectedTarget == .kyosanim(kyosanim.id)
            kyosanimNodes[kyosanim.id]?.update(with: kyosanim, isSelected: isSelected)
        }
        for (id, node) in studentNodes {
            let response = controller.disciplineSystem.response(for: id)
            node.showSignal(response?.stage == .signaled ? response?.action : nil)
        }

        if let called = controller.lastCalled, called.id != lastPerformedCommand {
            lastPerformedCommand = called.id
            perform(called)
        }
        // TODO: When a student is addressed directly, call headSabum.step(toward:) and turn
        // the other students to look.
    }

    private func perform(_ called: ClassController.CalledCommand) {
        headSabum.giveOrder()
        for (id, node) in kyosanimNodes
        where called.command.target == .everyone || called.command.target == .kyosanim(id) {
            node.callCommand()
        }
        for student in controller.students where called.studentIDs.contains(student.id) {
            studentNodes[student.id]?.perform(called.command.kind, syncOffset: student.syncOffset)
        }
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
            controller.selectedStudentID = nil
            controller.selectedTarget = .kyosanim(kyosanim.key)
        } else if let student, distance(student.value, point) <= reach {
            controller.selectedStudentID = student.key
        } else {
            controller.selectedStudentID = nil
            controller.selectedTarget = .everyone
        }
    }

    private func distance(_ node: SKNode, _ point: CGPoint) -> CGFloat {
        hypot(node.position.x - point.x, node.position.y - point.y)
    }
}
