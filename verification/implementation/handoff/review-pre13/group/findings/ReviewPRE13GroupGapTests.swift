// Gaps in the tests of group PRE-13 found by the closing review: each test passes on the
// code and fails on one change no test of the group notices (mutants/*.diff).

import Testing
import ZTronLPNumerics
@testable import ZTronLPCore

@Suite struct ReviewPRE13GroupGapTests {
    static func dense(_ rs: [[Double]]) -> CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rs.enumerated() { for (j, v) in row.enumerated() where v != 0 { triplets.append((row: i, col: j, value: v)) } }
        let m = rs.count, n = rs[0].count
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, triplets), c: [Double](repeating: 0, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [Double](repeating: -.infinity, count: m), ru: [Double](repeating: 1, count: m))
    }

    /// The side of the tolerance (mutant M1, `min` → `max`). p and q below are 1e-10·max(p, q)
    /// apart and more than 1e-10·min(p, q): the rule's test refuses them, the other side
    /// accepts them. Found by search over doubles in [1, 2).
    @Test func theToleranceIsTakenOfTheSmallerMagnitude() {
        let p = 0x1.debcaaa68e84dp+0, q = 0x1.debcaaa75c228p+0
        #expect(abs(p - q) > 1e-10 * min(p, q) && abs(p - q) <= 1e-10 * max(p, q))
        let workspace = PresolveWorkspace(Self.dense([[1, p], [1, q]]), tolerances: .default, mode: .full)
        #expect(workspace.rowsAreProportional(0, 1) == nil && workspace.rowsAreProportional(1, 0) == nil)
        #expect(workspace.duplicateRowPairs().isEmpty)
    }

    /// Both quotients (mutant M2, the check of `inverse` dropped). Rows (1e300, 1e300) and
    /// (1e-10, 1e-10): λ = 1e-310 is finite and not 0, its inverse 1e310 is ∞. Without the
    /// second check the answer depends on the order of the rows.
    @Test func aRatioWhoseInverseOverflowsIsNoPairEitherWay() {
        let workspace = PresolveWorkspace(Self.dense([[1e300, 1e300], [1e-10, 1e-10]]), tolerances: .default, mode: .full)
        #expect(workspace.rowsAreProportional(0, 1) == nil && workspace.rowsAreProportional(1, 0) == nil)
        #expect(workspace.duplicateRowPairs().isEmpty)
    }

    /// "The first kept row" (mutant M3, the bucket walked from its end). K1 = (1, 1) and
    /// K2 = (1, 1 + 1.8e-10) are both kept (not multiples of one another, one key); R =
    /// (1, 1 + 9e-11) is a multiple of both and must be paired with K1, the first.
    @Test func aRowIsPairedWithTheFirstKeptRowItMatches() {
        let workspace = PresolveWorkspace(Self.dense([[1, 1], [1, 1 + 1.8e-10], [1, 1 + 9e-11]]), tolerances: .default, mode: .full)
        #expect(workspace.rowsAreProportional(0, 2) != nil && workspace.rowsAreProportional(1, 2) != nil)
        let pairs = workspace.duplicateRowPairs()
        #expect(pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 2, "\(pairs)")
    }
}
