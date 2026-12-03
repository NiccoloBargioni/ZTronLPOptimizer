import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

// Runs of the interior point that close their complementarity while a residual is still
// large (finding A3-03). That is a failure of the method on an ill-conditioned system, not a
// fact about the problem: these models are feasible and bounded, with the single solution
// x = (1, …, 1). An infeasible model ends its run the same way; the iteration cannot tell the
// two apart, and the simplex can.

/// min s·cᵀx subject to H·x = H·1 with free columns, H the Hilbert matrix of the given order.
private func hilbertFree(order: Int, costScale: Double) -> (lp: CompiledLP, optimum: Double) {
    let instance = InstanceGenerator.hilbert(order: order, form: .equalityFree)
    let base = instance.lp
    let lp = CompiledLP(
        a: base.a, c: base.c.map { $0 * costScale }, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru)
    return (lp, instance.objective * costScale)
}

/// The first is the instance of the finding.
private func notConverging() -> [(order: Int, costScale: Double)] { [(6, 1e8), (6, 1e6), (7, 1e6)] }

@Suite struct NonConvergenceTests {
    /// The oracle: x = 1 satisfies every row exactly.
    @Test func theModelsAreFeasible() {
        for (order, scale) in notConverging() {
            let lp = hilbertFree(order: order, costScale: scale).lp
            let violation = lp.maxViolation(at: [Double](repeating: 1, count: order))
            #expect(violation.bounds == 0 && violation.rows == 0)
        }
    }

    /// With crossover the simplex finishes from the last iterate and reaches the optimum.
    @Test func theSimplexFinishesWhatTheIterationCouldNot() async throws {
        await withKnownIssue("A3-03: InteriorPoint() answers .infeasibleOrUnbounded on a feasible bounded model") {
            for (order, scale) in notConverging() {
                let (lp, optimum) = hilbertFree(order: order, costScale: scale)
                for presolve in [true, false] {
                    let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
                    let label = "order \(order), costs × \(scale), presolve \(presolve)"
                    #expect(analysis.status == .optimal, "\(label): \(analysis.status)")
                    #expect(analysis.crossover?.status == .optimal, "\(label)")
                    #expect(
                        analysis.warnings.contains { $0.contains("did not converge") || $0.contains("stalled") },
                        "\(label): \(analysis.warnings)")
                    if order == 6, scale == 1e8 {
                        #expect(analysis.warnings.contains { $0.contains("did not converge") }, "\(label): \(analysis.warnings)")
                    }
                    guard let x = analysis.primal, let objective = analysis.objectiveValue else { continue }
                    for value in x { #expect(abs(value - 1) <= 2e-5, "\(label): \(value)") }
                    #expect(abs(objective - optimum) <= 1e-8 * optimum, "\(label): \(objective)")
                }
            }
        }
    }

    /// Controls. A well-conditioned member of the family is solved whatever the size of its
    /// costs; order 8 stalls close to the solution and the simplex finishes, as before.
    @Test func whatConvergesOrStallsIsUntouched() async throws {
        let (plain, plainOptimum) = hilbertFree(order: 3, costScale: 1)
        let converged = try await InteriorPoint().solve(plain)
        #expect(converged.status == .optimal)
        #expect(!converged.warnings.contains { $0.contains("did not converge") || $0.contains("stalled") })
        #expect(abs(try #require(converged.objectiveValue) - plainOptimum) <= 1e-9 * plainOptimum)

        let (costly, costlyOptimum) = hilbertFree(order: 3, costScale: 1e8)
        let scaled = try await InteriorPoint().solve(costly)
        #expect(scaled.status == .optimal, "\(scaled.status)")
        #expect(abs(try #require(scaled.objectiveValue) - costlyOptimum) <= 1e-9 * costlyOptimum)

        let stalled = try await InteriorPoint().solve(hilbertFree(order: 8, costScale: 1).lp)
        #expect(stalled.status == .optimal)
        #expect(stalled.warnings.contains { $0.contains("stalled") })
        #expect(!stalled.warnings.contains { $0.contains("did not converge") })
    }
}
