import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// What group STB-06 found beside its rows (specification v0.2 §4.6): a suite of its own, each
// test failing on the code as it stands, with no known-issue wrapper, asserting what should
// hold. Nothing is repaired here.

@Suite struct StartPerturbationFindingTests {
    /// FINDING (the row of STB-06.2, read with costs that are not 0). "An assignment LP with
    /// equal costs has `startPerturbations == 1` before its first pivot." At the all-logical
    /// basis the reduced costs are the costs, so the share of zero reduced costs is the share
    /// of columns whose cost is 0: with every cost 1 it is 0 of 64, and the rule of the same
    /// row (above 0.30) does not perturb. The run is the one of `.onStall`, 36 iterations;
    /// with the costs perturbed from the start (`.always`) it takes 12. The start is
    /// degenerate in ties, not in zeros: every ratio of the first ratio test is 1, and the
    /// zeros appear with the first pivot. The gap grows with the order: at 20, 40, 60 and 80
    /// the run takes 210, 820, 1,830 and 3,240 iterations under `.automatic`, `.onStall` and
    /// `.off` alike, and 35, 84, 126 and 157 under `.always`.
    @Test func anAssignmentLPWithEqualCostsOfOneIsPerturbedAtOnce() async throws {
        let equal = StartPerturbationTests.assignment(8) { _, _ in 1 }
        let run = try await StartPerturbationTests.run(equal, iterationLimit: 0)
        #expect(run.starts == 1, "the count is \(run.starts) with every cost 1")
    }
}
