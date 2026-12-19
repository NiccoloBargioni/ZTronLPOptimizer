import Testing
import ZTronLPCore
import ZTronLPTestSupport

/// Gaps of PRE-14.4 (review): a removed row that is an equation of the original problem
/// and supplies the end the merged row is nonbasic at. No hand pair of
/// `duplicateRowsPostsolveTheBasis` has one, and the planted part does not assert the way
/// back (`reduceBasis`), it prints it.
@Suite struct PRE144GapTests {
    /// Kept `x + y ≥ 1`, removed `2x + 2y = 6`, x, y in [0, 10]: merged [3, 3], both ends
    /// from the removed row. The reduced logical `.fixed` goes to the removed row, `.fixed`
    /// (the original row is an equation), the kept logical is basic, and `reduceBasis`
    /// gives the reduced basis back.
    @Test func aRemovedEquationThatSuppliesTheEndIsFixedAndReducesBack() {
        let inf = Double.infinity
        let lp = denseLP(rows: [[1, 1], [2, 2]], rl: [1, 6], ru: [inf, 6], c: [1, 2], xl: [0, 0], xu: [10, 10])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: [.duplicateRows]))
        #expect(pre.rowOrigin == [0] && pre.columnOrigin == [0, 1])
        guard pre.rowOrigin == [0], pre.columnOrigin == [0, 1] else { return }
        #expect(pre.reduced.rl == [3] && pre.reduced.ru == [3], "[\(pre.reduced.rl), \(pre.reduced.ru)]")
        let reduced = Basis(status: [.basic, .atLower, .fixed], basic: [0])
        let expanded = pre.expandBasis(reduced)
        #expect(expanded.status == [.basic, .atLower, .basic, .fixed], "\(expanded.status)")
        #expect(pre.reduceBasis(expanded) == reduced, "back \(pre.reduceBasis(expanded).status)")
    }
}
