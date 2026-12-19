// Closing review of group PRE-12 (implied free columns), findings in the core.
// Compiles inside Tests/ZTronLPCoreTests. Red on the code as it stands, on purpose.

import Testing
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct ReviewPRE12GroupCoreFindingTests {
    /// Medium. `isImpliedFree(column:row:coefficient:)` promises that every value the row
    /// leaves the column over the box of the other columns is within τ of the column's
    /// bounds. In doubles, where one unit in the last place of the bound is above τ, the
    /// nearest difference puts the implied bound inside the exact one by more than τ.
    ///
    ///     x + y = 1e15,   0 ≤ y ≤ 0.3,   x ≥ fl(1e15 − 0.3) = 1e15 − 0.25,   x free above
    ///
    /// The residual maximum is 0.3 (the double), exact; the implied lower bound is computed
    /// as fl(1e15 − 0.3) = 1e15 − 0.25, the bound itself. In exact arithmetic x reaches
    /// 1e15 − 0.29999999999999998890 at y = 0.3: 0.05 below its bound, τ = 1e-7. The test
    /// answers true (measured). Engines measured on min −y: presolve on gives y = 0.25,
    /// presolve off y = 0.3, both "optimal" with violation 0 in doubles: no answer worse than
    /// without presolve was seen, because the postsolved double rounds onto the bound.
    /// What should hold: the test refuses this column (outward difference and quotient, as
    /// `LinearPropagator.impliedBounds` rounds them, would give 1e15 − 0.375 and refuse it).
    @Test func aBoundThatTheRowMissesByMoreThanTauInExactArithmeticIsNotImplied() {
        let b = 1e15
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)])
        let lp = CompiledLP(a: a, c: [0, -1], xl: [b - 0.3, 0], xu: [.infinity, 0.3], rl: [b], ru: [b])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        // The exact miss, by an exact two-sum: xl − (b − 0.3) = (xl − b) + 0.3, both exact here.
        let miss = (lp.xl[0] - b) + 0.3
        #expect(miss > workspace.impliedFreeTolerance(coefficient: 1))
        #expect(!workspace.isImpliedFree(column: 0, row: 0), "x ≥ \(lp.xl[0]) is missed by \(miss) at y = 0.3")
    }

    /// Low (the author's open choice of PRE-12.2, wording of a contract). `PlantedColumnKind`
    /// is `CaseIterable`, whose `allCases` promises every case; it lists five of seven. The
    /// exhaustive tests of earlier groups that walk `allCases` (FixtureTests: "every kind
    /// is planted", the subset masks over `allCases`, the tally indexed by
    /// `allCases.firstIndex(of:) ?? 0`) now skip the two new kinds without saying so.
    /// What should hold: `allCases` lists every case (the five-kind default named apart).
    @Test func allCasesListsEveryCase() {
        let every: [PlantedColumnKind] = [
            .slack, .freeSingleton, .dominated, .duplicateProportional, .duplicateDominated,
            .impliedFreeSingleton, .boundedSingleton,
        ]
        #expect(Set(PlantedColumnKind.allCases) == Set(every), "allCases: \(PlantedColumnKind.allCases)")
    }
    /// Low (wording). The doc comment of `impliedFreeSingletonsPostsolveInsideTheirBounds`
    /// (PresolveTests.swift, PRE-12.4, item 1) says "τ is the feasibility tolerance, 1e-9, in
    /// the column's units". τ is `Tolerances.default.primalFeasibility` over max(1, |a|),
    /// and that tolerance is 1e-7: at |a| ≤ 1, τ = 1e-7. The test's own threshold of 1e-9
    /// is stricter than τ and holds because the known point is inside; the comment's number
    /// is not the code's. What should hold: the number the comment gives.
    @Test func theToleranceOfTheImpliedFreeTestIsTheNumberThePRE124CommentGives() {
        let a = SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1.0)])
        let lp = CompiledLP(a: a, c: [0], xl: [0], xu: [1], rl: [0], ru: [1])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        #expect(workspace.impliedFreeTolerance(coefficient: 1) == 1e-9, "τ = \(workspace.impliedFreeTolerance(coefficient: 1))")
    }
}
