// Rule P6 of the presolve (free column singletons, group PRE-11 of specification v0.2) as the
// interior point meets it. Written before the repair of the finding of PRE-11.2 and before
// the rule joined the default rules (PRE-11.6); see
// ZTronLPSimplexTests/FreeColumnSingletonsEngineTests.swift. The interior point answers
// "unbounded" from the presolve's recorded column, as the simplex did. The run on the step-6
// kit without the repairs is in
// `verification/implementation/handoff/redgreen-pre11/repair/engine-red-step6.log`.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport

@Suite struct FreeColumnSingletonsInteriorPointTests {
    ///     min x + t    3x + 3t = 6    x ≤ 5 (no lower bound), t free
    ///
    /// The objective is 2 at every feasible point: the problem has an optimum.
    @Test func aProblemWhoseObjectiveIsConstantIsNotUnbounded() async throws {
        let inf = Double.infinity
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 3.0), (row: 0, col: 1, value: 3.0)])
        let lp = CompiledLP(a: a, c: [1, 1], xl: [-inf, -inf], xu: [5, inf], rl: [6], ru: [6])
        let answer = try await InteriorPoint().solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        if let value = answer.objectiveValue { #expect(abs(value - 2) <= 1e-6, "\(value)") }
    }

    /// The planted family of PRE-11 (100 instances with a known optimal point each): no
    /// instance is answered "unbounded", and an answer of "optimal" has the known objective.
    @Test func noPlantedProblemWithFreeSingletonsIsAnsweredUnbounded() async throws {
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
            let answer = try await InteriorPoint().solve(planted.lp)
            #expect(answer.status != .unbounded, "seed \(seed): \(answer.status)")
            if answer.status == .optimal, let value = answer.objectiveValue {
                #expect(abs(value - known) <= 1e-5 * (1 + abs(known)), "seed \(seed): \(value) for \(known)")
            }
        }
    }
}
