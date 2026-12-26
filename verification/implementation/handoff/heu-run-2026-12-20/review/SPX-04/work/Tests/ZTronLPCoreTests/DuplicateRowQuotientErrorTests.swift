// The critical finding of the closing review of group PRE-13 (a pair that is not a
// duplicate, behind a normalized value below the normal range): the session's tests,
// written before the repair and not changed by it (2026-12-13). The reviewer's own test is
// `entriesOutOfRatioBehindASubnormalQuotientDoNotPair`.
//
// On the code before the repair: `entriesOutOfRatioDoNotPairWhereAQuotientIsSubnormal` and
// `rowsWithOneNormalizedRowGetOneAnswerAndItIsNoPair` are red, the other three green. After
// it these four are green; the fifth, `anExactMultipleWithAVerySmallNormalizedValueIsFound`,
// turned red by the repair's cost and is in `PRE13FindingTests`, unchanged (an open question,
// specification §13.17 item 32).
// Exact arithmetic: `verification/implementation/handoff/redgreen-pre13/repair/
// exact-subnormal-quotients.py`; proof: `verification/lean/DuplicateRowsQuotientError.lean`.

import Testing
import ZTronLPNumerics
@testable import ZTronLPCore

@Suite struct DuplicateRowQuotientErrorTests {
    static func workspace(_ rows: [[Double]]) -> PresolveWorkspace {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { triplets.append((row: i, col: j, value: value)) }
        }
        let n = rows[0].count
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: n, triplets), c: [Double](repeating: 0, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [Double](repeating: 0, count: rows.count), ru: [Double](repeating: 1, count: rows.count))
        return PresolveWorkspace(lp, tolerances: .default, mode: .full)
    }

    /// The defect, on three more pairs than the reviewer's test has. Each second row is
    /// out of ratio in its last entry by far more than 1e-10, and the two normalized
    /// values of that entry are subnormal: the reviewer's third example (0.02 % off); the
    /// first wrong pair of the exact-arithmetic run (factor 0.5, 242 times the tolerance);
    /// a row of three entries of which only the last has a subnormal quotient (0.02 % off).
    @Test func entriesOutOfRatioDoNotPairWhereAQuotientIsSubnormal() {
        let cases: [([Double], [Double])] = [
            ([1e10, 1e-310], [1e10, 1.0002e-310]),
            ([4.1166896107128833e+204, 2.42509921767607e-118], [2.0583448053564417e+204, 1.2125495794129669e-118]),
            ([1e300, 5e299, 1e-20], [1e300, 5e299, 1.0002e-20]),
        ]
        for (a, b) in cases {
            let workspace = Self.workspace([a, b])
            let last = a.count - 1
            #expect(!(a[last] / a[0]).isNormal && !(b[last] / b[0]).isNormal, "the case is about a subnormal quotient")
            let there = workspace.rowsAreProportional(0, 1)
            let back = workspace.rowsAreProportional(1, 0)
            #expect(there == nil && back == nil, "\(a) and \(b): \(String(describing: there)), \(String(describing: back))")
            #expect(workspace.duplicateRowPairs().isEmpty, "\(a) and \(b): \(workspace.duplicateRowPairs())")
        }
    }

    /// A healthy case the repair must keep: exact multiples whose normalized value is
    /// subnormal and large enough to be told apart (1e-310, and 2e-313, which is above
    /// the bound 5h/(2·1e-10) = 1.24e-313 of the proof's cost statement) pair, with the
    /// planted factor.
    @Test func anExactMultipleWithASubnormalQuotientAboveTheBoundIsFound() {
        for row in [[1e300, 1e-10], [1e300, 2e-13]] {
            #expect(!(row[1] / row[0]).isNormal && row[1] / row[0] > 1.3e-313)
            for factor in [2.0, 0.5, 3.0, -7.0] {
                let workspace = Self.workspace([row, row.map { factor * $0 }])
                let pairs = workspace.duplicateRowPairs()
                #expect(
                    pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1
                        && abs((pairs.first?.ratio ?? 0) - factor) <= 1e-10 * abs(factor),
                    "\(row) times \(factor): \(pairs)")
            }
        }
    }

    /// A ratio below the normal range whose inverse is finite is returned as it is: the
    /// normalized values are ordinary numbers and the repair does not touch this path.
    @Test func aSubnormalRatioIsReturned() {
        let workspace = Self.workspace([[1, 2], [1e-308, 2e-308]])
        #expect(!(1e-308).isNormal && (1 / 1e-308).isFinite)
        let pairs = workspace.duplicateRowPairs()
        #expect(pairs.count == 1 && pairs.first?.ratio == 1e-308, "\(pairs)")
        #expect(workspace.rowsAreProportional(1, 0) == 1 / 1e-308)
    }

    /// The bound of what the detection can tell. With a normalized value of 1e-320 (2024
    /// of the smallest double) the exact double of a row and a row 0.01 % off have one
    /// and the same normalized row: nothing that reads normalized rows can answer
    /// differently for the two. One of them is no multiple, so the answer for both is
    /// "no pair".
    @Test func rowsWithOneNormalizedRowGetOneAnswerAndItIsNoPair() {
        let row = [1e300, 1e-20]
        let double = [2e300, 2e-20]
        let off = [2e300, 2.0002e-20]
        let workspace = Self.workspace([row, double, off])
        let exact = workspace.normalizedRow(row: 1)
        let near = workspace.normalizedRow(row: 2)
        #expect(exact.columns == near.columns && exact.values == near.values && exact.divisor == near.divisor)
        #expect(workspace.rowsAreProportional(0, 2) == nil, "the row 0.01 % off: \(String(describing: workspace.rowsAreProportional(0, 2)))")
        #expect(workspace.rowsAreProportional(0, 1) == nil, "its exact double: \(String(describing: workspace.rowsAreProportional(0, 1)))")
    }
}
