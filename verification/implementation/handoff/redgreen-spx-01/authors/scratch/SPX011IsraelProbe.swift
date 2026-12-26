import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// Scratch probe of step SPX-01.1, in no kit: the run of
/// `demonstration_onIsraelTheStallPerturbationComesAfterPivot1100` with the hook at 1,400.
@Suite struct SPX011IsraelProbe {
    @Test func theRunWithTheHookAt1400() async throws {
        let lp = try NetlibFixtures.load("israel")
        let strategy = Simplex(.dual, perturbation: .onStall, presolve: false, scaling: .none)
        let run = try await DualPhaseOneTests.dualRun(lp, strategy, phaseOneIterationLimit: 1_400)
        let a = run.analysis
        print(
            "SPX011ISRAEL status \(a.status) objective \(String(describing: a.objectiveValue)) phase1 \(a.phase1Iterations) iterations \(a.iterations) factorizations \(a.refactorizations) installs \(run.installs)")
    }
}
