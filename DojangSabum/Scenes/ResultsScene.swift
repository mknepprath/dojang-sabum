import SpriteKit

/// End-of-class report: one to three stars and the three measures behind them.
final class ResultsScene: SKScene {
    private let report: ClassReport
    private let onDone: () -> Void
    private let content = SKNode()

    init(size: CGSize, report: ClassReport, onDone: @escaping () -> Void) {
        self.report = report
        self.onDone = onDone
        super.init(size: size)
        backgroundColor = UIColor(named: "FloorBlue") ?? .darkGray
        addChild(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didMove(to view: SKView) { layout() }

    override func didChangeSize(_ oldSize: CGSize) { layout() }

    private func layout() {
        content.removeAllChildren()
        content.position = CGPoint(x: size.width / 2, y: size.height / 2)
        let width = min(size.width - 64, 360)

        addLabel("Class report", fontSize: 28, at: CGPoint(x: 0, y: 180))
        addLabel(
            String(repeating: "★", count: report.stars) + String(repeating: "☆", count: 3 - report.stars),
            fontSize: 44,
            at: CGPoint(x: 0, y: 115)
        )

        let measures = [
            ("Student improvement", report.improvement),
            ("Class discipline", report.discipline),
            ("Time management", report.timeManagement)
        ]
        for (index, measure) in measures.enumerated() {
            addMeasure(measure.0, value: measure.1, width: width, y: 50 - CGFloat(index) * 60)
        }

        if let moment = report.costliestMoment {
            addLabel("Biggest morale drop", fontSize: 12, at: CGPoint(x: 0, y: -122))
            let label = addLabel(
                "\(moment.classTime.clockText)  \(moment.description)",
                fontSize: 14,
                at: CGPoint(x: 0, y: -142)
            )
            if label.frame.width > width { label.setScale(width / label.frame.width) }
        }

        addLabel("Tap to continue", fontSize: 16, at: CGPoint(x: 0, y: -190))
    }

    private func addMeasure(_ title: String, value: Double, width: CGFloat, y: CGFloat) {
        let name = addLabel(title, fontSize: 15, at: CGPoint(x: -width / 2, y: y))
        name.horizontalAlignmentMode = .left
        let percent = addLabel("\(Int((value * 100).rounded()))%", fontSize: 15, at: CGPoint(x: width / 2, y: y))
        percent.horizontalAlignmentMode = .right

        let track = SKSpriteNode(color: .black.withAlphaComponent(0.3), size: CGSize(width: width, height: 10))
        track.position = CGPoint(x: 0, y: y - 20)
        content.addChild(track)

        let fill = SKSpriteNode(color: .white, size: CGSize(width: width * value, height: 10))
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        fill.position = CGPoint(x: -width / 2, y: y - 20)
        fill.zPosition = 1
        content.addChild(fill)
    }

    @discardableResult
    private func addLabel(_ text: String, fontSize: CGFloat, at position: CGPoint) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = fontSize
        label.verticalAlignmentMode = .center
        label.position = position
        content.addChild(label)
        return label
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        onDone()
    }
}
