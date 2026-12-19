// Rule P6 of the presolve (free column singletons, group PRE-11 of specification v0.2) as the
// simplex meets it. Written before the repair of the finding of PRE-11.2 (a cost that is 0
// in exact arithmetic is written as its rounding, the presolve records the column as
// improving forever, and the simplex returned that record as "unbounded" unchecked), and
// before the rule joined the default rules (PRE-11.6). On the code without the rule among
// the defaults these tests pass; on the step-6 kit without the repairs they fail
// (`verification/implementation/handoff/redgreen-pre11/repair/engine-red-step6.log`). The
// rule's own tests are in ZTronLPCoreTests/PresolveTests.swift; the open findings in
// ZTronLPCoreTests/PresolveReviewFindingTests.swift.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct FreeColumnSingletonsEngineTests {
    /// The author's test, as its report of PRE-11.6 has it (kept out of the suites there
    /// because it failed with the kit, for both methods).
    ///
    ///     min x + t    3x + 3t = 6    x ≤ 5 (no lower bound), t free
    ///
    /// On the row t = 2 − x and the objective is 2 at every feasible point: the problem has
    /// an optimum and nothing improves forever.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aProblemWhoseObjectiveIsConstantIsNotUnbounded(_ method: Simplex.Method) async throws {
        let inf = Double.infinity
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 3.0), (row: 0, col: 1, value: 3.0)])
        let lp = CompiledLP(a: a, c: [1, 1], xl: [-inf, -inf], xu: [5, inf], rl: [6], ru: [6])
        let analysis = try await Simplex(method).solve(lp)
        #expect(analysis.status == .optimal && analysis.objectiveValue == 2)
    }

    /// The planted family of PRE-11 (100 instances, four planted free singletons each, built
    /// as `PresolveTests.freeInstance` builds them): every instance has a known optimal
    /// point. The simplex with its default presolve answers optimal with that objective. On
    /// the step-6 kit without the repairs 9 of the 100 are answered "unbounded" (the
    /// author's count: seeds 0, 2, 22, 27, 37, 46, 66, 72, 95).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func noPlantedProblemWithFreeSingletonsIsAnsweredUnbounded(_ method: Simplex.Method) async throws {
        for seed in UInt64(0)..<100 {
            var base = ConstructedOptions()
            base.degenerate = seed % 5 == 1
            base.freeColumns = seed % 5 == 2
            base.rangeRows = seed % 5 == 3
            base.maximize = seed % 5 == 4
            let constructed = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: base)
            let planted = InstanceGenerator.planted(constructed, columns: 4, seed: seed, kinds: [.freeSingleton])
            let known = planted.lp.objective(at: planted.primal)
            let analysis = try await Simplex(method).solve(planted.lp)
            #expect(analysis.status == .optimal, "seed \(seed): \(analysis.status)")
            if let value = analysis.objectiveValue {
                #expect(abs(value - known) <= 1e-6 * (1 + abs(known)), "seed \(seed): \(value) for \(known)")
            }
        }
    }
}
