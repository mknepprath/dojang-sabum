import SpriteKit

final class MainMenuScene: SKScene {
    private let onStart: () -> Void
    private let content = SKNode()

    init(size: CGSize, onStart: @escaping () -> Void) {
        self.onStart = onStart
        super.init(size: size)
        backgroundColor = UIColor(named: "FloorMat") ?? .darkGray
        addChild(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didMove(to view: SKView) { layout() }

    override func didChangeSize(_ oldSize: CGSize) { layout() }

    private func layout() {
        content.removeAllChildren()
        content.position = CGPoint(x: size.width / 2, y: size.height / 2)

        let title = SKLabelNode(fontNamed: "Menlo-Bold")
        title.text = "DOJANG SABUM"
        title.fontSize = min(size.width / 10, 48)
        title.position = CGPoint(x: 0, y: 120)
        content.addChild(title)

        let belts = Belt.allCases
        let spacing: CGFloat = 44
        for (index, belt) in belts.enumerated() {
            let student = StudentNode(student: Student(name: "", belt: belt))
            student.position = CGPoint(x: (CGFloat(index) - CGFloat(belts.count - 1) / 2) * spacing, y: 30)
            student.setScale(1.5)
            content.addChild(student)
        }

        let button = SKSpriteNode(color: UIColor(named: "BeltBlack") ?? .black, size: CGSize(width: 200, height: 56))
        button.name = "start"
        button.position = CGPoint(x: 0, y: -70)
        content.addChild(button)

        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.name = "start"
        label.text = "Start class"
        label.fontSize = 20
        label.verticalAlignmentMode = .center
        label.zPosition = 1
        button.addChild(label)

        // TODO: Add belt test, tournament and dojang roster entries as those modes exist.
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first,
              nodes(at: touch.location(in: self)).contains(where: { $0.name == "start" }) else { return }
        onStart()
    }
}
