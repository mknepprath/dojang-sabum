import SpriteKit

extension Belt {
    var color: UIColor { UIColor(named: "Belt\(displayName)") ?? .magenta }
}

/// A student seen from above. The body is a belt-colored rectangle until sprites exist.
///
/// Each kind of movement has its own layer, so they can overlap without fighting over one
/// position: `position` is the formation spot, or the sideline while sitting out, `drift` is
/// how far off it the student has wandered, `figure` carries out commands and discipline,
/// `sprite` bobs and wobbles, and `gaze` turns the head toward the Head Sabum.
final class StudentNode: SKNode {
    static let bodySize = CGSize(width: 16, height: 20)

    /// Techniques carried out below this quality visibly wobble. Untested starting value.
    private static let steadyQuality = 0.35

    private let drift = SKNode()
    private let figure = SKNode()
    private let sprite = SKNode()
    private let gaze = SKNode()

    private let outline = SKSpriteNode(color: .black, size: .zero)
    private let body: SKSpriteNode
    private let head: SKSpriteNode
    private let beltLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let beltDot: SKSpriteNode
    private let readyMark: SKSpriteNode
    private let moraleBar: SKSpriteNode
    private let countdown = CountdownNode()
    private let heldBag = SKSpriteNode(color: UIColor(red: 0.55, green: 0.35, blue: 0.2, alpha: 1), size: CGSize(width: 6, height: 14))
    private let cadenceLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private let isLittleKid: Bool
    private let baseScale: CGFloat
    /// Which way this student wanders when they lose the beat.
    private let driftOffset: CGVector

    private var shownBelt: Belt
    private var shownDiscipline: DisciplineAction?
    private var isShownOutOfSync = false
    private var home: CGPoint = .zero
    private var sideline: CGPoint = .zero

    init(student: Student) {
        let size = Self.bodySize
        shownBelt = student.belt
        isLittleKid = student.archetype == .littleKid
        baseScale = isLittleKid ? 0.8 : 1
        driftOffset = CGVector(dx: Bool.random() ? 6 : -6, dy: Bool.random() ? 4 : -4)
        body = SKSpriteNode(color: student.belt.color, size: size)
        head = SKSpriteNode(color: UIColor(red: 0.25, green: 0.17, blue: 0.12, alpha: 1), size: CGSize(width: 8, height: 6))
        beltDot = SKSpriteNode(color: student.belt.color, size: CGSize(width: 4, height: 4))
        readyMark = SKSpriteNode(color: .systemGreen, size: CGSize(width: 4, height: 4))
        moraleBar = SKSpriteNode(color: .white, size: CGSize(width: size.width, height: 2))
        super.init()

        addChild(drift)
        drift.addChild(figure)
        figure.setScale(baseScale)
        figure.addChild(sprite)

        body.zPosition = 1
        head.position = CGPoint(x: 0, y: size.height / 2 - 4)
        head.zPosition = 2
        sprite.addChild(outline)
        sprite.addChild(body)
        gaze.addChild(head)
        sprite.addChild(gaze)
        showSelection(false)

        beltLabel.text = student.belt.letter
        beltLabel.fontSize = 9
        beltLabel.verticalAlignmentMode = .center
        beltLabel.position = CGPoint(x: 0, y: -4)
        beltLabel.zPosition = 2
        beltLabel.fontColor = Self.labelColor(for: student.belt)
        sprite.addChild(beltLabel)

        // Outlined so a red belt's dot shows against the mat.
        let dotOutline = SKSpriteNode(color: .black, size: CGSize(width: 6, height: 6))
        dotOutline.position = CGPoint(x: 0, y: size.height / 2 + 6)
        sprite.addChild(dotOutline)
        beltDot.zPosition = 1
        dotOutline.addChild(beltDot)

        readyMark.position = CGPoint(x: size.width / 2 + 4, y: size.height / 2)
        readyMark.zPosition = 3
        readyMark.isHidden = true
        drift.addChild(readyMark)

        moraleBar.anchorPoint = CGPoint(x: 0, y: 0.5)
        moraleBar.position = CGPoint(x: -size.width / 2, y: -size.height / 2 - 5)
        moraleBar.zPosition = 3
        moraleBar.isHidden = true
        drift.addChild(moraleBar)

        countdown.position = CGPoint(x: 0, y: size.height / 2 + 20)
        countdown.zPosition = 4
        countdown.isHidden = true
        drift.addChild(countdown)

        heldBag.position = CGPoint(x: size.width / 2 + 5, y: 0)
        heldBag.zPosition = 3
        heldBag.isHidden = true
        figure.addChild(heldBag)

        cadenceLabel.fontSize = 10
        cadenceLabel.position = CGPoint(x: 0, y: size.height / 2 + 12)
        cadenceLabel.zPosition = 4
        cadenceLabel.isHidden = true
        drift.addChild(cadenceLabel)

        idle(for: student.archetype)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private static func labelColor(for belt: Belt) -> UIColor {
        belt == .white || belt == .yellow ? .black : .white
    }

    /// `sideline` is where this student goes when told to sit out.
    func moveHome(to home: CGPoint, sideline: CGPoint) {
        self.home = home
        self.sideline = sideline
        removeAction(forKey: "station")
        position = shownDiscipline == .sittingOut ? sideline : home
    }

    /// Walks to a new formation spot, or goes there once done sitting out.
    func walkHome(to home: CGPoint) {
        self.home = home
        if shownDiscipline != .sittingOut { walk(to: home) }
    }

    private func walk(to destination: CGPoint, after delay: TimeInterval = 0) {
        let walk = SKAction.move(to: destination, duration: 0.8)
        walk.timingMode = .easeInEaseOut
        run(.sequence([.wait(forDuration: delay), walk]), withKey: "station")
    }

    // MARK: - Following the model

    func update(with student: Student, isSelected: Bool) {
        if student.belt != shownBelt {
            shownBelt = student.belt
            body.color = student.belt.color
            beltDot.color = student.belt.color
            beltLabel.text = student.belt.letter
            beltLabel.fontColor = Self.labelColor(for: student.belt)
        }
        showSelection(isSelected)
        readyMark.isHidden = !student.isReady || student.activeDiscipline != nil
        moraleBar.isHidden = false
        moraleBar.size.width = Self.bodySize.width * student.morale
        moraleBar.color = student.morale < 0.4 ? .systemRed : .white

        if student.isOutOfSync != isShownOutOfSync {
            isShownOutOfSync = student.isOutOfSync
            if isShownOutOfSync { outOfSync() } else { syncBack() }
        }
        if student.activeDiscipline != shownDiscipline {
            shownDiscipline = student.activeDiscipline
            if let action = student.activeDiscipline { beDisciplined(action) } else { endDiscipline() }
        }
    }

    /// Shows the response a Kyosanim intends and the time left to step in. Hidden at every
    /// other stage, since only a signaled response can be overridden.
    func showCountdown(for intent: DisciplineIntent?) {
        guard let intent, intent.stage == .signaled else {
            countdown.isHidden = true
            return
        }
        countdown.isHidden = false
        countdown.show(
            remaining: intent.countdown / DisciplineIntent.interventionWindow,
            symbol: intent.action.floorSymbol
        )
    }

    private func showSelection(_ isSelected: Bool) {
        let border: CGFloat = isSelected ? 3 : 1
        outline.color = isSelected ? .systemOrange : .black
        outline.size = CGSize(width: Self.bodySize.width + border * 2, height: Self.bodySize.height + border * 2)
    }

    // MARK: - Animations

    /// Turns the head toward `point`, in the floor's coordinates, for a moment.
    func look(toward point: CGPoint) {
        let angle = atan2(point.y - position.y, point.x - position.x)
        gaze.run(.sequence([
            .move(to: CGPoint(x: cos(angle) * 4, y: sin(angle) * 4), duration: 0.15),
            .wait(forDuration: 1.3),
            .move(to: .zero, duration: 0.2)
        ]), withKey: "look")
    }

    private func idle(for archetype: Student.Archetype?) {
        let bob = SKAction.sequence([
            .moveTo(y: 1.5, duration: 0.5),
            .moveTo(y: 0, duration: 0.5)
        ])
        // A random start keeps the class from bobbing as one.
        sprite.run(.sequence([.wait(forDuration: .random(in: 0...1)), .repeatForever(bob)]))

        if let habit = habit(of: archetype) { head.run(.repeatForever(habit)) }
    }

    /// What the head does while waiting, so archetypes can be told apart at rest. The
    /// Teacher's Pet and students without an archetype look straight ahead.
    private func habit(of archetype: Student.Archetype?) -> SKAction? {
        switch archetype {
        case .littleKid:
            return .sequence([
                .moveTo(x: 2, duration: 0.6),
                .moveTo(x: -2, duration: 1.2),
                .moveTo(x: 0, duration: 0.6)
            ])
        case .classClown:
            // Turns to one neighbor, then the other, for long enough to chat.
            let turns = [CGFloat(1), -1].map { side in
                SKAction.sequence([
                    .group([.moveTo(x: side * 4, duration: 0.15), .rotate(toAngle: -side * .pi / 4, duration: 0.15)]),
                    .wait(forDuration: 0.9),
                    .group([.moveTo(x: 0, duration: 0.15), .rotate(toAngle: 0, duration: 0.15)]),
                    .wait(forDuration: 0.7)
                ])
            }
            return .sequence(turns)
        case .shiningStar:
            // Lets the head loll back, holds it there, and slowly comes to.
            let restY = Self.bodySize.height / 2 - 4
            return .sequence([
                .wait(forDuration: 1.5),
                .group([.moveTo(y: restY - 3, duration: 1), .rotate(toAngle: .pi / 10, duration: 1)]),
                .wait(forDuration: 2),
                .group([.moveTo(y: restY, duration: 0.6), .rotate(toAngle: 0, duration: 0.6)])
            ])
        case .awkward:
            // Quick glances to see what everyone else is doing.
            return .sequence([
                .moveTo(x: -3, duration: 0.08),
                .wait(forDuration: 0.3),
                .moveTo(x: 3, duration: 0.12),
                .wait(forDuration: 0.3),
                .moveTo(x: 0, duration: 0.08),
                .wait(forDuration: 1.2)
            ])
        case .teachersPet, nil:
            return nil
        }
    }

    /// Lunges toward the front and back, then goes on to whatever `kind` adds. Starting
    /// late by `syncOffset` is what makes a drifting class read as a ripple. `quality` is
    /// 0...1; a poorly carried out technique wobbles.
    func executeCommand(_ kind: Command.Kind, syncOffset: TimeInterval, quality: Double) {
        resetPose()
        let out = SKAction.moveTo(y: 8, duration: 0.08)
        out.timingMode = .easeOut
        let back = SKAction.moveTo(y: 0, duration: 0.14)
        back.timingMode = .easeIn
        var steps = [SKAction.wait(forDuration: syncOffset), out, back]
        if let followThrough = followThrough(for: kind) { steps.append(followThrough) }
        figure.run(.sequence(steps), withKey: "pose")
        if kind.isTechnique, quality < Self.steadyQuality {
            wobble(severity: 1 - quality / Self.steadyQuality, after: syncOffset)
        }
    }

    /// Sways from side to side, less each time. Runs on `sprite` to leave the pose alone.
    private func wobble(severity: Double, after delay: TimeInterval) {
        let angle = CGFloat(0.12 + 0.2 * severity)
        let sways = [angle, -angle, angle * 0.7, -angle * 0.7, angle * 0.4, 0].map {
            SKAction.rotate(toAngle: $0, duration: 0.14)
        }
        sprite.run(.sequence([.wait(forDuration: delay)] + sways), withKey: "wobble")
    }

    /// What sets one command apart from another after the lunge.
    private func followThrough(for kind: Command.Kind) -> SKAction? {
        switch kind {
        case .lineUp:
            return nil
        case .attention:
            return .sequence([.scaleX(to: baseScale * 0.8, duration: 0.08), .scaleX(to: baseScale, duration: 0.2)])
        case .bow, .bowOut:
            return .sequence([
                .scaleY(to: baseScale * 0.65, duration: 0.3),
                .wait(forDuration: 0.3),
                .scaleY(to: baseScale, duration: 0.3)
            ])
        case .jog:
            let stride = SKAction.sequence([.moveBy(x: 0, y: 3, duration: 0.14), .moveBy(x: 0, y: -3, duration: 0.14)])
            return .repeat(stride, count: 12)
        case .jumpingJacks:
            let jack = SKAction.sequence([
                .scaleX(to: baseScale * 1.35, duration: 0.2),
                .scaleX(to: baseScale, duration: 0.2)
            ])
            return .repeat(jack, count: 7)
        case .stretch:
            return .sequence([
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
            return .sequence(sides)
        case .backKickBag:
            return .sequence([.rotate(toAngle: .pi, duration: 0.2), .rotate(toAngle: 0, duration: 0.25)])
        case .freeSpar:
            let exchange = SKAction.sequence([.moveBy(x: 5, y: 0, duration: 0.12), .moveBy(x: -5, y: 0, duration: 0.12)])
            return .repeat(exchange, count: 8)
        }
    }

    /// Shakes, then holds the pose of `action` until `endDiscipline`.
    private func beDisciplined(_ action: DisciplineAction) {
        endDiscipline()
        let shake = SKAction.sequence([
            .moveTo(x: -4, duration: 0.05),
            .moveTo(x: 4, duration: 0.08),
            .moveTo(x: 0, duration: 0.05)
        ])
        var steps = [SKAction.repeat(shake, count: 3)]
        switch action {
        case .pushups:
            let rep = SKAction.sequence([.scaleY(to: baseScale * 0.7, duration: 0.3), .scaleY(to: baseScale, duration: 0.3)])
            steps.append(.repeatForever(rep))
        case .horseStance:
            steps.append(.scaleX(to: baseScale * 1.3, duration: 0.2))
        case .sittingOut:
            steps.append(.fadeAlpha(to: 0.45, duration: 0.2))
            walk(to: sideline, after: 0.55)
        case .redirection:
            if isLittleKid { countCadence() } else { holdBag() }
        }
        figure.run(.sequence(steps), withKey: "pose")
    }

    private func endDiscipline() {
        resetPose()
        cadenceLabel.removeAllActions()
        cadenceLabel.isHidden = true
        heldBag.removeAllActions()
        heldBag.isHidden = true
        if position != home { walk(to: home) }
    }

    private func countCadence() {
        let counts = ["1", "2", "3", "4"].flatMap { count in
            [
                SKAction.run { [weak cadenceLabel] in cadenceLabel?.text = count },
                .scale(to: 1.3, duration: 0.1),
                .scale(to: 1, duration: 0.4)
            ]
        }
        cadenceLabel.isHidden = false
        cadenceLabel.run(.repeatForever(.sequence(counts)))
    }

    /// Braces a kicking bag, which gives a little with each kick.
    private func holdBag() {
        heldBag.isHidden = false
        heldBag.position.x = Self.bodySize.width / 2 + 5
        heldBag.run(.repeatForever(.sequence([
            .moveBy(x: -2, y: 0, duration: 0.06),
            .moveBy(x: 2, y: 0, duration: 0.2),
            .wait(forDuration: 0.7)
        ])))
    }

    /// Wanders slightly off the formation spot and stays there until `syncBack`.
    private func outOfSync() {
        let wander = SKAction.move(to: CGPoint(x: driftOffset.dx, y: driftOffset.dy), duration: 1.2)
        wander.timingMode = .easeInEaseOut
        drift.run(wander, withKey: "sync")
    }

    private func syncBack() {
        let snap = SKAction.move(to: .zero, duration: 0.08)
        snap.timingMode = .easeOut
        drift.run(snap, withKey: "sync")
    }

    private func resetPose() {
        figure.removeAction(forKey: "pose")
        sprite.removeAction(forKey: "wobble")
        sprite.zRotation = 0
        figure.position = .zero
        figure.zRotation = 0
        figure.alpha = 1
        figure.setScale(baseScale)
    }
}

/// A small clock face that empties as the time to step in runs out, around the letter of
/// the response it is counting down to.
private final class CountdownNode: SKNode {
    private let radius: CGFloat = 8
    private let wedge = SKShapeNode()
    private let label = SKLabelNode(fontNamed: "Menlo-Bold")
    private var shownRemaining: Double?

    override init() {
        super.init()
        let face = SKShapeNode(circleOfRadius: radius)
        face.isAntialiased = false
        face.fillColor = UIColor(white: 0.1, alpha: 1)
        face.strokeColor = .white
        face.lineWidth = 1
        addChild(face)

        wedge.isAntialiased = false
        wedge.fillColor = .systemOrange
        wedge.strokeColor = .clear
        wedge.zPosition = 1
        addChild(wedge)

        label.fontSize = 10
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.zPosition = 2
        addChild(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// `remaining` runs from 1 down to 0.
    func show(remaining: Double, symbol: String) {
        label.text = symbol
        // The model ticks slower than the screen, so most frames have nothing new to draw.
        guard remaining != shownRemaining else { return }
        shownRemaining = remaining

        let top = CGFloat.pi / 2
        let path = CGMutablePath()
        path.move(to: .zero)
        path.addArc(
            center: .zero,
            radius: radius - 1,
            startAngle: top,
            endAngle: top + 2 * .pi * min(max(remaining, 0), 1),
            clockwise: false
        )
        path.closeSubpath()
        wedge.path = path
    }
}
