import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// Fix, propagate, repair: the orders and the dive (specification §8.4).
@Suite struct FixPropagateRepairTests {
    /// One row of a hand-built model: its entries as (column, coefficient) and its two sides.
    private typealias Row = (entries: [(column: Int, value: Double)], lower: Double, upper: Double)

    /// A minimization problem with the given rows, costs and column bounds.
    private static func model(
        rows: [Row], cost: [Double], lower: [Double], upper: [Double], integer: [Int32]
    ) -> CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for entry in row.entries { triplets.append((i, entry.column, entry.value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: cost.count, triplets),
            c: cost, xl: lower, xu: upper,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integer)
    }

    @Test func preferredDirectionsFollowTheTable() {
        // Columns 0 and 1 stand in x0 − x1 ≤ 0: raising x0 or lowering x1 can violate it, so
        // x0 has one up-lock and x1 one down-lock. Columns 2 and 3 have costs 2 and −2.
        // Columns 4 and 5 have the bounds [−1, 5] and [−5, 1]. Column 6 stands alone in an
        // equality row: one lock each way.
        let lp = Self.model(
            rows: [
                (entries: [(0, 1), (1, -1)], lower: -.infinity, upper: 0),
                (entries: [(6, 1)], lower: 1, upper: 1),
            ],
            cost: [0, 0, 2, -2, 0, 0, 0],
            lower: [0, 0, 0, 0, -1, -5, 0],
            upper: [1, 1, 1, 1, 5, 1, 1],
            integer: [0, 1, 2, 3, 4, 5, 6])
        let heuristic = FixPropagateRepair(lp: lp)

        // Locks: the direction with fewer locks.
        #expect(heuristic.preferredDown(column: 0, strategy: .locks) == true)
        #expect(heuristic.preferredDown(column: 1, strategy: .locks) == false)
        // Objective: down when the cost is not negative.
        #expect(heuristic.preferredDown(column: 2, strategy: .objective) == true)
        #expect(heuristic.preferredDown(column: 3, strategy: .objective) == false)
        // Domain: the bound nearer zero.
        #expect(heuristic.preferredDown(column: 4, strategy: .domain) == true)
        #expect(heuristic.preferredDown(column: 5, strategy: .domain) == false)

        // The ties the table names go down: equal locks, and a cost of zero.
        #expect(heuristic.preferredDown(column: 6, strategy: .locks) == true)
        #expect(heuristic.preferredDown(column: 6, strategy: .objective) == true)
    }
}
