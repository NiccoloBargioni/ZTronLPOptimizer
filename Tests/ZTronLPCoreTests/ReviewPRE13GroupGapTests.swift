// Gaps in the tests of group PRE-13 found by the closing review: each test passes on the
// code and fails on one change no test of the group notices (mutants/*.diff).
// At the end: the review's critical finding, settled by the repair of 2026-12-13; its test
// was red before the repair and is here unchanged (`handoff/redgreen-pre13/repair/`).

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

    // MARK: - The critical finding of the review, repaired 2026-12-13: its test as filed

    /// The helper of `ReviewPRE13GroupFindingTests`, as the test below uses it.
    static func rows(_ rows: [[(Int, Double)]], n: Int) -> CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() { for (j, v) in row { triplets.append((row: i, col: j, value: v)) } }
        let m = rows.count
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, triplets), c: [Double](repeating: 0, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [Double](repeating: -.infinity, count: m), ru: [Double](repeating: 1, count: m))
    }

    /// Critical (a pair that is not a duplicate, returned as one). `ratio(from:to:)` compares
    /// the normalized values a_j/a_1 and b_j/b_1. Where they are subnormal they carry an
    /// absolute error up to 2⁻¹⁰⁷⁵ ≈ 2.5e-324, which is far more than 1e-10 of them: two
    /// entries out of ratio by 20 % round to the same subnormal quotient, |p − q| = 0, and
    /// the test passes. The comment of `ratio(from:to:)` says the test "becomes equality:
    /// stricter, never looser" there; it is looser. Measured: (1e308, 1e-15) and
    /// (1e308, 1.2e-15) give p = q = 1e-323 and λ = 1, and `duplicateRowPairs()` returns
    /// (0, 1, 1.0); |b_2 − λ·a_2| is 1.67e9 times ε·|b_2|, the hypothesis of `dot_tolerance`.
    /// With x_2 up to 1e9 the merge would change the activity of row 1 by 2e-7, more than the
    /// feasibility tolerance. A milder case, (1e290, 1e-30) against (1e290, 1e-30·(1 + 2e-10)):
    /// the second entries differ by 2e-10 relative, twice the tolerance, and pair.
    @Test func entriesOutOfRatioBehindASubnormalQuotientDoNotPair() {
        let cases: [([Double], [Double])] = [
            ([1e308, 1e-15], [1e308, 1.2e-15]),
            ([1e290, 1e-30], [1e290, 1e-30 * (1 + 2e-10)]),
        ]
        for (a, b) in cases {
            let lp = Self.rows([[(0, a[0]), (1, a[1])], [(0, b[0]), (1, b[1])]], n: 2)
            let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
            let ratio = workspace.rowsAreProportional(0, 1)
            #expect(ratio == nil, "\(a) and \(b): the second entries are out of ratio, and the answer is \(String(describing: ratio))")
            let pairs = workspace.duplicateRowPairs()
            #expect(pairs.isEmpty, "\(a) and \(b): \(pairs)")
        }
    }
}
