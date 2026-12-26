import Testing
import ZTronLPCore
import ZTronLPInteriorPoint

// README §2.5 and §4 defect 7: the iterations of the interior point never answer
// `.infeasible` or `.unbounded`. Those statuses come from the simplex that finishes the run
// (with a ray in `analysis.crossover`; `NonConvergenceVerdictTests`) or from presolve (without
// one). A run that reaches `maxIterations` is a limit, and the simplex is not asked.

private let inf = Double.infinity

@Suite struct InteriorPointVerdictSourceTests {
    /// min x subject to x >= 3 with 0 <= x <= 1: presolve turns the row into a bound and finds
    /// it above the upper bound. No iteration runs, no simplex runs, there is no ray.
    @Test func presolveDecidesWithoutACertificate() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, 1)]), c: [1], xl: [0], xu: [1], rl: [3], ru: [inf])
        for crossover in [InteriorPoint.Crossover.lite, .none] {
            let analysis = try await InteriorPoint(crossover: crossover).solve(lp)
            #expect(analysis.status == .infeasible, "\(crossover): \(analysis.status)")
            #expect(analysis.iterations == 0)
            #expect(analysis.crossover == nil)
            #expect(
                analysis.warnings.contains { $0.contains("presolve found the model infeasible") },
                "\(crossover): \(analysis.warnings)")
        }
    }

    /// min −3x − 5y subject to x <= 4, 2y <= 12, 3x + 2y <= 18: optimum −36 at (2, 6).
    @Test func theIterationLimitIsALimitWithEitherSetting() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 2, [(0, 0, 1), (1, 1, 2), (2, 0, 3), (2, 1, 2)]), c: [-3, -5],
            xl: [0, 0], xu: [inf, inf], rl: [-inf, -inf, -inf], ru: [4, 12, 18])
        for crossover in [InteriorPoint.Crossover.lite, .none] {
            let capped = try await InteriorPoint(crossover: crossover, maxIterations: 1, presolve: false).solve(lp)
            #expect(capped.status == .noSolution(stoppedBy: .iterationLimit), "\(crossover): \(capped.status)")
            #expect(capped.iterations == 1)
            #expect(capped.primal == nil)
            // The simplex is not asked.
            #expect(capped.crossover == nil)

            // Control: without the cap the same model is solved.
            let free = try await InteriorPoint(crossover: crossover, presolve: false).solve(lp)
            #expect(free.status == .optimal, "\(crossover): \(free.status)")
            #expect(abs(try #require(free.objectiveValue) + 36) <= 1e-5)
        }
    }
}
