// Findings of the closing review of group PRE-13 (duplicate rows, detection): bare failing
// tests, red on purpose until the owner decides (2026-12-13).

import Foundation
import Testing
import ZTronLPNumerics
@testable import ZTronLPCore

@Suite struct ReviewPRE13GroupFindingTests {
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

    /// Medium (a cost that breaks §7.4's "O(z + m + n) expected", on constructed data).
    /// r rows of one pattern whose normalized values agree to 30 bits and not to 1e-10 share
    /// one key and are compared pair by pair: r·(r − 1)/2 comparisons, each normalizing the
    /// kept row again. Measured (debug build): 125 rows 0.029 s, 625 rows 0.75 s, 3125 rows of
    /// 6 entries 20.9 s, against 0.34 s for the same rows spread over 50 patterns. The test
    /// asks that one key cost no more than ten times the spread rows (it is 60 times).
    @Test func manyRowsOfOneKeyCostAboutAsMuchAsRowsThatSpread() {
        var rs: [[(Int, Double)]] = []
        for code in 0..<3125 {
            var row: [(Int, Double)] = [(0, 1)]
            var c = code
            for j in 1...5 { row.append((j, 1 + Double(c % 5) * 2e-10)); c /= 5 }
            rs.append(row)
        }
        let oneKey = PresolveWorkspace(Self.rows(rs, n: 6), tolerances: .default, mode: .full)
        let spread = PresolveWorkspace(
            Self.rows(rs.enumerated().map { i, row in row.map { ($0.0 + (i % 50) * 6, $0.1) } }, n: 300),
            tolerances: .default, mode: .full)
        let clock = ContinuousClock()
        var found = -1
        let tOne = clock.measure { found = oneKey.duplicateRowPairs().count }
        let tSpread = clock.measure { _ = spread.duplicateRowPairs() }
        #expect(found == 0)
        #expect(tOne <= tSpread * 10, "one key: \(tOne); spread over 50 patterns: \(tSpread)")
    }
}
