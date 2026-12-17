import SpriteKit

/// Top-down dojang floor: a maroon mat, the formation grid and a spot for every student.
///
/// The front of the room is at the top. Each Kyosanim's group is a block of columns, with
/// the Kyosanim standing between the front line and their first row.
///
/// Everything is an axis-aligned sprite on whole points, which keeps edges hard: sprites
/// are not antialiased the way stroked shapes are.
final class DojangFloorNode: SKNode {
    private let markings = SKNode()
    private let bags = SKNode()

    /// Kicking bags stand along the back wall during bag work.
    var showsBags = false {
        didSet { bags.isHidden = !showsBags }
    }

    private(set) var floorSize: CGSize = .zero
    private var groupSizes: [Int] = []

    private let frontMargin: CGFloat = 52
    private let kyosanimRowHeight: CGFloat = 56
    private let backMargin: CGFloat = 12
    private let maximumColumnSpacing: CGFloat = 64
    private let maximumRowSpacing: CGFloat = 96

    private var matColor: UIColor { UIColor(named: "FloorMat") ?? .brown }
    private var lineColor: UIColor { UIColor(named: "FloorLine") ?? .white }

    override init() {
        super.init()
        addChild(markings)
        bags.isHidden = true
        addChild(bags)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func layout(size: CGSize, groupSizes: [Int]) {
        floorSize = size
        self.groupSizes = groupSizes
        markings.removeAllChildren()
        drawMats()
        drawFormationGrid()
        drawSpots()
        drawBags()
    }

    // MARK: - Positions, in this node's coordinates

    /// Below the middle of the front strip, leaving room for the crown.
    var headSabumPosition: CGPoint {
        CGPoint(x: 0, y: (floorSize.height / 2 - frontMargin / 2 - 5).rounded())
    }

    func kyosanimPosition(group: Int) -> CGPoint {
        CGPoint(x: groupCenterX(group).rounded(), y: (frontLineY - kyosanimRowHeight / 2).rounded())
    }

    /// Rows for most of class, pairs closed up for sparring, and a line at the bag for bag work.
    func studentPosition(group: Int, slot: Int, in phase: ClassPhase) -> CGPoint {
        let center = groupCenterX(group)
        let column = columnX(Formation.column(of: slot), group: group)
        let row = rowY(Formation.row(of: slot))
        switch phase {
        case .warmUp, .stretching, .patterns, .coolDown:
            return CGPoint(x: column.rounded(), y: row.rounded())
        case .sparring:
            return CGPoint(x: (center + (column < center ? -1 : 1) * 15).rounded(), y: row.rounded())
        case .bagWork:
            return CGPoint(x: center.rounded(), y: (matRect.minY + 32 + CGFloat(slot) * bagLineSpacing).rounded())
        }
    }

    /// Where a Kyosanim stands to deal with a student, clear of the others in the group.
    func besideStudent(group: Int, slot: Int, in phase: ClassPhase) -> CGPoint {
        let student = studentPosition(group: group, slot: slot, in: phase)
        switch phase {
        case .warmUp, .stretching, .patterns, .coolDown:
            return CGPoint(x: groupCenterX(group).rounded(), y: student.y)
        case .sparring:
            return CGPoint(x: student.x + (student.x < groupCenterX(group) ? -26 : 26), y: student.y)
        case .bagWork:
            return CGPoint(x: student.x + 30, y: student.y)
        }
    }

    /// A place at the back edge of the mat to sit out. Each row sits further from the middle
    /// of its group, so students from one column do not land on each other.
    func sidelinePosition(group: Int, slot: Int) -> CGPoint {
        let column = Formation.column(of: slot)
        let outward: CGFloat = column < Formation.columnsPerGroup / 2 ? -1 : 1
        return CGPoint(
            x: (columnX(column, group: group) + outward * 18 * CGFloat(Formation.row(of: slot))).rounded(),
            y: (matRect.minY + StudentNode.bodySize.height / 2 + 8).rounded()
        )
    }

    // MARK: - Geometry

    private var matRect: CGRect {
        CGRect(x: -floorSize.width / 2, y: -floorSize.height / 2, width: floorSize.width, height: floorSize.height)
    }

    private var rowCount: Int { Formation.row(of: max((groupSizes.max() ?? 0) - 1, 0)) + 1 }

    private var groupWidth: CGFloat { floorSize.width / CGFloat(max(groupSizes.count, 1)) }

    /// Tighter than an even split, so the gap between groups is wider than within one.
    private var columnSpacing: CGFloat {
        min(groupWidth / CGFloat(Formation.columnsPerGroup) * 0.85, maximumColumnSpacing)
    }

    private var frontLineY: CGFloat { matRect.maxY - frontMargin }

    private var formationTop: CGFloat { frontLineY - kyosanimRowHeight }

    private var rowSpacing: CGFloat {
        min((formationTop - matRect.minY - backMargin) / CGFloat(rowCount), maximumRowSpacing)
    }

    /// Close enough for the longest line to end short of the Kyosanim.
    private var bagLineSpacing: CGFloat {
        let gaps = CGFloat(max((groupSizes.max() ?? 1) - 1, 1))
        return min((formationTop - matRect.minY - 32 - 16) / gaps, 48)
    }

    private func groupCenterX(_ group: Int) -> CGFloat {
        matRect.minX + groupWidth * (CGFloat(group) + 0.5)
    }

    private func columnX(_ column: Int, group: Int) -> CGFloat {
        groupCenterX(group) + (CGFloat(column) - CGFloat(Formation.columnsPerGroup - 1) / 2) * columnSpacing
    }

    private func rowY(_ row: Int) -> CGFloat {
        formationTop - rowSpacing * (CGFloat(row) + 0.5)
    }

    // MARK: - Drawing

    private func drawMats() {
        // Not rounded like the markings, so no gap shows at the edges of an odd-sized frame.
        let base = SKSpriteNode(color: matColor, size: floorSize)
        markings.addChild(base)

        let tile: CGFloat = 40
        let columns = Int((floorSize.width / tile).rounded(.up))
        let rows = Int((floorSize.height / tile).rounded(.up))
        for row in 0..<rows {
            for column in 0..<columns where (row + column).isMultiple(of: 2) {
                let mat = CGRect(
                    x: matRect.minX + CGFloat(column) * tile,
                    y: matRect.minY + CGFloat(row) * tile,
                    width: tile,
                    height: tile
                )
                addRect(mat.intersection(matRect), color: .black.withAlphaComponent(0.1), zPosition: 1)
            }
        }
    }

    private func drawFormationGrid() {
        for row in 0..<rowCount {
            addRow(at: rowY(row), thickness: 1, alpha: 0.35)
        }
        for group in groupSizes.indices {
            for column in 0..<Formation.columnsPerGroup {
                addColumn(at: columnX(column, group: group), thickness: 1, alpha: 0.35)
            }
        }
        // Heavier lines separate the groups, and the students from the front of the room.
        for group in groupSizes.indices.dropFirst() {
            addColumn(at: matRect.minX + groupWidth * CGFloat(group), thickness: 2, alpha: 0.6)
        }
        addRow(at: frontLineY, thickness: 3, alpha: 0.9)
    }

    private func drawSpots() {
        for (group, count) in groupSizes.enumerated() {
            for slot in 0..<count {
                let position = studentPosition(group: group, slot: slot, in: .warmUp)
                let spot = CGRect(x: position.x - 12, y: position.y - 20, width: 24, height: 3)
                addRect(spot, color: lineColor.withAlphaComponent(0.5), zPosition: 3)
            }
        }
    }

    /// One bag behind the middle of each group and one between neighboring groups.
    private func drawBags() {
        bags.removeAllChildren()
        let leather = UIColor(red: 0.55, green: 0.35, blue: 0.2, alpha: 1)
        let centers = groupSizes.indices.map(groupCenterX)
            + groupSizes.indices.dropFirst().map { matRect.minX + groupWidth * CGFloat($0) }
        for x in centers {
            let bag = SKSpriteNode(color: .black, size: CGSize(width: 14, height: 10))
            bag.position = CGPoint(x: x.rounded(), y: (matRect.minY + 6).rounded())
            bag.zPosition = 4
            let top = SKSpriteNode(color: leather, size: CGSize(width: 12, height: 8))
            top.zPosition = 1
            bag.addChild(top)
            let strap = SKSpriteNode(color: lineColor, size: CGSize(width: 12, height: 2))
            strap.zPosition = 2
            bag.addChild(strap)
            bags.addChild(bag)
        }
    }

    private func addRow(at y: CGFloat, thickness: CGFloat, alpha: CGFloat) {
        let line = CGRect(x: matRect.minX, y: y, width: floorSize.width, height: thickness)
        addRect(line, color: lineColor.withAlphaComponent(alpha), zPosition: 2)
    }

    /// Runs from the front line to the back wall.
    private func addColumn(at x: CGFloat, thickness: CGFloat, alpha: CGFloat) {
        let line = CGRect(x: x, y: matRect.minY, width: thickness, height: frontLineY - matRect.minY)
        addRect(line, color: lineColor.withAlphaComponent(alpha), zPosition: 2)
    }

    private func addRect(_ rect: CGRect, color: UIColor, zPosition: CGFloat) {
        let sprite = SKSpriteNode(color: color, size: rect.size)
        sprite.anchorPoint = .zero
        sprite.position = CGPoint(x: rect.minX.rounded(), y: rect.minY.rounded())
        sprite.zPosition = zPosition
        markings.addChild(sprite)
    }
}
