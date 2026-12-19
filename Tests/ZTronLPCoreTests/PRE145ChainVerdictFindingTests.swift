import Testing
import ZTronLPCore
@testable import ZTronLPCore

/// Review of PRE-14.5, finding 1: a chain of merges gives the verdict "infeasible" on a
/// problem that has a point satisfying every row exactly.
///
///     row 0:   1e6·x + 1e6·y        in [−1, 1]
///     row 1:      x + (1 − 5e-11)y  ≤ 5e-7            (λ = 1e-6, a near multiple of row 0)
///     row 2:   2e6·x + 2e6·y        ≥ 1.000002        (λ = 2, an exact multiple of row 0)
///     x in [−1, 1], y in [0, 1]; feasibility tolerance 1e-7 (the default)
///
/// Row 1 merges first (E = 5e-11 ≤ removalTolerance = 1e-7): row 0 takes the upper end
/// 5e-7/1e-6 = 0.5. Row 2 then meets that end with its lower end 0.500001: a gap of 1e-6
/// against the tolerance 1e-7 and E/|λ| = 0 of row 2 alone, and the run ends as
/// infeasible. But the end 0.5 is row 1's, and row 1 is x + y ≤ 5e-7 + 5e-11·y, not
/// x + y ≤ 5e-7: the verdict leaves out row 1's E/|λ1| = 5e-5. The point y = 1,
/// x = 5.0003e-7 − 1 satisfies all three rows exactly (Fractions over the stored doubles:
/// row 1 by 2e-11, row 2 by 5.8e-5). Rows 1 and 2 alone, with no row 0, are left alone
/// (E = 1e-4 beyond the removal tolerance, not a rounded multiple): the single-pair guard
/// holds, the chain walks round it.
@Suite struct PRE145ChainVerdictFindingTests {
    static let lp = denseLP(
        rows: [[1e6, 1e6], [1, 1 - 5e-11], [2e6, 2e6]],
        rl: [-1, -.infinity, 1.000002], ru: [1, 5e-7, .infinity],
        c: [0, 0], xl: [-1, 0], xu: [1, 1])

    @Test func aChainOfMergesIsNotInfeasibleWhereAPointSatisfiesEveryRow() {
        var workspace = PresolveWorkspace(
            Self.lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateRows]))
        let verdict = workspace.runPasses(stop: { false })
        #expect(verdict == nil, "declared infeasible: \(String(describing: verdict))")
    }

    @Test func theSameRowsWithoutTheHubAreLeftAlone() {
        let lp = denseLP(
            rows: [[1, 1 - 5e-11], [2e6, 2e6]], rl: [-.infinity, 1.000002], ru: [5e-7, .infinity],
            c: [0, 0], xl: [-1, 0], xu: [1, 1])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateRows]))
        #expect(workspace.runPasses(stop: { false }) == nil)
    }
}
