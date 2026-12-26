import Testing
import ZTronLPCore
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

/// What the conclusion on kept factors (specification v0.2 §5.11, rows SPX-04.7 to SPX-04.9)
/// leaves open in the cut loop, as a test that fails on purpose.
@Suite struct CutLoopConclusionFindingTests {
    /// Seen in `CutLoop.resolve` (`Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, line
    /// 124), which builds its own `Simplex(.dual, presolve: false)` for the re-solve of each
    /// round: that engine concludes as the default says, `.onKeptFactors`, whatever
    /// `conclusion` the engine of the search names. Input: K5 as ten rows `x_i + x_j ≤ 1` over
    /// five binaries, maximizing their sum (`CliqueCutTests.k5`), searched with the default
    /// cuts, deterministic, by `Simplex(.dual, conclusion: .afterRefactoring)`. What should
    /// hold: a search whose engine names `.afterRefactoring` is the search of before steps
    /// SPX-04.7 and SPX-04.8, to the bit, and so gives the fingerprint recorded before them
    /// (the value `k5|default` of `CliqueCutTests.before` had until step SPX-04.9; its root
    /// bound after the rounds ends in `…b2b9`). What the search gives: the same nodes,
    /// iterations, point and counts, and a root bound after the rounds one unit in the last
    /// place higher (`…b2ba`, 1.0000000154…): the bound of a round is that of a re-solve
    /// concluded on kept factors. A caller cannot ask a search with cuts for the old
    /// conclusion: `Simplex.conclusion` reaches the node LPs and the root LP and not the
    /// re-solves of the cut loop, and `Cuts` has no switch for it. (The same engine, the
    /// search's own solve before the loop for an engine whose state is no basis, is built at
    /// `BranchAndBound.swift`, line 641.)
    @Test func aSearchWithCutsWhoseEngineConcludesAfterRefactoringIsTheSearchOfBeforeTheSteps() async throws {
        let recorded =
            #"optimal n1 i5 x2ec4fd9252be94f r4 s[32, 0, 0] a[4, 0, 0] k1 b["4004000000000000", "3ff000000101b2b9"] ci9 g2"#
        let answer = try await BranchAndBound(
            engine: Simplex(.dual, conclusion: .afterRefactoring), cuts: .default, deterministic: true
        ).solve(CliqueCutTests.k5())
        #expect(CliqueCutTests.fingerprint(answer) == recorded, "\(CliqueCutTests.fingerprint(answer))")
    }
}
