import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// Gaps the review of group FPR-01 found: each test holds on the code as it stands and fails
/// on a mutant that every other test of `FixPropagateRepairTests` passes.
extension FixPropagateRepairTests {
    /// A minimization problem with the given rows (entries as (column, coefficient), and the
    /// two sides), costs and column bounds.
    private static func reviewGapProblem(
        rows: [(entries: [(Int, Double)], lower: Double, upper: Double)],
        cost: [Double], lower: [Double], upper: [Double], integer: [Int32]
    ) -> CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for entry in row.entries { triplets.append((i, entry.0, entry.1)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: cost.count, triplets),
            c: cost, xl: lower, xu: upper,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integer)
    }

    // Gap 1 (row FPR-01.5, "if that fails too, undo"): the undo after the second failure,
    // line 203. The model of `aDoubleFailureEntersRepairMode`: w + u ≥ 1, x + y ≥ 1,
    // x − y ≥ 0, x + z ≤ 1, x − z ≤ 0 over binaries, domain strategy. x fails at 0 and at 1;
    // after the undo x, y and z are back in [0, 1] and repair mode sets each at its bound
    // nearer zero. Without the undo x stays at 1 and z on its crossed bounds [1, 0].
    @Test func aSecondFailureIsTakenBackBeforeRepairMode() {
        let lp = Self.reviewGapProblem(
            rows: [
                (entries: [(0, 1), (1, 1)], lower: 1, upper: .infinity),
                (entries: [(2, 1), (3, 1)], lower: 1, upper: .infinity),
                (entries: [(2, 1), (3, -1)], lower: 0, upper: .infinity),
                (entries: [(2, 1), (4, 1)], lower: -.infinity, upper: 1),
                (entries: [(2, 1), (4, -1)], lower: -.infinity, upper: 0),
            ],
            cost: [0, 0, 0, 0, 0], lower: [0, 0, 0, 0, 0], upper: [1, 1, 1, 1, 1],
            integer: [0, 1, 2, 3, 4])
        let dive = FixPropagateRepair(lp: lp)
            .dive(strategy: .domain, attempt: 0, seed: 3, workLimit: 100 * lp.nnz)
        #expect(dive.repairMode == true)
        #expect(dive.assignment == [0, 1, 0, 0, 0])
    }

    // Gap 2 (row FPR-01.2, "domain → binaries, then the smallest domain"): the binaries come
    // first also before a column whose domain is as small (1) or smaller (0). Column 0 is in
    // [2, 3], column 1 binary, column 2 fixed at 4. The keys are 1, binary, 0.
    @Test func binariesComeFirstInTheDomainOrder() {
        let lp = Self.reviewGapProblem(
            rows: [], cost: [0, 0, 0], lower: [2, 0, 4], upper: [3, 1, 4], integer: [0, 1, 2])
        let heuristic = FixPropagateRepair(lp: lp)
        #expect(heuristic.order(strategy: .domain, attempt: 0, seed: 1) == [1, 2, 0])
    }

    // Gap 3 (§8.4 step 2, the doc comment of `dive`: in repair mode "every integer column that
    // is not fixed ... gets its bound in the preferred direction"): the direction is the
    // strategy's, not always down. Binaries with costs −1, 1, −1 and two rows that imply
    // nothing; a limit of 0 ends the root propagation after one row (`.limit`), so the dive
    // is in repair mode at once and the objective strategy sets (1, 0, 1).
    @Test func repairModeSetsEachColumnAtItsPreferredBound() {
        let lp = Self.reviewGapProblem(
            rows: [
                (entries: [(0, 1), (1, 1), (2, 1)], lower: -.infinity, upper: 3),
                (entries: [(0, 1), (1, 1), (2, 1)], lower: -.infinity, upper: 3),
            ],
            cost: [-1, 1, -1], lower: [0, 0, 0], upper: [1, 1, 1], integer: [0, 1, 2])
        let dive = FixPropagateRepair(lp: lp)
            .dive(strategy: .objective, attempt: 0, seed: 1, workLimit: 0)
        #expect(dive.repairMode == true)
        #expect(dive.assignment == [1, 0, 1])
    }
}
