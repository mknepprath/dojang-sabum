import SpriteKit

enum DojangZone: CaseIterable {
    /// Bottom third: line-up, bowing in and out, attention stances.
    case lineup
    /// Middle third: kicks, punches, combinations and poomsae.
    case drill
    /// Top third: kicking bags and a station for each group.
    case bagWork
    /// Full-height strip on the right.
    case sparring

    init(for phase: ClassPhase) {
        switch phase {
        case .warmUp, .coolDown: self = .lineup
        case .stretching, .patterns: self = .drill
        case .bagWork: self = .bagWork
        case .sparring: self = .sparring
        }
    }
}

/// Top-down dojang floor: a charcoal mat split into zones, ringed by blue floor and walls.
///
/// The front of the room is at the top, the doors at the bottom. The main mat is three zones
/// deep, with the sparring zone running its full height on the right. In the main mat each
/// Kyosanim's group is a block of columns, with the Kyosanim standing in front of it.
///
/// Everything but the bags is an axis-aligned sprite on whole points, which keeps edges hard:
/// sprites are not antialiased the way stroked shapes are.
final class DojangFloorNode: SKNode {
    private let markings = SKNode()

    private(set) var floorSize: CGSize = .zero
    private var groupSizes: [Int] = []

    /// Deep enough for the parents' seats.
    private let topWall: CGFloat = 18
    private let bottomWall: CGFloat = 8
    private let blueBorder: CGFloat = 10
    private let sparringWidth: CGFloat = 88
    private let doorWidth: CGFloat = 44
    private let maximumColumnSpacing: CGFloat = 64

    private var lineColor: UIColor { color("FloorLine") }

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
        drawRoom()
        drawParentSeats()
        DojangZone.allCases.forEach(drawMat)
        drawSpots()
        drawBags()
    }

    // MARK: - Zones, in this node's coordinates

    func rect(of zone: DojangZone) -> CGRect {
        let mat = matRect
        let third = (mat.height / 3).rounded(.down)
        let width = mat.width - sparringWidth
        switch zone {
        case .lineup:
            return CGRect(x: mat.minX, y: mat.minY, width: width, height: third)
        case .drill:
            return CGRect(x: mat.minX, y: mat.minY + third, width: width, height: third)
        case .bagWork:
            return CGRect(x: mat.minX, y: mat.minY + third * 2, width: width, height: mat.height - third * 2)
        case .sparring:
            return CGRect(x: mat.maxX - sparringWidth, y: mat.minY, width: sparringWidth, height: mat.height)
        }
    }

    // MARK: - Positions, in this node's coordinates

    /// Facing the class from the zone next to theirs.
    func headSabumPosition(in phase: ClassPhase) -> CGPoint {
        let zone = DojangZone(for: phase)
        let area = rect(of: zone)
        switch zone {
        case .lineup, .drill:
            return CGPoint(x: area.midX.rounded(), y: (area.maxY + 20).rounded())
        case .bagWork:
            return CGPoint(x: area.midX.rounded(), y: (area.minY - 24).rounded())
        case .sparring:
            return CGPoint(x: (area.minX - 52).rounded(), y: area.midY.rounded())
        }
    }

    func kyosanimPosition(group: Int, in phase: ClassPhase) -> CGPoint {
        let zone = DojangZone(for: phase)
        guard zone == .sparring else {
            return CGPoint(x: groupCenterX(group).rounded(), y: rowY(0, in: zone).rounded())
        }
        let middlePair = CGFloat(group * rowCount) + CGFloat(rowCount - 1) / 2
        return CGPoint(x: (rect(of: zone).minX - 14).rounded(), y: pairY(middlePair).rounded())
    }

    /// Rows behind the Kyosanim, or one pair above another for sparring.
    func studentPosition(group: Int, slot: Int, in phase: ClassPhase) -> CGPoint {
        position(group: group, slot: slot, in: DojangZone(for: phase))
    }

    /// Where a Kyosanim stands to deal with a student, clear of the others in the group.
    func besideStudent(group: Int, slot: Int, in phase: ClassPhase) -> CGPoint {
        let student = studentPosition(group: group, slot: slot, in: phase)
        guard DojangZone(for: phase) == .sparring else {
            return CGPoint(x: groupCenterX(group).rounded(), y: student.y)
        }
        let isOnLeft = Formation.column(of: slot) < Formation.columnsPerGroup / 2
        return CGPoint(x: student.x + (isOnLeft ? -26 : 26), y: student.y)
    }

    /// The student's own place in a zone the class is not using, so nobody else stands there.
    func sidelinePosition(group: Int, slot: Int, in phase: ClassPhase) -> CGPoint {
        position(group: group, slot: slot, in: DojangZone(for: phase) == .lineup ? .sparring : .lineup)
    }

    /// In the gap in the bottom wall closest to `x`.
    func doorPosition(nearest x: CGFloat) -> CGPoint {
        let door = doorCenters.min { abs($0 - x) < abs($1 - x) } ?? 0
        return CGPoint(x: door, y: (roomRect.minY + bottomWall).rounded())
    }

    private func position(group: Int, slot: Int, in zone: DojangZone) -> CGPoint {
        let row = Formation.row(of: slot)
        let column = Formation.column(of: slot)
        guard zone == .sparring else {
            return CGPoint(x: columnX(column, group: group).rounded(), y: rowY(row + 1, in: zone).rounded())
        }
        let side: CGFloat = column < Formation.columnsPerGroup / 2 ? -1 : 1
        return CGPoint(
            x: (rect(of: zone).midX + side * 15).rounded(),
            y: pairY(CGFloat(group * rowCount + row)).rounded()
        )
    }

    // MARK: - Geometry

    private var roomRect: CGRect {
        CGRect(x: -floorSize.width / 2, y: -floorSize.height / 2, width: floorSize.width, height: floorSize.height)
    }

    /// Off limits to students, except to cross between the doors and the mat.
    private var blueRect: CGRect {
        CGRect(
            x: roomRect.minX,
            y: roomRect.minY + bottomWall,
            width: roomRect.width,
            height: roomRect.height - bottomWall - topWall
        )
    }

    private var matRect: CGRect { blueRect.insetBy(dx: blueBorder, dy: blueBorder) }

    private var doorCenters: [CGFloat] {
        [-floorSize.width / 4, floorSize.width / 4].map { $0.rounded() }
    }

    private var rowCount: Int { Formation.row(of: max((groupSizes.max() ?? 0) - 1, 0)) + 1 }

    private var groupWidth: CGFloat {
        rect(of: .lineup).width / CGFloat(max(groupSizes.count, 1))
    }

    /// Tighter than an even split, so the gap between groups is wider than within one.
    private var columnSpacing: CGFloat {
        min(groupWidth / CGFloat(Formation.columnsPerGroup) * 0.85, maximumColumnSpacing)
    }

    private func groupCenterX(_ group: Int) -> CGFloat {
        matRect.minX + groupWidth * (CGFloat(group) + 0.5)
    }

    private func columnX(_ column: Int, group: Int) -> CGFloat {
        groupCenterX(group) + (CGFloat(column) - CGFloat(Formation.columnsPerGroup - 1) / 2) * columnSpacing
    }

    /// Row 0 is the Kyosanim's, at the front of the zone; students fill the rest.
    private func rowY(_ row: Int, in zone: DojangZone) -> CGFloat {
        let area = rect(of: zone)
        return area.maxY - area.height / CGFloat(rowCount + 1) * (CGFloat(row) + 0.5)
    }

    /// Sparring pairs run from the front of the room to the back, group by group.
    private func pairY(_ index: CGFloat) -> CGFloat {
        let area = rect(of: .sparring)
        return area.maxY - area.height / CGFloat(max(groupSizes.count * rowCount, 1)) * (index + 0.5)
    }

    // MARK: - Drawing

    private func color(_ name: String) -> UIColor { UIColor(named: name) ?? .magenta }

    private func drawRoom() {
        // Not rounded like the markings, so no gap shows at the edges of an odd-sized frame.
        markings.addChild(SKSpriteNode(color: color("FloorWall"), size: floorSize))
        addRect(blueRect, color: color("FloorBlue"), zPosition: 1)

        // A lit edge along the bottom wall, broken by the doors.
        var x = roomRect.minX
        for door in doorCenters {
            addWall(from: x, to: door - doorWidth / 2)
            let gap = CGRect(x: door - doorWidth / 2, y: roomRect.minY, width: doorWidth, height: bottomWall)
            addRect(gap, color: color("FloorBlue"), zPosition: 1)
            x = door + doorWidth / 2
        }
        addWall(from: x, to: roomRect.maxX)
    }

    private func addWall(from start: CGFloat, to end: CGFloat) {
        let edge = CGRect(x: start, y: roomRect.minY + bottomWall - 2, width: end - start, height: 2)
        addRect(edge, color: lineColor.withAlphaComponent(0.6), zPosition: 2)
    }

    private func drawParentSeats() {
        let seat: CGFloat = 10
        let spacing: CGFloat = 22
        let count = Int((floorSize.width - 2 * blueBorder) / spacing)
        let firstX = -CGFloat(count - 1) / 2 * spacing
        for index in 0..<count {
            let square = CGRect(
                x: firstX + CGFloat(index) * spacing - seat / 2,
                y: blueRect.maxY + (topWall - seat) / 2,
                width: seat,
                height: seat
            )
            addRect(square, color: lineColor.withAlphaComponent(0.45), zPosition: 2)
        }
    }

    /// Charcoal tatami with white stripes inside a white border. Sparring's border is heavier
    /// and tinted red.
    private func drawMat(_ zone: DojangZone) {
        let area = rect(of: zone)
        let isSparring = zone == .sparring
        let border: CGFloat = isSparring ? 3 : 1
        addRect(area, color: isSparring ? color("FloorSparring") : lineColor, zPosition: 2)
        let inside = area.insetBy(dx: border, dy: border)
        addRect(inside, color: color("FloorMat"), zPosition: 3)

        let spacing: CGFloat = 20
        for y in stride(from: inside.minY + spacing, to: inside.maxY - 4, by: spacing) {
            let stripe = CGRect(x: inside.minX, y: y, width: inside.width, height: 1)
            addRect(stripe, color: lineColor.withAlphaComponent(0.18), zPosition: 4)
        }
    }

    /// Marks where each student lines up.
    private func drawSpots() {
        for (group, count) in groupSizes.enumerated() {
            for slot in 0..<count {
                let position = position(group: group, slot: slot, in: .lineup)
                let spot = CGRect(x: position.x - 12, y: position.y - 18, width: 24, height: 2)
                addRect(spot, color: lineColor.withAlphaComponent(0.5), zPosition: 5)
            }
        }
    }

    /// Two round bags at the center top, either side of the middle of the mat.
    private func drawBags() {
        let area = rect(of: .bagWork)
        for side in [CGFloat(-1), 1] {
            let bag = SKShapeNode(circleOfRadius: 9)
            bag.isAntialiased = false
            bag.fillColor = UIColor(red: 0.55, green: 0.35, blue: 0.2, alpha: 1)
            bag.strokeColor = lineColor
            bag.lineWidth = 2
            bag.position = CGPoint(x: (area.midX + side * area.width / 6).rounded(), y: (area.maxY - 16).rounded())
            bag.zPosition = 5
            markings.addChild(bag)
        }
    }

    private func addRect(_ rect: CGRect, color: UIColor, zPosition: CGFloat) {
        let sprite = SKSpriteNode(color: color, size: rect.size)
        sprite.anchorPoint = .zero
        sprite.position = CGPoint(x: rect.minX.rounded(), y: rect.minY.rounded())
        sprite.zPosition = zPosition
        markings.addChild(sprite)
    }
}
