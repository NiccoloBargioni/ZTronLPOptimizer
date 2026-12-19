// Review of PRE-14.3 (dual postsolve of rule P7): findings, as tests that fail on the code
// as it stands. Compiles inside Tests/ZTronLPCoreTests.

import Testing
@testable import ZTronLPCore

@Suite("PRE-14.3 review findings")
struct PRE143ReviewFindingTests {
    /// Low (wording). The doc comment of `expandDual` says: "The reduced cost of every
    /// column is the same either way for an exact pair, so the steps undone later read
    /// what they would have read." In doubles it is not: `fl(fl(y/λ)·λ)` need not be y.
    /// Exact pair `x + y ≥ 1`, `10x + 10y ≥ 30` (every entry an exact multiple, λ = 10),
    /// x, y in [0, 10], costs c = (y₀, y₀) with y₀ = 3.1105351684147062: the reduced
    /// problem has the row `x + y ≥ 3`, the optimum (3, 0) and the dual y₀, every reduced
    /// cost exactly 0. Postsolved, the dual is y₀/10 on row 1, and the reduced costs of the
    /// original problem are c − fl(y₀/10)·10 = −4.44e-16, not 0. (The doc comment of
    /// `duplicateDualGoesToRemoved` has it right: "the rounding of y/λ adds at most 0.89
    /// units".) What should hold, if the sentence stays: the reduced costs agree exactly.
    @Test func theReducedCostsOfAnExactPairAgreeAfterTheDualMoves() {
        let y0 = 3.1105351684147062
        let lp = denseLP(
            rows: [[1, 1], [10, 10]], rl: [1, 30], ru: [inf, inf], c: [y0, y0], xl: [0, 0], xu: [10, 10])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full,
            options: Presolve.Options(rules: Presolve.Options.Rules.v01.union(.duplicateRows)))
        guard workspace.runPasses(stop: { false }) == nil else {
            Issue.record("declared infeasible")
            return
        }
        let pre = workspace.assemble()
        #expect(pre.rowOrigin == [0] && pre.reduced.rl == [3])
        let reducedD = Array(pre.reduced.reducedCosts(forDuals: [y0]).prefix(2))  // the columns, not the logicals
        let full = pre.expandDual([y0])
        #expect(full[0] == 0 && full[1] == y0 / 10, "duals \(full)")
        let fullD = Array(lp.reducedCosts(forDuals: full).prefix(2))
        #expect(reducedD == [0, 0], "reduced problem: \(reducedD)")
        #expect(fullD == reducedD, "the reduced costs move by the rounding of y/λ: \(fullD) against \(reducedD)")
    }
}
