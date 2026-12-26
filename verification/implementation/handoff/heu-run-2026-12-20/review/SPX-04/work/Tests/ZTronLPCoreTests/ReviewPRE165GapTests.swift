// Review of PRE-16.5: gap tests (green on the step's code, red on a mutant in `mutants/`).

import Testing
import ZTronLPCore

@Suite struct ReviewPRE165GapTests {
    static let p8 = Presolve.Options(rules: [.duplicateColumns])

    /// Columns A = (1, 3) in [1, 10] and B = 2·A in [0.5, 4], costs in the ratio: z in [2, 18].
    /// A `.fixed` z on that range (what a later step may write) with the point at 18, the
    /// upper end: both columns nonbasic at their upper bounds, where the point puts them.
    /// Mutant `fixed-on-a-range.diff` (the `.upperEnd` test dropped) puts both at lower.
    @Test func aFixedMergedColumnOnARangeTakesTheEndThePointIsAt() {
        let lp = denseLP(
            rows: [[1, 2], [3, 6]], rl: [-50, -.infinity], ru: [.infinity, 200], c: [3, 6], xl: [1, 0.5], xu: [10, 4])
        let pre = Presolve.run(lp, options: Self.p8)
        #expect(pre.columnOrigin == [0] && pre.reduced.xl == [2] && pre.reduced.xu == [18], "\(pre.columnOrigin)")
        let reduced = Basis(status: [.fixed, .basic, .basic], basic: [1, 2])
        let x = pre.expandPrimal([18])
        #expect(x == [10, 4])
        for expanded in [pre.expandBasis(reduced, primal: [18]), pre.expandBasis(reduced, duals: [0, 0], primal: [18])] {
            #expect(Array(expanded.status[0..<2]) == [.atUpper, .atUpper], "\(expanded.status)")
        }
    }

    /// A = (1, 3) in (−∞, 10], B = 2·A in [0.5, 4]: z in (−∞, 18]. A basis of the problem as
    /// given with both at lower (A's lower bound does not exist) reduces to a status the
    /// reduced column can hold: `.atUpper`, its one finite bound. Mutant
    /// `reduce-lower-end-finite.diff` (the `range.lower.isFinite` test dropped) gives `.atLower`
    /// on a lower bound of −∞.
    @Test func aReducedMergedColumnIsNotPutOnAnInfiniteEnd() {
        let lp = denseLP(
            rows: [[1, 2], [3, 6]], rl: [-50, -.infinity], ru: [.infinity, 200], c: [3, 6], xl: [-.infinity, 0.5],
            xu: [10, 4])
        let pre = Presolve.run(lp, options: Self.p8)
        #expect(pre.columnOrigin == [0] && pre.reduced.xl == [-.infinity] && pre.reduced.xu == [18], "\(pre.columnOrigin) \(pre.reduced.xl) \(pre.reduced.xu)")
        let original = Basis(status: [.atLower, .atLower, .basic, .basic], basic: [2, 3])
        let back = pre.reduceBasis(original)
        #expect(back.status[0] == .atUpper, "\(back.status)")
    }
}
