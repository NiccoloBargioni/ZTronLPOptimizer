// Review of PRE-16.4 (`reducePrimal` with rule P8's merges): gap tests. Each passes on the
// code as built and fails on a mutant in the review's `mutants/` folder.

import Testing
import ZTronLPCore
@testable import ZTronLPCore          // `PresolveWorkspace` is internal

@Suite struct ReviewPRE164GapTests {
    private static let withDuplicateColumns = Presolve.Options(
        rules: Presolve.Options.Rules.v01.union([.duplicateColumns]))

    private static func mergeSteps(_ steps: [Presolve.Step]) -> [(kept: Int, removed: Int, ratio: Double)] {
        steps.compactMap { step in
            if case .mergedColumn(let kept, let removed, let ratio, _, _, _, _) = step { return (kept, removed, ratio) }
            return nil
        }
    }

    /// A chain: P8 merges (1, 2) with ratio 2; the merged column's row `x1 + 2·x2 ≤ 10` is then a
    /// singleton row (rule P2) and goes, after which columns 0 and 1 are proportional (ratio
    /// 0.5) and P8 merges (0, 1): the removed column of the second merge is the kept column of
    /// the first. The point (3, 1, 2, 1) reduces to z' = 3 + 0.5·(1 + 2·2) = 5.5 beside x3 = 1;
    /// taken in the reverse order it would be 3 + 0.5·1 = 3.5. The reduced point reads the
    /// objective and the rows the point reads.
    @Test func aChainOfMergesReducesInTheOrderRecorded() {
        let lp = denseLP(
            rows: [[2, 1, 2, 1], [4, 2, 4, -1], [0, 1, 2, 0]], rl: [1, -.infinity, -.infinity], ru: [.infinity, 40, 10],
            c: [2, 1, 2, 1], xl: [0, 0, 1, 0], xu: [10, 4, 6, 5])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.withDuplicateColumns)
        #expect(workspace.runPasses(stop: { false }) == nil)
        let merges = Self.mergeSteps(workspace.steps)
        #expect(merges.map { [$0.kept, $0.removed] } == [[1, 2], [0, 1]], "\(merges)")
        let pre = workspace.assemble()
        #expect(pre.columnOrigin == [0, 3], "\(pre.columnOrigin)")
        let x: [Double] = [3, 1, 2, 1]
        let reduced = pre.reducePrimal(x)
        #expect(reduced == [5.5, 1], "\(reduced)")
        #expect(abs(pre.reduced.objective(at: reduced) - lp.objective(at: x)) <= 1e-12)
        let before = lp.maxViolation(at: x)
        let after = pre.reduced.maxViolation(at: reduced)
        #expect(after.rows <= before.rows + 1e-12 && after.bounds <= before.bounds + 1e-12, "\(after) against \(before)")
    }

    /// A negative ratio, by hand: columns (1, 2) and (−2, −4) (ratio −2), costs 1 and −2.
    /// The point (3, 1) reduces to 3 + (−2)·1 = 1, not 5; the objective 3·1 + 1·(−2) = 1 is the
    /// reduced one, 1·1.
    @Test func aNegativeRatioReducesWithItsSign() {
        let lp = denseLP(
            rows: [[1, -2], [2, -4]], rl: [-10, -.infinity], ru: [.infinity, 30], c: [1, -2], xl: [0, 0], xu: [5, 4])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: [.duplicateColumns]))
        #expect(pre.columnOrigin == [0], "\(pre.columnOrigin)")
        let reduced = pre.reducePrimal([3, 1])
        #expect(reduced == [1], "\(reduced)")
        #expect(pre.reduced.objective(at: reduced) == lp.objective(at: [3, 1]))
    }
}
