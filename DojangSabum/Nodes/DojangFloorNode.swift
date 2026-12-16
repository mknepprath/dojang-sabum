import SpriteKit

/// Top-down dojang floor: mat tiles, formation lines and a spot for every student.
///
/// The front of the room is at the top. Each Kyosanim's group is a block of columns, with
/// the Kyosanim standing between the front line and their first row.
final class DojangFloorNode: SKNode {
    private let markings = SKNode()
    private let columnsPerGroup = 2

    private(set) var floorSize: CGSize = .zero
    private var groupSizes: [Int] = []

    private let frontMargin: CGFloat = 34
    private let kyosanimRowHeight: CGFloat = 52
    private let backMargin: CGFloat = 12

    private var matColor: UIColor { UIColor(named: "FloorMat") ?? .brown }
    private var lineColor: UIColor { UIColor(named: "FloorLine") ?? .white }

    override init() {
        super.init()
        addChild(markings)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func layout(size: CGSize, groupSizes: [Int]) {
        floorSize = size
        self.groupSizes = groupSizes
        markings.removeAllChildren()
        drawMats()
        drawFormationLines()
        drawSpots()
        // TODO: Replace the rectangles with a tile map once floor art exists, and add
        // kicking bags along the back wall for bag work.
    }

    // MARK: - Positions, in this node's coordinates

    var headSabumPosition: CGPoint {
        CGPoint(x: 0, y: floorSize.height / 2 - frontMargin / 2 - 2)
    }

    func kyosanimPosition(group: Int) -> CGPoint {
        CGPoint(x: groupCenterX(group), y: frontLineY - kyosanimRowHeight / 2)
    }

    func studentPosition(group: Int, slot: Int) -> CGPoint {
        let column = CGFloat(slot % columnsPerGroup)
        let offset = (column - CGFloat(columnsPerGroup - 1) / 2) * columnSpacing
        return CGPoint(x: groupCenterX(group) + offset, y: rowY(slot / columnsPerGroup))
    }

    // MARK: - Geometry

    private var rowCount: Int {
        let largest = groupSizes.max() ?? 0
        return max((largest + columnsPerGroup - 1) / columnsPerGroup, 1)
    }

    private var groupWidth: CGFloat { floorSize.width / CGFloat(max(groupSizes.count, 1)) }

    private var columnSpacing: CGFloat { min(groupWidth / CGFloat(columnsPerGroup), 64) }

    private var frontLineY: CGFloat { floorSize.height / 2 - frontMargin }

    private var formationTop: CGFloat { frontLineY - kyosanimRowHeight }

    private var rowSpacing: CGFloat {
        (formationTop + floorSize.height / 2 - backMargin) / CGFloat(rowCount)
    }

    private func groupCenterX(_ group: Int) -> CGFloat {
        -floorSize.width / 2 + groupWidth * (CGFloat(group) + 0.5)
    }

    private func rowY(_ row: Int) -> CGFloat {
        formationTop - rowSpacing * (CGFloat(row) + 0.5)
    }

    // MARK: - Drawing

    private func drawMats() {
        let base = SKSpriteNode(color: matColor, size: floorSize)
        base.zPosition = 0
        markings.addChild(base)

        let tile: CGFloat = 40
        let columns = Int((floorSize.width / tile).rounded(.up))
        let rows = Int((floorSize.height / tile).rounded(.up))
        for row in 0..<rows {
            for column in 0..<columns where (row + column).isMultiple(of: 2) {
                let origin = CGPoint(x: CGFloat(column) * tile, y: CGFloat(row) * tile)
                let width = min(tile, floorSize.width - origin.x)
                let height = min(tile, floorSize.height - origin.y)
                let mat = SKSpriteNode(color: .black.withAlphaComponent(0.06), size: CGSize(width: width, height: height))
                mat.anchorPoint = .zero
                mat.position = CGPoint(x: origin.x - floorSize.width / 2, y: origin.y - floorSize.height / 2)
                mat.zPosition = 1
                markings.addChild(mat)
            }
        }
    }

    private func drawFormationLines() {
        addLine(size: CGSize(width: floorSize.width, height: 3), at: CGPoint(x: 0, y: frontLineY), alpha: 0.9)
        for row in 0..<rowCount {
            addLine(size: CGSize(width: floorSize.width, height: 1), at: CGPoint(x: 0, y: rowY(row)), alpha: 0.3)
        }
        let height = frontLineY + floorSize.height / 2
        for group in groupSizes.indices.dropFirst() {
            let x = -floorSize.width / 2 + groupWidth * CGFloat(group)
            addLine(
                size: CGSize(width: 2, height: height),
                at: CGPoint(x: x, y: frontLineY - height / 2),
                alpha: 0.45
            )
        }
    }

    private func drawSpots() {
        for (group, count) in groupSizes.enumerated() {
            for slot in 0..<count {
                let spot = SKSpriteNode(color: lineColor.withAlphaComponent(0.35), size: CGSize(width: 30, height: 4))
                let position = studentPosition(group: group, slot: slot)
                spot.position = CGPoint(x: position.x, y: position.y - 18)
                spot.zPosition = 3
                markings.addChild(spot)
            }
        }
    }

    private func addLine(size: CGSize, at position: CGPoint, alpha: CGFloat) {
        let line = SKSpriteNode(color: lineColor.withAlphaComponent(alpha), size: size)
        line.position = position
        line.zPosition = 2
        markings.addChild(line)
    }
}
