/// How a group stands: rows of two, filled from the front.
enum Formation {
    static let columnsPerGroup = 2

    static func row(of slot: Int) -> Int { slot / columnsPerGroup }
    static func column(of slot: Int) -> Int { slot % columnsPerGroup }

    /// Slots beside, in front of and behind `slot`.
    static func neighbors(of slot: Int, count: Int) -> [Int] {
        (0..<count).filter { other in
            abs(row(of: other) - row(of: slot)) + abs(column(of: other) - column(of: slot)) == 1
        }
    }
}
