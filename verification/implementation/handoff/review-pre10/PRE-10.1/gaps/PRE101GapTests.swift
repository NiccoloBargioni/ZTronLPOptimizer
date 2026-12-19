// Review of PRE-10.1: tests that pass on the code as it stands and fail on a mutant of
// `slackEntry(column:)` that `slackSingletonsAreRecognised` does not notice.
// Mutants: ../mutants/M*.diff; runs: ../logs/.

import Testing
import ZTronLPCore
@testable import ZTronLPCore

@Suite("PRE-10.1 review: gaps")
struct PRE101GapTests {
    private static func workspace(_ lp: CompiledLP) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.slackColumns]))
    }

    /// One column in one row, cost `cost`, bounds `[xl, xu]`.
    private static func oneColumn(cost: Double, xl: Double = 0, xu: Double = 1) -> CompiledLP {
        let a = SparseCSC(rows: 1, cols: 1, colStart: [0, 1], rowIndex: [0], values: [1])
        return CompiledLP(a: a, c: [cost], xl: [xl], xu: [xu], rl: [0], ru: [5])
    }

    /// Kills M1 (a tolerance on the cost): a cost that is small is a cost. "No tolerance".
    @Test func aSmallCostIsACost() {
        for cost in [1e-12, -1e-12, 1e-300, 5e-324] {
            #expect(!Self.workspace(Self.oneColumn(cost: cost)).isSlackSingleton(column: 0), "cost \(cost)")
        }
    }

    /// Kills M2 (a NaN entry not counted) and M3 (a non-finite entry skipped): a column with a
    /// finite entry in one active row and a NaN or an infinite entry in another is no slack,
    /// in either order of the rows.
    @Test func aNonFiniteEntryBesideAFiniteOneIsNoSlack() {
        for bad in [Double.nan, .infinity, -.infinity] {
            for values in [[bad, 1.0], [1.0, bad]] {
                let a = SparseCSC(rows: 2, cols: 1, colStart: [0, 2], rowIndex: [0, 1], values: values)
                let lp = CompiledLP(a: a, c: [0], xl: [0], xu: [1], rl: [0, 0], ru: [5, 5])
                #expect(!Self.workspace(lp).isSlackSingleton(column: 0), "values \(values)")
            }
        }
    }

    /// Kills M4 (a tolerance on the entry): an entry that is small is an entry, so a column
    /// with 1e-300 in one row and 1 in another is in two rows.
    @Test func aSmallEntryIsAnEntry() {
        for tiny in [1e-14, 1e-300, 5e-324] {
            let a = SparseCSC(rows: 2, cols: 1, colStart: [0, 2], rowIndex: [0, 1], values: [tiny, 1])
            let lp = CompiledLP(a: a, c: [0], xl: [0], xu: [1], rl: [0, 0], ru: [5, 5])
            let ws = Self.workspace(lp)
            #expect(!ws.isSlackSingleton(column: 0), "entry \(tiny)")
            // And alone it is the slack's coefficient.
            let alone = SparseCSC(rows: 1, cols: 1, colStart: [0, 1], rowIndex: [0], values: [tiny])
            let one = CompiledLP(a: alone, c: [0], xl: [0], xu: [1], rl: [0], ru: [5])
            #expect(Self.workspace(one).slackEntry(column: 0)?.coefficient == tiny, "entry \(tiny)")
        }
    }

    /// Kills M5 (bounds that cross refused) and M6 (a free column refused): the step's
    /// decision, "the column's bounds are no part of it", for infinite and crossed bounds.
    @Test func theBoundsAreNoPartOfASlack() {
        let cases: [(Double, Double)] = [
            (-.infinity, .infinity), (-.infinity, 0), (0, .infinity), (1, 0), (.infinity, .infinity),
        ]
        for (xl, xu) in cases {
            #expect(Self.workspace(Self.oneColumn(cost: 0, xl: xl, xu: xu)).isSlackSingleton(column: 0), "[\(xl), \(xu)]")
        }
    }
}
