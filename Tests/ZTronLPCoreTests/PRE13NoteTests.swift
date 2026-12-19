// Notes of group PRE-13 (duplicate rows, detection) that had no test: each statement the
// author's report or the notes make about the built code and that the step tests do not
// judge gets its test here (2026-12-13). These pass; they are not findings.

import Testing
import ZTronLPNumerics
@testable import ZTronLPCore

@Suite struct PRE13NoteTests {
    /// Three columns, the rows given dense; `stored` marks positions kept in the matrix
    /// though their value is 0 (the triplet builder keeps exact zeros out, so the matrix is
    /// built from its arrays).
    static func problem(_ rows: [[Double]], stored: [(row: Int, column: Int)] = []) -> CompiledLP {
        let n = rows[0].count
        var colStart = [0]
        var rowIndex: [Int32] = []
        var values: [Double] = []
        for j in 0..<n {
            for i in rows.indices where rows[i][j] != 0 || stored.contains(where: { $0.row == i && $0.column == j }) {
                rowIndex.append(Int32(i))
                values.append(rows[i][j])
            }
            colStart.append(rowIndex.count)
        }
        let a = SparseCSC(rows: Int32(rows.count), cols: Int32(n), colStart: colStart, rowIndex: rowIndex, values: values)
        return CompiledLP(
            a: a, c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), rl: [Double](repeating: 0, count: rows.count),
            ru: [Double](repeating: 1, count: rows.count))
    }

    /// The note for PRE-14 (the author's decision 1): the workspace's `rowCount` counts a
    /// stored zero, the detection does not take it for an entry. So a stored zero in the
    /// lowest column is not the divisor, a row with a stored zero pairs with a row that has
    /// no entry there, and a row whose only entry is a stored zero has `rowCount` 1 and no
    /// active entry.
    @Test func aStoredZeroIsCountedByTheWorkspaceAndIsNoEntryOfTheDetection() {
        let lp = Self.problem(
            [[0, 3, 5], [0, 6, 10], [0, 0, 0]], stored: [(row: 0, column: 0), (row: 2, column: 1)])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        #expect(workspace.rowCount[0] == 3 && workspace.rowCount[1] == 2 && workspace.rowCount[2] == 1, "\(workspace.rowCount)")
        let first = workspace.normalizedRow(row: 0)
        #expect(first.columns == [1, 2] && first.divisor == 3 && first.values == [1, 5.0 / 3.0], "\(first)")
        let only = workspace.normalizedRow(row: 2)
        #expect(only.columns.isEmpty && only.values.isEmpty && only.divisor == 0, "\(only)")
        #expect(workspace.rowsAreProportional(0, 1) == 2)
        #expect(workspace.rowsAreProportional(2, 2) == nil)
        let pairs = workspace.duplicateRowPairs()
        #expect(pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1 && pairs.first?.ratio == 2, "\(pairs)")
    }

    /// The author's decision 4: two entries of one column stay two entries, in the order
    /// they were given, after the sort by column.
    @Test func twoEntriesOfOneColumnStayTwoEntries() {
        let row = PresolveWorkspace.normalized([(column: 2, value: 4), (column: 0, value: 2), (column: 2, value: 6)])
        #expect(row.columns == [0, 2, 2] && row.values == [1, 2, 3] && row.divisor == 2, "\(row)")
        let sorted = PresolveWorkspace.normalized([(column: 0, value: 2), (column: 2, value: 4), (column: 2, value: 6)])
        #expect(sorted.columns == row.columns && sorted.values == row.values && sorted.divisor == row.divisor, "\(sorted)")
    }

    /// The row amendment of PRE-13.4: rows that can pair with nothing are skipped and change
    /// no pair. A row with an infinite entry between two proportional rows: the two pair,
    /// the row in between is in no pair.
    @Test func aRowThatCanPairWithNothingChangesNoPair() {
        let lp = Self.problem([[1, 2, 4], [1, .infinity, 4], [3, 6, 12], [1, .infinity, 4]])
        let pairs = PresolveWorkspace(lp, tolerances: .default, mode: .full).duplicateRowPairs()
        #expect(pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 2 && pairs.first?.ratio == 3, "\(pairs)")
    }

    // MARK: - What the closing review of the group confirmed by a run of its own (2026-12-13)

    /// The chain: A = (1, 1), B = (1, 1 + 9e-11), C = (1, 1 + 1.8e-10) share a key; A and B,
    /// B and C are proportional by the rule's test, A and C are not. In each order of the
    /// three rows: the pairs the walk returns, each passing the rule's own test, the lower
    /// index kept, no row both kept and removed. With A first, C stays in the problem
    /// though it is a multiple of B, which was removed: the pair the walk loses.
    @Test func theChainInEveryOrderOfItsRows() {
        let a = [1.0, 1.0]
        let b = [1.0, 1 + 9e-11]
        let c = [1.0, 1 + 1.8e-10]
        let cases: [(name: String, rows: [[Double]], pairs: [[Int]])] = [
            ("ABC", [a, b, c], [[0, 1]]), ("ACB", [a, c, b], [[0, 2]]),
            ("BAC", [b, a, c], [[0, 1], [0, 2]]), ("BCA", [b, c, a], [[0, 1], [0, 2]]),
            ("CAB", [c, a, b], [[0, 2]]), ("CBA", [c, b, a], [[0, 1]]),
        ]
        for (name, rows, expected) in cases {
            let workspace = PresolveWorkspace(Self.problem(rows), tolerances: .default, mode: .full)
            #expect(Set((0..<3).map { workspace.rowKey(row: $0) }).count == 1, "\(name): one key")
            let pairs = workspace.duplicateRowPairs()
            #expect(pairs.map { [$0.kept, $0.removed] } == expected, "\(name): \(pairs)")
            let removed = Set(pairs.map { $0.removed })
            for pair in pairs {
                #expect(pair.kept < pair.removed && !removed.contains(pair.kept), "\(name): \(pair)")
                #expect(workspace.rowsAreProportional(pair.kept, pair.removed) == pair.ratio, "\(name): \(pair)")
            }
        }
    }

    /// Rows with one entry, all in one column, are multiples of one another: every one is
    /// paired with the first, with the quotient of the two entries as the ratio, a ratio
    /// of 5e-201 among them.
    @Test func singletonRowsOfOneColumnAllPairWithTheFirst() {
        var values = (1...2000).map { Double($0) }
        values.append(5e-201)
        let workspace = PresolveWorkspace(Self.problem(values.map { [$0, 0, 0] }), tolerances: .default, mode: .full)
        let pairs = workspace.duplicateRowPairs()
        #expect(pairs.count == values.count - 1, "\(pairs.count) pairs for \(values.count) rows")
        #expect(pairs.allSatisfy { $0.kept == 0 && $0.ratio == values[$0.removed] })
        #expect(pairs.map { $0.removed } == Array(1..<values.count))
    }

    /// The note for PRE-14. A pair inside the tolerance can move the removed row by more
    /// than the feasibility tolerance: x1 + x2 and x1 + (1 + 9e-11)·x2 are returned as a pair
    /// with ratio 1, and at x = (0, 2000) their activities are 1.8e-7 apart, inside the
    /// bound of `DuplicateRows.lean`, `dot_tolerance` (1e-10 times the sum of the
    /// magnitudes, 2e-7 here) and above the feasibility tolerance 1e-7. The detection reads
    /// no bound of a column: what the merge does with such a pair is PRE-14's to say.
    @Test func aPairInsideTheToleranceCanMoveTheRemovedRowByMoreThanTheFeasibilityTolerance() {
        let second = 1 + 9e-11
        let workspace = PresolveWorkspace(Self.problem([[1, 1], [1, second]]), tolerances: .default, mode: .full)
        let pairs = workspace.duplicateRowPairs()
        #expect(pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1 && pairs.first?.ratio == 1, "\(pairs)")
        let x = [0.0, 2000.0]
        let apart = abs((x[0] + second * x[1]) - (x[0] + x[1]))
        let bound = PresolveWorkspace.duplicateRatioTolerance * (abs(x[0]) + second * abs(x[1]))
        #expect(apart > Tolerances.default.primalFeasibility && apart <= bound, "apart \(apart), bound \(bound)")
    }

    /// The author's claim, measured by the review in exact arithmetic (189,735 pairs, worst
    /// 1.0000024): what the rule's test accepts meets the hypothesis of `dot_tolerance`,
    /// `|b_j − λ·a_j| ≤ ε·|b_j|`, up to the rounding of the quotients. Here on 40,000 pairs
    /// of two-entry rows whose second entries are 0.9e-10 to 1.1e-10 apart in ratio, the
    /// residual taken with one rounding (a fused product): for every accepted pair and
    /// both entries it is within ε·(1 + 1e-5)·|b_j|.
    @Test func whatTheRuleAcceptsMeetsTheHypothesisOfTheProofUpToRounding() {
        var state: UInt64 = 0x1234_5678_9ABC_DEF1
        func unit() -> Double {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) * 0x1p-53
        }
        let epsilon = PresolveWorkspace.duplicateRatioTolerance
        var accepted = 0
        var refused = 0
        var worst = 0.0
        for _ in 0..<40_000 {
            let u = (1 + unit()) * (unit() < 0.5 ? 1 : -1) * [1e-6, 1, 37, 1e6][Int(unit() * 4)]
            let w = (1 + unit()) * (unit() < 0.5 ? 1 : -1) * [1e-6, 1, 37, 1e6][Int(unit() * 4)]
            let p = 1 + unit()
            let q = p * (1 + (unit() < 0.5 ? 1 : -1) * (0.9 + 0.2 * unit()) * 1e-10)
            let a = [u, u * p]
            let b = [w, w * q]
            let workspace = PresolveWorkspace(Self.problem([a, b]), tolerances: .default, mode: .full)
            guard let lambda = workspace.rowsAreProportional(0, 1) else {
                refused += 1
                continue
            }
            accepted += 1
            for j in 0..<2 {
                let residual = abs(b[j].addingProduct(-lambda, a[j]))
                worst = max(worst, residual / (epsilon * abs(b[j])))
            }
        }
        #expect(accepted > 5000 && refused > 5000, "accepted \(accepted), refused \(refused)")
        #expect(worst <= 1 + 1e-5, "worst residual over ε·|b_j|: \(worst)")
        print("PRE-13 note: \(accepted) pairs accepted at the edge, \(refused) refused; worst residual over ε·|b_j|: \(worst)")
    }
}
