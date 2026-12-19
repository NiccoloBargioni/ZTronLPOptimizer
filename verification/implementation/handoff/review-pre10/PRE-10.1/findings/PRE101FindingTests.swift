// Review of PRE-10.1: findings. Each test fails on the code as it stands and says what
// should hold. Runs: ../logs/findings.log.

import Testing
import ZTronLPCore
@testable import ZTronLPCore

@Suite("PRE-10.1 review: findings")
struct PRE101FindingTests {
    /// F1 (low, wording). The header of `PresolveRules+SlackColumns.swift` says of a column
    /// whose only entries in active rows are stored zeros: "is in no row and is not a slack
    /// (it is rule 4's, or P4's)". Rule 4 takes a column with `columnCount == 0`, and a stored
    /// zero is counted there; P4 takes a cost-free column only at a finite bound. A free
    /// cost-free column whose one entry is a stored zero is taken by neither: it stays.
    @Test func aColumnWithOnlyAStoredZeroIsTakenByRule4OrP4() {
        let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [0, 1])
        let lp = CompiledLP(a: a, c: [0, 1], xl: [-.infinity, 0], xu: [.infinity, 1], rl: [-1], ru: [1])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full,
            options: Presolve.Options(rules: [.emptyColumns, .dominatedColumns]))
        #expect(!ws.isSlackSingleton(column: 0))
        #expect(ws.runPasses(stop: { false }) == nil)
        #expect(!ws.columnActive[0], "the stored-zero column is taken by rule 4 or P4")
    }

    /// F2 (low). A column whose two stored entries lie in the same row (the memberwise
    /// `SparseCSC` initializer keeps that; the product `a·x` sums them) is in one row, with
    /// coefficient 1 + 2 = 3, and is refused as "two entries".
    @Test func twoStoredEntriesInOneRowAreOneEntry() {
        let a = SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 2])
        let lp = CompiledLP(a: a, c: [0], xl: [0], xu: [1], rl: [0], ru: [5])
        let ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.slackColumns]))
        #expect(lp.a.multiply([1]) == [3])
        #expect(ws.slackEntry(column: 0).map { [Double($0.row), $0.coefficient] } == [0, 3])
    }
}
