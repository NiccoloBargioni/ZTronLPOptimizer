import Testing
@testable import ZTronLPCore

/// Review of PRE-11.2, finding F1 (high): a cost that the reduction of rule P6 should leave at
/// 0 comes out as its rounding, and the rules that read a cost's sign then claim that a
/// column improves forever on a problem that has an optimum.
///
///     min x + t    3x + 3t = 6    x ≤ 5 (no lower bound), t free
///
/// On the row t = 2 − x and the objective is 2 at every feasible point: an optimum exists and
/// no column improves forever. P6 writes c_x = 1 − fl(1/3)·3 = 2⁻⁵⁴, x is left in no row
/// with a positive cost and xl = −∞, and rule 4 (or P4) records `unboundedColumn = 0`, the
/// claim the simplex turns into the status `.unbounded` (`Simplex.swift`, the use of
/// `unboundedColumnRay()`). Red on the code as it stands: `unboundedColumn` is 0.
@Suite struct FreeSingletonRoundingCostFindingTests {
    private static func lp() -> CompiledLP {
        let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [3, 3])
        return CompiledLP(a: a, c: [1, 1], xl: [-.infinity, -.infinity], xu: [5, .infinity], rl: [6], ru: [6])
    }

    @Test func aCostThatIsZeroInExactArithmeticDoesNotMakeAColumnImproveForever() {
        for rules: Presolve.Options.Rules in [
            [.freeColumnSingletons, .emptyColumns], [.freeColumnSingletons, .dominatedColumns],
            Presolve.Options.Rules.all.union(.freeColumnSingletons),
        ] {
            let pre = Presolve.run(Self.lp(), options: .init(rules: rules))
            #expect(pre.unboundedColumn == nil, "rules \(rules.rawValue): column \(String(describing: pre.unboundedColumn)) recorded as improving forever; the optimum is 2")
        }
    }

    /// The same model scaled: entries 7, cost of t 1 (q = fl(1/7)), x ≤ 5, b = 14. The
    /// exact reduced cost of x is 0 again; any nonzero cost written there is rounding.
    @Test func aCostThatIsZeroInExactArithmeticIsWrittenAsZero() {
        for (entry, cost) in [(3.0, 1.0), (7.0, 1.0), (3.0, 0.1), (10.0, 0.3)] {
            let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [entry, entry])
            let lp = CompiledLP(a: a, c: [cost, cost], xl: [-.infinity, -.infinity], xu: [5, .infinity], rl: [2 * entry], ru: [2 * entry])
            let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons, .emptyColumns]))
            #expect(pre.unboundedColumn == nil, "entry \(entry), cost \(cost)")
        }
    }
}
