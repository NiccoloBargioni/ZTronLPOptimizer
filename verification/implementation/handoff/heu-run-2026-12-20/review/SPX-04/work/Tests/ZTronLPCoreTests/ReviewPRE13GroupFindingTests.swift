// Findings of the closing review of group PRE-13 (duplicate rows, detection): bare failing
// tests, red on purpose until the owner decides (2026-12-13).
// The critical finding (`entriesOutOfRatioBehindASubnormalQuotientDoNotPair`) was repaired on
// the owner's word the same day; its test, unchanged, is in `ReviewPRE13GroupGapTests`.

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
