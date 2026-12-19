// PRE-11.1 review, gap tests: each passes on the step's code and fails on one mutant of
// `freeSingletonEntry(column:)` (mutants/*.diff; mutants/gap-runs.log).

import Testing
@testable import ZTronLPCore

@Suite struct PRE111GapTests {
    private static func workspace(_ a: SparseCSC, rl: [Double], ru: [Double]) -> PresolveWorkspace {
        let n = a.colStart.count - 1
        let lp = CompiledLP(
            a: a, c: [Double](repeating: 1, count: n), xl: [-.infinity] + [Double](repeating: 0, count: n - 1),
            xu: [.infinity] + [Double](repeating: 1, count: n - 1), rl: rl, ru: ru)
        return PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.freeColumnSingletons]))
    }

    /// Mutant M1 (a NaN skipped like a zero). t has NaN in r0 and 1 in r1, both equations:
    /// the NaN is an entry (the header says so), so t has two and is not a free singleton.
    @Test func aNaNBesideAGoodEntryIsCounted() {
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [.nan, 1, 1, 1])
        #expect(!Self.workspace(a, rl: [1, 1], ru: [1, 1]).isFreeSingleton(column: 0))
    }

    /// Mutant M2 (rows counted, not entries). t has two stored entries 1 and 2 in r0, an
    /// equation: the author's decision is to refuse it.
    @Test func twoEntriesInOneRowAreRefused() {
        let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 2, 3], rowIndex: [0, 0, 0], values: [1, 2, 1])
        #expect(!Self.workspace(a, rl: [1], ru: [1]).isFreeSingleton(column: 0))
    }

    /// Mutant M3 (a stored −0.0 counted as an entry). t has 2 in r0 and a stored −0.0 in r1,
    /// both equations: −0.0 is a stored zero, no entry, and t is a free singleton of r0.
    @Test func aStoredNegativeZeroIsNoEntry() {
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [2, -0.0, 1, 1])
        let entry = Self.workspace(a, rl: [1, 1], ru: [1, 1]).freeSingletonEntry(column: 0)
        #expect(entry?.row == 0 && entry?.coefficient == 2)
    }
}
