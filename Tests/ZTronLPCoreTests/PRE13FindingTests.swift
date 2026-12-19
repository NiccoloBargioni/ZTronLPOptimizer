// Open findings of group PRE-13 (duplicate rows, detection), kept as bare failing tests: red
// on purpose (2026-12-13). Nothing here is repaired; each is put to the owner. A missed pair
// is a reduction the presolve does not make, not a wrong answer: the group removes nothing.

import Testing
import ZTronLPNumerics
@testable import ZTronLPCore

@Suite struct PRE13FindingTests {
    static func twoRows(_ first: [Double], _ second: [Double]) -> CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for (j, value) in first.enumerated() { triplets.append((row: 0, col: j, value: value)) }
        for (j, value) in second.enumerated() { triplets.append((row: 1, col: j, value: value)) }
        let n = first.count
        let a = SparseCSC.fromTriplets(rows: 2, cols: n, triplets)
        return CompiledLP(
            a: a, c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), rl: [0, 0], ru: [1, 1])
    }

    /// Found in exact arithmetic before the build
    /// (`verification/implementation/handoff/redgreen-pre13/exact-duplicate-rows.py`, part 2b;
    /// `verification/lean/DuplicateRows.lean`, `rounding_separates`: no rounding keeps close
    /// values together). Row PRE-13.2 says proportional rows share a key. The key rounds each
    /// normalized value to 30 significant bits, and the normalized values of a row and of
    /// its multiple by 3 or −7 differ in the last place in about one entry in seven. Where
    /// the value sits at a midpoint of the 30-bit grid the two round apart, the rows get
    /// different keys and are never compared.
    ///
    /// The row (0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1) and its multiple by −7: the
    /// second normalized values are 0x1.db8af3fc00000p-1 and 0x1.db8af3fbfffffp-1, which
    /// round to 0x1.db8af40000000p-1 and 0x1.db8af3f800000p-1. The rule's own test calls
    /// the two rows proportional with the ratio −7 (the first expectation, which passes).
    /// Measured: on random data 0 of 320,000 pairs get different keys; aimed at a midpoint,
    /// 72,176 of 400,000.
    /// What should hold: a pair the rule calls proportional is found. The other readings,
    /// the owner's to choose: buckets by pattern alone, or a second key on a shifted grid
    /// (which lowers the rate and does not remove it).
    @Test func aRowAndItsMultipleAtAMidpointOfTheKeyAreFound() {
        let row = [0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1]
        let lp = Self.twoRows(row, row.map { -7.0 * $0 })
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let ratio = workspace.rowsAreProportional(0, 1)
        #expect(ratio != nil && abs((ratio ?? 0) + 7) <= 7e-10, "the rule's own test: \(String(describing: ratio))")
        let pairs = workspace.duplicateRowPairs()
        #expect(
            pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1,
            "pairs: \(pairs); keys \(workspace.rowKey(row: 0)) and \(workspace.rowKey(row: 1))")
    }

    /// The author's finding of PRE-13.3 (low). A row whose entries are more than about 1e308
    /// apart in ratio has a normalized value that underflows to 0 (or overflows): the rule
    /// then calls the row proportional to nothing, not even to itself, and
    /// `duplicateRowPairs()` skips it. (1e200, 1e-200) and its double (2e200, 2e-200) are
    /// exact multiples and are not paired.
    /// What should hold: a row and its exact multiple by 2 are found, or the rows the
    /// detection gives up on are named where a caller can see them.
    @Test func aRowWhoseNormalizedValueUnderflowsIsFoundWithItsMultiple() {
        let lp = Self.twoRows([1e200, 1e-200], [2e200, 2e-200])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let pairs = workspace.duplicateRowPairs()
        #expect(
            pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1 && pairs.first?.ratio == 2,
            "pairs: \(pairs); a row against itself: \(String(describing: workspace.rowsAreProportional(0, 0)))")
    }

    // The cost of the repair of the review's critical finding (2026-12-13), moved here from
    // `DuplicateRowQuotientErrorTests`; only the name of the helper's suite is spelled out.
    /// What should hold if the detection read the entries themselves: the exact double of
    /// (1e300, 1e-20) is found. Green before the repair of the critical finding (by the
    /// rounding that also pairs the row 0.01 % off) and red after it: the repair's cost,
    /// kept as an open question with `rowsWithOneNormalizedRowGetOneAnswerAndItIsNoPair`
    /// as the test of the other side.
    @Test func anExactMultipleWithAVerySmallNormalizedValueIsFound() {
        let workspace = DuplicateRowQuotientErrorTests.workspace([[1e300, 1e-20], [2e300, 2e-20]])
        let pairs = workspace.duplicateRowPairs()
        #expect(pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1 && pairs.first?.ratio == 2, "\(pairs)")
    }
}
