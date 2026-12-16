import SpriteKit

/// The player character, standing at the front of the room.
final class HeadSabumNode: SKNode {
    private let figure = SKNode()

    override init() {
        super.init()
        addChild(figure)

        let size = CGSize(width: 40, height: 26)
        let trim = SKSpriteNode(color: .systemYellow, size: CGSize(width: size.width + 4, height: size.height + 4))
        figure.addChild(trim)
        let body = SKSpriteNode(color: UIColor(named: "BeltBlack") ?? .black, size: size)
        body.zPosition = 1
        figure.addChild(body)
        let head = SKSpriteNode(color: .lightGray, size: CGSize(width: 14, height: 12))
        head.zPosition = 2
        figure.addChild(head)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func giveOrder() {
        figure.removeAllActions()
        figure.setScale(1)
        figure.run(.sequence([.scale(to: 1.15, duration: 0.08), .scale(to: 1, duration: 0.15)]))
    }

    func step(toward point: CGPoint) {
        // TODO: Step onto the floor beside the student being addressed, then return to the
        // front, so direct address looks like the exception it is.
    }
}
