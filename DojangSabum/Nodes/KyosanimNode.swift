import SpriteKit

/// A black belt assistant. Each personality gets its own silhouette so they read apart
/// from each other without a label.
final class KyosanimNode: SKNode {
    private let figure = SKNode()
    private let selection: SKSpriteNode
    private let callMark = SKLabelNode(fontNamed: "Menlo-Bold")
    private let black = UIColor(named: "BeltBlack") ?? .black

    init(kyosanim: Kyosanim) {
        let size = CGSize(width: 28, height: 34)
        selection = SKSpriteNode(color: .systemOrange, size: CGSize(width: size.width + 10, height: size.height + 10))
        super.init()

        selection.isHidden = true
        addChild(selection)
        figure.zPosition = 1
        addChild(figure)

        let outline = SKSpriteNode(color: .white, size: CGSize(width: size.width + 3, height: size.height + 3))
        figure.addChild(outline)
        let body = SKSpriteNode(color: black, size: size)
        body.zPosition = 1
        figure.addChild(body)
        let head = SKSpriteNode(color: UIColor(red: 0.85, green: 0.68, blue: 0.52, alpha: 1), size: CGSize(width: 13, height: 11))
        head.position = CGPoint(x: 0, y: size.height / 2 - 8)
        head.zPosition = 3
        figure.addChild(head)

        callMark.text = "!"
        callMark.fontSize = 20
        callMark.position = CGPoint(x: size.width / 2 + 8, y: 4)
        callMark.zPosition = 4
        callMark.alpha = 0
        addChild(callMark)

        addPosture(for: kyosanim.personality)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func addPosture(for personality: Kyosanim.Personality) {
        switch personality {
        case .strict:
            // Folded arms.
            let arms = SKSpriteNode(color: .lightGray, size: CGSize(width: 36, height: 7))
            arms.position = CGPoint(x: 0, y: -2)
            arms.zPosition = 2
            figure.addChild(arms)
        case .encouraging:
            // Crouched.
            figure.yScale = 0.78
        case .byTheBook:
            let clipboard = SKSpriteNode(color: UIColor(red: 0.9, green: 0.82, blue: 0.6, alpha: 1), size: CGSize(width: 11, height: 14))
            clipboard.position = CGPoint(x: 9, y: -6)
            clipboard.zPosition = 2
            figure.addChild(clipboard)
        case .competitor:
            let pace = SKAction.sequence([
                .moveBy(x: 10, y: 0, duration: 0.7),
                .moveBy(x: -20, y: 0, duration: 1.4),
                .moveBy(x: 10, y: 0, duration: 0.7)
            ])
            figure.run(.repeatForever(pace))
        }
    }

    func moveHome(to position: CGPoint) {
        self.position = position
    }

    func update(with kyosanim: Kyosanim, isSelected: Bool) {
        selection.isHidden = !isSelected
        // TODO: Walk to the student while signaling or disciplining, and slump as
        // authority falls.
    }

    func callCommand() {
        callMark.removeAllActions()
        callMark.run(.sequence([.fadeIn(withDuration: 0.05), .wait(forDuration: 0.8), .fadeOut(withDuration: 0.3)]))
    }
}
