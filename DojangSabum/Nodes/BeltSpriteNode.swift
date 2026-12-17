import SpriteKit

/// Every uniform on the floor, students and instructors alike.
enum BeltStyle: String, CaseIterable {
    case white, yellow, green, blue, red, poom, black, headSabum

    init(_ belt: Belt) {
        switch belt {
        case .white: self = .white
        case .yellow: self = .yellow
        case .green: self = .green
        case .blue: self = .blue
        case .red: self = .red
        case .poom: self = .poom
        }
    }

    /// The color that identifies the style: the stripe, the lower half of a poom, or the
    /// whole of a black belt.
    var color: UIColor {
        UIColor(named: "Belt" + rawValue.prefix(1).uppercased() + rawValue.dropFirst()) ?? .magenta
    }
}

/// A placeholder body made of color blocks, seen from above.
final class BeltSpriteNode: SKNode {
    private let size: CGSize

    var style: BeltStyle {
        didSet { if style != oldValue { draw() } }
    }

    init(style: BeltStyle, size: CGSize) {
        self.style = style
        self.size = size
        super.init()
        draw()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func draw() {
        removeAllChildren()
        switch style {
        case .white:
            addBlock(BeltStyle.white.color, height: size.height)
        case .yellow, .green, .blue, .red:
            addBlock(BeltStyle.white.color, height: size.height)
            addStripe(style.color)
        case .poom:
            addBlock(BeltStyle.black.color, height: size.height / 2, y: size.height / 4)
            addBlock(style.color, height: size.height / 2, y: -size.height / 4)
        case .black:
            addBlock(style.color, height: size.height)
        case .headSabum:
            addBlock(BeltStyle.black.color, height: size.height)
            addStripe(style.color)
        }
    }

    private func addStripe(_ color: UIColor) {
        addBlock(color, height: 4, zPosition: 0.1)
    }

    /// The small z step keeps a stripe above the gi and below whatever the owner draws on top.
    private func addBlock(_ color: UIColor, height: CGFloat, y: CGFloat = 0, zPosition: CGFloat = 0) {
        let block = SKSpriteNode(color: color, size: CGSize(width: size.width, height: height))
        block.position.y = y
        block.zPosition = zPosition
        addChild(block)
    }
}
