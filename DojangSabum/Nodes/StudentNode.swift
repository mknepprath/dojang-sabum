import SpriteKit

extension Belt {
    var color: UIColor { UIColor(named: "Belt\(displayName)") ?? .magenta }
}

/// A student seen from above. The body is a belt-colored rectangle until sprites exist.
final class StudentNode: SKNode {
    static let bodySize = CGSize(width: 24, height: 30)

    /// Holds everything that animates, so `position` always stays the formation spot.
    private let figure = SKNode()
    private let outline: SKSpriteNode
    private let body: SKSpriteNode
    private let head: SKSpriteNode
    private let beltLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let readyMark: SKSpriteNode
    private let moraleBar: SKSpriteNode
    private let signalLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private var shownBelt: Belt
    private var shownDiscipline: DisciplineAction?

    init(student: Student) {
        let size = Self.bodySize
        shownBelt = student.belt
        outline = SKSpriteNode(color: .black, size: CGSize(width: size.width + 4, height: size.height + 4))
        body = SKSpriteNode(color: student.belt.color, size: size)
        head = SKSpriteNode(color: UIColor(red: 0.25, green: 0.17, blue: 0.12, alpha: 1), size: CGSize(width: 12, height: 10))
        readyMark = SKSpriteNode(color: .systemGreen, size: CGSize(width: 6, height: 6))
        moraleBar = SKSpriteNode(color: .white, size: CGSize(width: size.width, height: 3))
        super.init()

        addChild(figure)
        body.zPosition = 1
        head.position = CGPoint(x: 0, y: size.height / 2 - 7)
        head.zPosition = 2
        figure.addChild(outline)
        figure.addChild(body)
        figure.addChild(head)

        beltLabel.text = student.belt.letter
        beltLabel.fontSize = 12
        beltLabel.verticalAlignmentMode = .center
        beltLabel.position = CGPoint(x: 0, y: -6)
        beltLabel.zPosition = 2
        beltLabel.fontColor = Self.labelColor(for: student.belt)
        figure.addChild(beltLabel)

        readyMark.position = CGPoint(x: size.width / 2 + 2, y: size.height / 2 + 2)
        readyMark.zPosition = 3
        readyMark.isHidden = true
        addChild(readyMark)

        moraleBar.anchorPoint = CGPoint(x: 0, y: 0.5)
        moraleBar.position = CGPoint(x: -size.width / 2, y: -size.height / 2 - 6)
        moraleBar.zPosition = 3
        moraleBar.isHidden = true
        addChild(moraleBar)

        signalLabel.fontSize = 16
        signalLabel.fontColor = .systemOrange
        signalLabel.position = CGPoint(x: 0, y: size.height / 2 + 6)
        signalLabel.zPosition = 4
        signalLabel.isHidden = true
        addChild(signalLabel)

        if student.archetype == .littleKid { figure.setScale(0.78) }
        startIdle(for: student.archetype)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private static func labelColor(for belt: Belt) -> UIColor {
        belt == .white || belt == .yellow ? .black : .white
    }

    func moveHome(to position: CGPoint) {
        self.position = position
    }

    func update(with student: Student, isSelected: Bool) {
        if student.belt != shownBelt {
            shownBelt = student.belt
            body.color = student.belt.color
            beltLabel.text = student.belt.letter
            beltLabel.fontColor = Self.labelColor(for: student.belt)
        }
        outline.color = isSelected ? .systemOrange : .black
        readyMark.isHidden = !student.isReady || student.activeDiscipline != nil
        moraleBar.isHidden = false
        moraleBar.size.width = Self.bodySize.width * student.morale
        moraleBar.color = student.morale < 0.4 ? .systemRed : .white

        if student.activeDiscipline != shownDiscipline {
            shownDiscipline = student.activeDiscipline
            showDiscipline(student.activeDiscipline)
        }
    }

    /// Shows the response a Kyosanim intends, while the player can still step in.
    func showSignal(_ action: DisciplineAction?) {
        signalLabel.isHidden = action == nil
        signalLabel.text = action?.floorSymbol
    }

    /// Starting late by `syncOffset` is what makes a drifting class read as a ripple.
    func perform(_ kind: Command.Kind, syncOffset: TimeInterval) {
        let move: SKAction
        switch kind {
        case .lineUp:
            move = .sequence([.moveBy(x: 0, y: 5, duration: 0.15), .moveBy(x: 0, y: -5, duration: 0.15)])
        case .attention:
            move = .sequence([.scaleX(to: baseScale * 0.8, duration: 0.08), .scaleX(to: baseScale, duration: 0.2)])
        case .bow, .bowOut:
            move = .sequence([
                .scaleY(to: baseScale * 0.65, duration: 0.3),
                .wait(forDuration: 0.3),
                .scaleY(to: baseScale, duration: 0.3)
            ])
        case .jog:
            let stride = SKAction.sequence([.moveBy(x: 0, y: 3, duration: 0.14), .moveBy(x: 0, y: -3, duration: 0.14)])
            move = .repeat(stride, count: 12)
        case .jumpingJacks:
            let jack = SKAction.sequence([
                .scaleX(to: baseScale * 1.35, duration: 0.2),
                .scaleX(to: baseScale, duration: 0.2)
            ])
            move = .repeat(jack, count: 7)
        case .stretch:
            move = .sequence([
                .scaleY(to: baseScale * 1.2, duration: 0.6),
                .wait(forDuration: 2.8),
                .scaleY(to: baseScale, duration: 0.6)
            ])
        case .poomsae:
            // Turn, step and return, to each side.
            let sides = [CGFloat.pi / 2, -CGFloat.pi / 2].map { angle in
                SKAction.sequence([
                    .rotate(toAngle: angle, duration: 0.25),
                    .moveBy(x: angle > 0 ? -6 : 6, y: 0, duration: 0.3),
                    .wait(forDuration: 0.4),
                    .moveBy(x: angle > 0 ? 6 : -6, y: 0, duration: 0.3),
                    .rotate(toAngle: 0, duration: 0.25)
                ])
            }
            move = .sequence(sides)
        case .backKickBag:
            move = .sequence([.rotate(toAngle: .pi, duration: 0.2), .rotate(toAngle: 0, duration: 0.25)])
        case .freeSpar:
            let exchange = SKAction.sequence([.moveBy(x: 5, y: 0, duration: 0.12), .moveBy(x: -5, y: 0, duration: 0.12)])
            move = .repeat(exchange, count: 8)
        }
        resetPose()
        figure.run(.sequence([.wait(forDuration: syncOffset), move]), withKey: "command")
        // TODO: Replace with frame animations, and add wobble frames for low execution quality.
    }

    private lazy var baseScale: CGFloat = figure.yScale

    private func resetPose() {
        figure.removeAction(forKey: "command")
        figure.position = .zero
        figure.zRotation = 0
        figure.setScale(baseScale)
    }

    private func showDiscipline(_ action: DisciplineAction?) {
        resetPose()
        figure.removeAction(forKey: "discipline")
        figure.alpha = 1
        switch action {
        case .pushups:
            let rep = SKAction.sequence([.scaleY(to: baseScale * 0.7, duration: 0.3), .scaleY(to: baseScale, duration: 0.3)])
            figure.run(.repeatForever(rep), withKey: "discipline")
        case .horseStance:
            figure.run(.scaleX(to: baseScale * 1.3, duration: 0.2), withKey: "discipline")
        case .sittingOut:
            figure.alpha = 0.45
        case .redirection, nil:
            break
        }
        // TODO: Move a sitting-out student to the edge of the floor, and show a redirected
        // student counting cadence or holding a bag.
    }

    private func startIdle(for archetype: Student.Archetype?) {
        // TODO: Give every archetype its idle: Class Clown turns to neighbors, Shining Star
        // looks bored, Awkward One checks around.
        guard archetype == .littleKid else { return }
        let wander = SKAction.sequence([
            .moveBy(x: 3, y: 0, duration: 0.6),
            .moveBy(x: -6, y: 0, duration: 1.2),
            .moveBy(x: 3, y: 0, duration: 0.6)
        ])
        head.run(.repeatForever(wander))
    }
}
