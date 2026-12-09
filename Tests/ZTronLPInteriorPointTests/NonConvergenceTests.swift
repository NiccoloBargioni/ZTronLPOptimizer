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
    /// The oracle: x = 1 meets every row to the row's rounding floor. Not exactly: the
    /// generator's b is the plain column-order sum of the row's stored coefficients, so x = 1
    /// met it exactly only as long as the measure summed the rows the same way. Summed exactly,
    /// as the record's measure does since the fix cycle of the closing review of group STB-04
    /// (A3), x = 1 misses a row by up to 3.1e-16 (4.4e-16 once the activity is rounded) at a
    /// floor of 1.8e-15, at orders 6 and 7 (computed with exact rational arithmetic).
    @Test func theModelsAreFeasible() {
        for (order, scale) in notConverging() {
            let lp = hilbertFree(order: order, costScale: scale).lp
            let x = [Double](repeating: 1, count: order)
            let violation = lp.maxViolation(at: x)
            let floors = lp.roundingFloors(at: x)
            #expect(violation.bounds == 0 && violation.rows <= (floors.max() ?? 0))
            let activity = lp.compensatedRowActivity(at: x)
            for i in 0..<lp.m {
                #expect(
                    abs(activity[i] - lp.rl[i]) <= floors[i] && lp.rl[i] == lp.ru[i],
                    "order \(order), row \(i): \(activity[i]) against \(lp.rl[i]), the floor is \(floors[i])")
            }
        }
    }

    /// With crossover the simplex finishes from the last iterate and reaches the optimum.
    @Test func theSimplexFinishesWhatTheIterationCouldNot() async throws {
        do {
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

/// x + y <= 1 and x + y >= 3 over x, y >= 0 (infeasible), and min −x − y subject to
/// x − y <= 1, y − x <= 2 (unbounded along (1, 1)).
private func twoByTwo(c: [Double], rows: [[Double]], rl: [Double], ru: [Double]) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() { entries.append((i, j, v)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: 2, cols: 2, entries), c: c, xl: [0, 0], xu: [.infinity, .infinity],
        rl: rl, ru: ru)
}

@Suite struct NonConvergenceVerdictTests {
    let infeasible = twoByTwo(c: [1, 1], rows: [[1, 1], [1, 1]], rl: [-.infinity, 3], ru: [1, .infinity])
    let unbounded = twoByTwo(c: [-1, -1], rows: [[1, -1], [-1, 1]], rl: [-.infinity, -.infinity], ru: [1, 2])
    let cap = SolveStatus.noSolution(stoppedBy: .iterationLimit)

    /// The simplex proves it: r0·(x + y <= 1) + r1·(x + y >= 3) with r0 <= 0 < r1 and r0 + r1 <= 0.
    @Test func anInfeasibleModelIsProvenInfeasible() async throws {
        let analysis = try await InteriorPoint(presolve: false).solve(infeasible)
        #expect(analysis.status == .infeasible || analysis.status == cap, "\(analysis.status)")
        guard analysis.status == .infeasible else { return }
        let ray = try #require(analysis.crossover?.dualRay)
        // r0 <= 0 leans on x + y <= 1, r1 > 0 on x + y >= 3; (r0 + r1)·(1, 1) must not lean on
        // the missing upper bounds of x and y; the value r0·1 + r1·3 must be positive.
        #expect(
            ray.count == 2 && ray[0] <= 0 && ray[1] > 0 && ray[0] + ray[1] <= 1e-9 * ray[1]
                && ray[0] + 3 * ray[1] > 0, "\(ray)")
    }

    @Test func anUnboundedModelGetsARay() async throws {
        let analysis = try await InteriorPoint(presolve: false).solve(unbounded)
        #expect(analysis.status == .unbounded || analysis.status == cap, "\(analysis.status)")
        guard analysis.status == .unbounded else { return }
        let ray = try #require(analysis.crossover?.primalRay)
        #expect(ray.count == 2 && ray[0] > 0 && abs(ray[0] - ray[1]) <= 1e-9 * ray[0], "\(ray)")
    }

    /// Without crossover there is no engine to ask: a run that did not converge is reported
    /// as that, not as a status of the model.
    @Test func withoutCrossoverNothingIsClaimed() async throws {
        for lp in [infeasible, unbounded] {
            let analysis = try await InteriorPoint(crossover: .none, presolve: false).solve(lp)
            #expect(!analysis.status.hasSolution)
            if case .numericalFailure(let message) = analysis.status {
                #expect(message.contains("did not converge"), "\(message)")
            } else {
                #expect(analysis.status == cap, "\(analysis.status)")
            }
        }
    }
}
