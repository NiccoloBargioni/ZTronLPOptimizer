import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

// Runs of the interior point that close their complementarity while a residual is still
// large (finding A3-03).
//
// On an ill-conditioned system with free columns and large costs the Newton steps lose their
// accuracy and the primal residual grows from 2e-8 to 5e-2 while μ falls below 1e-10. That is
// a failure of the method, not a fact about the problem: these models are feasible and
// bounded, with the single optimum x = (1, …, 1). An infeasible model ends its run the same
// way, and the iteration cannot tell the two apart; the simplex can.

/// min s·cᵀx subject to H·x = H·1 with free columns, H the Hilbert matrix of the given order.
private func hilbertFree(order: Int, costScale: Double) -> (lp: CompiledLP, optimum: Double) {
    let instance = InstanceGenerator.hilbert(order: order, form: .equalityFree)
    let base = instance.lp
    let lp = CompiledLP(
        a: base.a, c: base.c.map { $0 * costScale }, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru)
    return (lp, instance.objective * costScale)
}

private let notConverging: [(order: Int, costScale: Double)] = [(6, 1e8), (6, 1e6), (7, 1e6)]

@Suite struct NonConvergenceTests {
    /// The oracle: x = 1 satisfies every row exactly.
    @Test func theModelsAreFeasible() {
        for (order, scale) in notConverging {
            let lp = hilbertFree(order: order, costScale: scale).lp
            let violation = lp.maxViolation(at: [Double](repeating: 1, count: order))
            #expect(violation.bounds == 0 && violation.rows == 0)
        }
    }

    /// With crossover the simplex finishes from the last iterate and reaches the optimum.
    @Test func theSimplexFinishesWhatTheIterationCouldNot() async throws {
        for (order, scale) in notConverging {
            let (lp, optimum) = hilbertFree(order: order, costScale: scale)
            for presolve in [true, false] {
                let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
                let label = "order \(order), costs × \(scale), presolve \(presolve)"
                #expect(analysis.status == .optimal, "\(label): \(analysis.status)")
                #expect(analysis.crossover?.status == .optimal, "\(label)")
                #expect(analysis.warnings.contains { $0.contains("did not converge") }, "\(label): \(analysis.warnings)")
                guard let x = analysis.primal, let objective = analysis.objectiveValue else { continue }
                for value in x { #expect(abs(value - 1) <= 2e-5, "\(label): \(value)") }
                #expect(abs(objective - optimum) <= 1e-9 * optimum, "\(label): \(objective)")
            }
        }
    }

    /// Without crossover the run is a numerical failure that says so. It is not a statement
    /// that the model is infeasible or unbounded.
    @Test func withoutCrossoverTheFailureIsNamed() async throws {
        for (order, scale) in notConverging {
            let lp = hilbertFree(order: order, costScale: scale).lp
            let analysis = try await InteriorPoint(crossover: .none).solve(lp)
            guard case .numericalFailure(let message) = analysis.status else {
                Issue.record("order \(order), costs × \(scale): \(analysis.status)")
                continue
            }
            #expect(message.contains("did not converge"), "\(message)")
        }
    }

    /// An infeasible model ends its run the same way. The simplex decides it too, and its
    /// ray is a certificate: with r = (−1, 1), x + y <= 1 and x + y >= 3 give 0 >= 2.
    @Test func anInfeasibleModelGetsTheVerdictOfTheSimplex() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (0, 1, 1), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [.infinity, .infinity], rl: [-.infinity, 3], ru: [1, .infinity])
        for presolve in [true, false] {
            let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
            #expect(analysis.status == .infeasible, "\(analysis.status)")
            let ray = try #require(analysis.crossover?.dualRay)
            // Both columns appear with coefficient 1 in both rows: Aᵀr = (r0 + r1)·(1, 1).
            #expect(abs(ray[0] + ray[1]) <= 1e-9 && ray[1] > 0, "\(ray)")
            #expect(ray[0] * 1 + ray[1] * 3 > 0)
        }
        let plain = try await InteriorPoint(crossover: .none, presolve: false).solve(lp)
        guard case .numericalFailure = plain.status else {
            Issue.record("without crossover: \(plain.status)")
            return
        }
    }

    /// Controls. A well-conditioned member of the family converges and is not handed over,
    /// whatever the size of its costs; order 8 stalls close to the solution, as before.
    @Test func whatConvergesOrStallsIsUntouched() async throws {
        for scale in [1.0, 1e8] {
            let (lp, optimum) = hilbertFree(order: 3, costScale: scale)
            let analysis = try await InteriorPoint().solve(lp)
            #expect(analysis.status == .optimal)
            #expect(!analysis.warnings.contains { $0.contains("did not converge") || $0.contains("stalled") })
            #expect(abs(try #require(analysis.objectiveValue) - optimum) <= 1e-9 * optimum)
        }
        let stalled = try await InteriorPoint().solve(hilbertFree(order: 8, costScale: 1).lp)
        #expect(stalled.status == .optimal)
        #expect(stalled.warnings.contains { $0.contains("stalled") })
        #expect(!stalled.warnings.contains { $0.contains("did not converge") })
    }
}
