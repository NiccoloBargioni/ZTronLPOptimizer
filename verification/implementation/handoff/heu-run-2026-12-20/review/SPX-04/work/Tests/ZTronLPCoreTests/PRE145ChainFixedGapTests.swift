import Testing
import ZTronLPCore
@testable import ZTronLPCore

/// Review of PRE-14.5, a gap: the chain with a `.fixed` logical. Two merges make a range
/// row an equation, an end from each removed row:
///
///     row 0:    x +  y  in [0, 10]
///     row 1:   2x + 2y  in [−20, 10]   that is x + y in [−10, 5]: the upper end 5
///     row 2:   3x + 3y  in [15, 30]    that is x + y in [5, 10]:  the lower end 5
///
/// The reduced row is x + y = 5, its logical `.fixed`. Without duals, the second merge
/// (lower from row 2, upper "the kept row's", which is row 1's) leaves the kept logical at
/// its upper end, and the first merge hands that to row 1: row 0 basic, row 1 at upper,
/// row 2 basic. `threeCopiesOfARowLeaveOne` never passes a `.fixed` logical; the mutant
/// `chain-fixed.diff` (the `.fixed` to `.atLower`/`.atUpper` conversion of the else branch
/// removed) leaves row 0 `.fixed` on a range at an activity of 5 and is not noticed by
/// `PresolveTests`.
@Suite struct PRE145ChainFixedGapTests {
    @Test func aChainThatMakesAnEquationGivesTheEndToTheRowThatMadeIt() throws {
        let lp = denseLP(
            rows: [[1, 1], [2, 2], [3, 3]], rl: [0, -20, 15], ru: [10, 10, 30],
            c: [1, 0], xl: [0, 0], xu: [10, 10])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateRows]))
        try #require(workspace.runPasses(stop: { false }) == nil)
        let pre = workspace.assemble()
        try #require(pre.rowOrigin == [0] && pre.reduced.rl == [5] && pre.reduced.ru == [5])
        let reduced = Basis(status: [.atLower, .basic, .fixed], basic: [1])
        let expanded = pre.expandBasis(reduced)
        #expect(expanded.status == [.atLower, .basic, .basic, .atUpper, .basic], "\(expanded.status)")
    }
}
