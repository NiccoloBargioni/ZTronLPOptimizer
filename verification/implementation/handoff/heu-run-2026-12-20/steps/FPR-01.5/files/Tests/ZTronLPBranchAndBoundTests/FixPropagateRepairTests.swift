import Testing
import ZTronLPCore
import ZTronLPTestSupport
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

    @Test func ordersFollowTheTable() {
        // Five integer columns and a continuous one (column 2), which no order holds.
        // Locks (down, up): the equalities x0 + x1 + x4 = 3 and x1 + x2 = 2 give each of their
        // columns one of each kind an entry, and x0 + x3 + x5 ≤ 5 an up-lock each. So x0 has
        // (1, 2), x1 (2, 2), x3 (0, 1), x4 (1, 1), x5 (0, 1), and the locks in the preferred
        // direction are 1, 2, 0, 1, 0.
        let lp = Self.model(
            rows: [
                (entries: [(0, 1), (1, 1), (4, 1)], lower: 3, upper: 3),
                (entries: [(1, 1), (2, 1)], lower: 2, upper: 2),
                (entries: [(0, 1), (3, 1), (5, 1)], lower: -.infinity, upper: 5),
            ],
            cost: [1, -5, 9, 3, 3, 0],
            lower: [0, 0, 0, 0, 2, 0],
            upper: [1, 3, 1, 1, 3, 10],
            integer: [0, 1, 3, 4, 5])
        let heuristic = FixPropagateRepair(lp: lp)

        // Fewest locks in the preferred direction: x3 and x5 (0), x0 and x4 (1), x1 (2).
        #expect(heuristic.order(strategy: .locks, attempt: 0, seed: 7) == [3, 5, 0, 4, 1])
        // Largest abs(c): x1 (5), x3 and x4 (3), x0 (1), x5 (0).
        #expect(heuristic.order(strategy: .objective, attempt: 0, seed: 7) == [1, 3, 4, 0, 5])
        // Binaries (x0, x3), then the smallest domain: x4 (1), x1 (3), x5 (10).
        #expect(heuristic.order(strategy: .domain, attempt: 0, seed: 7) == [0, 3, 4, 1, 5])
    }

    @Test func theSecondAttemptBreaksTiesBySeed() {
        // Twelve binary columns with no row and no cost: every key of every strategy is equal.
        let n = 12
        let lp = Self.model(
            rows: [], cost: [Double](repeating: 0, count: n),
            lower: [Double](repeating: 0, count: n), upper: [Double](repeating: 1, count: n),
            integer: (0..<n).map { Int32($0) })
        let heuristic = FixPropagateRepair(lp: lp)
        let ascending = (0..<n).map { Int32($0) }

        for strategy in [FixStrategy.locks, .objective, .domain] {
            let first = heuristic.order(strategy: strategy, attempt: 0, seed: 2026)
            let second = heuristic.order(strategy: strategy, attempt: 1, seed: 2026)
            let again = heuristic.order(strategy: strategy, attempt: 1, seed: 2026)
            #expect(first == ascending)
            // A permutation of the integer columns, another one than the first attempt's ...
            #expect(second.sorted() == ascending)
            #expect(second != first)
            // ... and the same one for the same seed.
            #expect(again == second)
        }
    }

    /// A set-covering model: binary columns with positive costs, and rows that each ask for
    /// at least one of two to five of the columns.
    private static func coveringModel(seed: UInt64) -> CompiledLP {
        var generator = SeededGenerator(seed: seed)
        let n = generator.integer(in: 12...30)
        let m = generator.integer(in: 8...24)
        var rows: [Row] = []
        for _ in 0..<m {
            let size = generator.integer(in: 2...5)
            var members: [Int] = []
            while members.count < size {
                let column = generator.integer(in: 0...(n - 1))
                if !members.contains(column) { members.append(column) }
            }
            rows.append((entries: members.sorted().map { ($0, 1) }, lower: 1, upper: .infinity))
        }
        return model(
            rows: rows, cost: (0..<n).map { _ in Double(generator.integer(in: 1...9)) },
            lower: [Double](repeating: 0, count: n), upper: [Double](repeating: 1, count: n),
            integer: (0..<n).map { Int32($0) })
    }

    /// Whether every integer column of `lp` has, in `assignment`, an integer inside the
    /// column's bounds as the incumbent rule accepts them.
    private static func integerColumnsAreInside(_ assignment: [Double], of lp: CompiledLP) -> Bool {
        guard assignment.count == lp.n else { return false }
        let feasibility = Tolerances.default.primalFeasibility
        return lp.integerColumns.allSatisfy { column in
            let j = Int(column)
            let v = assignment[j]
            return v == v.rounded()
                && v >= lp.xl[j] - (feasibility + IncumbentRule.roundoff * Swift.abs(lp.xl[j]))
                && v <= lp.xu[j] + (feasibility + IncumbentRule.roundoff * Swift.abs(lp.xu[j]))
        }
    }

    @Test func aDiveOnACoveringModelAssignsEveryColumn() {
        #if DEBUG
        let models = 10
        #else
        let models = 50
        #endif
        for index in 0..<models {
            let lp = Self.coveringModel(seed: UInt64(index) + 1)
            let heuristic = FixPropagateRepair(lp: lp)
            for strategy in [FixStrategy.locks, .objective, .domain] {
                for attempt in 0...1 {
                    let dive = heuristic.dive(
                        strategy: strategy, attempt: attempt, seed: 11, workLimit: 100 * lp.nnz)
                    let what: Comment = "model \(index), \(strategy), attempt \(attempt)"
                    #expect(dive.repairMode == false, what)
                    #expect(Self.integerColumnsAreInside(dive.assignment, of: lp), what)
                    // Every column of these models is an integer column, so the assignment
                    // is a whole point. Measured here: a dive that propagated to its end
                    // leaves no row uncovered.
                    #expect(
                        IncumbentRule.admits(
                            dive.assignment, on: lp, feasibility: Tolerances.default.primalFeasibility),
                        what)
                }
            }
        }
    }

    @Test func aDoubleFailureEntersRepairMode() {
        // Five binary columns w, u, x, y, z, fixed in this order at 0 by the domain strategy.
        // w + u ≥ 1 makes u = 1 once w = 0. Then x: at 0, x + y ≥ 1 and x − y ≥ 0 ask for
        // y = 1 and y = 0; at 1, x + z ≤ 1 and x − z ≤ 0 ask for z = 0 and z = 1. No row
        // shows either before x is fixed.
        let lowerFails: [Row] = [
            (entries: [(0, 1), (1, 1)], lower: 1, upper: .infinity),
            (entries: [(2, 1), (3, 1)], lower: 1, upper: .infinity),
            (entries: [(2, 1), (3, -1)], lower: 0, upper: .infinity),
        ]
        let upperFails: [Row] = [
            (entries: [(2, 1), (4, 1)], lower: -.infinity, upper: 1),
            (entries: [(2, 1), (4, -1)], lower: -.infinity, upper: 0),
        ]
        func binaries(rows: [Row]) -> CompiledLP {
            Self.model(
                rows: rows, cost: [0, 0, 0, 0, 0], lower: [0, 0, 0, 0, 0], upper: [1, 1, 1, 1, 1],
                integer: [0, 1, 2, 3, 4])
        }

        let both = binaries(rows: lowerFails + upperFails)
        let failed = FixPropagateRepair(lp: both)
            .dive(strategy: .domain, attempt: 0, seed: 3, workLimit: 100 * both.nnz)
        #expect(failed.repairMode == true)
        #expect(Self.integerColumnsAreInside(failed.assignment, of: both))
        // What was fixed before the failure is kept: the undo goes to x's mark, not further.
        #expect(Array(failed.assignment.prefix(2)) == [0, 1])

        // Without the two rows that fail x = 1, the other bound holds: x is 1 and the dive
        // stays out of repair mode.
        let one = binaries(rows: lowerFails)
        let passed = FixPropagateRepair(lp: one)
            .dive(strategy: .domain, attempt: 0, seed: 3, workLimit: 100 * one.nnz)
        #expect(passed.repairMode == false)
        #expect(passed.assignment == [0, 1, 1, 0, 0])
    }
}
