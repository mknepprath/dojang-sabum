import SpriteKit

/// A black belt assistant. Each personality gets its own silhouette so they read apart
/// from each other without a label.
final class KyosanimNode: SKNode {
    static let bodySize = CGSize(width: 18, height: 24)

    private enum Status {
        case idle, signaling, disciplining

        init(_ action: Kyosanim.Action) {
            switch action {
            case .observing, .calling: self = .idle
            case .signaling: self = .signaling
            case .disciplining: self = .disciplining
            }
        }
    }

    /// Everything, so the indicators follow a Kyosanim who paces.
    private let figure = SKNode()
    /// The body alone, so a crouch does not squash the indicators.
    private let posture = SKNode()
    private let selection: SKSpriteNode
    private let indicator = SKShapeNode(circleOfRadius: 4)
    private let authorityBar: SKSpriteNode
    private let callMark = SKLabelNode(fontNamed: "Menlo-Bold")

    private var shownStatus = Status.idle
    private var station: CGPoint = .zero

    init(kyosanim: Kyosanim) {
        let size = Self.bodySize
        selection = SKSpriteNode(color: .systemOrange, size: CGSize(width: size.width + 8, height: size.height + 8))
        authorityBar = SKSpriteNode(color: .white, size: CGSize(width: size.width, height: 2))
        super.init()

        addChild(figure)
        selection.isHidden = true
        figure.addChild(selection)
        posture.zPosition = 1
        figure.addChild(posture)

        let outline = SKSpriteNode(color: .lightGray, size: CGSize(width: size.width + 2, height: size.height + 2))
        posture.addChild(outline)
        let body = SKSpriteNode(color: UIColor(named: "BeltBlack") ?? .black, size: size)
        body.zPosition = 1
        posture.addChild(body)
        let belt = SKSpriteNode(color: .white, size: CGSize(width: size.width, height: 3))
        belt.position = CGPoint(x: 0, y: -4)
        belt.zPosition = 2
        posture.addChild(belt)
        let head = SKSpriteNode(color: UIColor(red: 0.85, green: 0.68, blue: 0.52, alpha: 1), size: CGSize(width: 10, height: 8))
        head.position = CGPoint(x: 0, y: size.height / 2 - 6)
        head.zPosition = 3
        posture.addChild(head)

        indicator.isAntialiased = false
        indicator.strokeColor = .black
        indicator.lineWidth = 1
        indicator.position = CGPoint(x: 0, y: size.height / 2 + 8)
        indicator.zPosition = 5
        indicator.isHidden = true
        figure.addChild(indicator)

        let barTrack = SKSpriteNode(color: .black.withAlphaComponent(0.6), size: CGSize(width: size.width + 2, height: 4))
        barTrack.position = CGPoint(x: 0, y: -size.height / 2 - 7)
        barTrack.zPosition = 4
        figure.addChild(barTrack)
        authorityBar.anchorPoint = CGPoint(x: 0, y: 0.5)
        authorityBar.position = CGPoint(x: -size.width / 2, y: barTrack.position.y)
        authorityBar.zPosition = 5
        figure.addChild(authorityBar)

        callMark.text = "!"
        callMark.fontSize = 16
        callMark.position = CGPoint(x: size.width / 2 + 8, y: 2)
        callMark.zPosition = 5
        callMark.alpha = 0
        figure.addChild(callMark)

        addPosture(for: kyosanim.personality)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func addPosture(for personality: Kyosanim.Personality) {
        switch personality {
        case .strict:
            // Folded arms.
            let arms = SKSpriteNode(color: .lightGray, size: CGSize(width: 24, height: 4))
            arms.position = CGPoint(x: 0, y: 1)
            arms.zPosition = 2
            posture.addChild(arms)
        case .encouraging:
            // Crouched.
            posture.yScale = 0.8
        case .byTheBook:
            let clipboard = SKSpriteNode(color: UIColor(red: 0.9, green: 0.82, blue: 0.6, alpha: 1), size: CGSize(width: 8, height: 10))
            clipboard.position = CGPoint(x: 7, y: -4)
            clipboard.zPosition = 4
            posture.addChild(clipboard)
        case .competitor:
            let pace = SKAction.sequence([
                .moveBy(x: 8, y: 0, duration: 0.7),
                .moveBy(x: -16, y: 0, duration: 1.4),
                .moveBy(x: 8, y: 0, duration: 0.7)
            ])
            figure.run(.repeatForever(pace))
        }
    }

    func moveHome(to position: CGPoint) {
        station = position
        removeAction(forKey: "station")
        self.position = position
    }

    /// `station` is where this Kyosanim should be standing; they walk there if it changes.
    func update(with kyosanim: Kyosanim, isSelected: Bool, station: CGPoint) {
        selection.isHidden = !isSelected
        authorityBar.size.width = Self.bodySize.width * kyosanim.authority
        authorityBar.color = kyosanim.authority < 0.4 ? .systemRed : .white

        let status = Status(kyosanim.action)
        if status != shownStatus {
            shownStatus = status
            show(status)
        }
        if station != self.station {
            self.station = station
            let walk = SKAction.move(to: station, duration: 0.6)
            walk.timingMode = .easeInEaseOut
            run(walk, withKey: "station")
        }
    }

    private func show(_ status: Status) {
        indicator.removeAllActions()
        indicator.setScale(1)
        indicator.isHidden = status == .idle
        switch status {
        case .idle:
            break
        case .signaling:
            indicator.fillColor = .systemYellow
            indicator.run(.repeatForever(.sequence([
                .scale(to: 1.5, duration: 0.3),
                .scale(to: 1, duration: 0.3)
            ])))
        case .disciplining:
            indicator.fillColor = .systemRed
        }
    }

    func callCommand() {
        callMark.removeAllActions()
        callMark.run(.sequence([.fadeIn(withDuration: 0.05), .wait(forDuration: 0.8), .fadeOut(withDuration: 0.3)]))
    }
}
