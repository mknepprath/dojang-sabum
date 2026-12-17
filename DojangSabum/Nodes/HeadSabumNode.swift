import SpriteKit

/// The player character, facing the class. The yellow stripe and crown set them apart from
/// the Kyosanim, who wear solid black.
final class HeadSabumNode: SKNode {
    static let bodySize = CGSize(width: 20, height: 28)

    private let figure = SKNode()
    private var home: CGPoint = .zero

    override init() {
        super.init()
        addChild(figure)

        let size = Self.bodySize
        let outline = SKSpriteNode(color: .white, size: CGSize(width: size.width + 2, height: size.height + 2))
        figure.addChild(outline)
        let body = BeltSpriteNode(style: .headSabum, size: size)
        body.zPosition = 1
        figure.addChild(body)
        let head = SKSpriteNode(color: .lightGray, size: CGSize(width: 10, height: 8))
        head.position = CGPoint(x: 0, y: size.height / 2 - 6)
        head.zPosition = 2
        figure.addChild(head)

        let crown = Self.makeCrown()
        crown.position = CGPoint(x: 0, y: size.height / 2 + 3)
        crown.zPosition = 3
        figure.addChild(crown)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A band with three points, its origin at the bottom center.
    private static func makeCrown() -> SKNode {
        let gold = UIColor(red: 1, green: 0.84, blue: 0, alpha: 1)
        let crown = SKNode()
        let blocks = [
            CGRect(x: -7, y: 0, width: 14, height: 4),
            CGRect(x: -7, y: 4, width: 2, height: 3),
            CGRect(x: -1, y: 4, width: 2, height: 4),
            CGRect(x: 5, y: 4, width: 2, height: 3)
        ]
        for block in blocks {
            let sprite = SKSpriteNode(color: gold, size: block.size)
            sprite.anchorPoint = .zero
            sprite.position = block.origin
            crown.addChild(sprite)
        }
        return crown
    }

    func giveOrder() {
        figure.removeAllActions()
        figure.setScale(1)
        figure.run(.sequence([.scale(to: 1.15, duration: 0.08), .scale(to: 1, duration: 0.15)]))
    }

    func moveHome(to position: CGPoint) {
        home = position
        removeAction(forKey: "step")
        self.position = position
    }

    /// Walks to a new spot to face the class, from a door if one is given.
    func walkHome(to position: CGPoint, from door: CGPoint? = nil) {
        home = position
        if let door { self.position = door }
        let walk = SKAction.move(to: position, duration: 0.8)
        walk.timingMode = .easeInEaseOut
        run(walk, withKey: "step")
    }

    /// Steps onto the floor in front of the student at `point`, then returns to their spot.
    func step(toward point: CGPoint) {
        let stepOut = SKAction.move(to: CGPoint(x: point.x, y: point.y + 40), duration: 0.5)
        stepOut.timingMode = .easeInEaseOut
        let stepBack = SKAction.move(to: home, duration: 0.6)
        stepBack.timingMode = .easeInEaseOut
        run(.sequence([stepOut, .wait(forDuration: 1), stepBack]), withKey: "step")
    }
}
