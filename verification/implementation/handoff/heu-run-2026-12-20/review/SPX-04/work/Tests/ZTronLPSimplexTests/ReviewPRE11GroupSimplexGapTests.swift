// Filed by the session on 2026-12-13 as the reviewer wrote it (Fable 5.2 at xhigh effort, the
// closing review of group PRE-11; report and mutants:
// verification/implementation/handoff/review-pre11/group/). Every test passes on the code;
// the session ran each mutant itself (handoff/review-pre11/group/session-mutants.txt).
//
// Closing review of group PRE-11 (2026-12-13). Gaps in the tests of repair B, closed: each
// test passes on the code as the group leaves it and fails on the mutant named beside it
// (mutants/*.diff). Compiles inside pkg/Tests/ZTronLPSimplexTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

private let reviewInf = Double.infinity
private func reviewLP(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double]
) -> CompiledLP {
    var t: [(row: Int, col: Int, value: Double)] = []
    for (i, r) in rows.enumerated() { for (j, v) in r.enumerated() where v != 0 { t.append((row: i, col: j, value: v)) } }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, t), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
}

/// A rest that presolve keeps (two columns, three rows, optimum x = 1, y = 0, objective 1)
/// beside a thin empty column z whose record the ray check refuses.
private func restBesideAThinColumn() -> CompiledLP {
    reviewLP(
        c: [1, 2, -1e-9], rows: [[1, 1, 0], [1, -1, 0], [1, 2, 0]], rl: [1, -1, -reviewInf], ru: [reviewInf, reviewInf, 4],
        xl: [0, 0, 0], xu: [reviewInf, reviewInf, reviewInf])
}

@Suite struct ReviewPRE11GroupSimplexGapTests {
    /// Mutant A (`mutants/A-postsolve-does-not-refuse.diff`): `postsolved` answers
    /// "unbounded" from a record whose ray the check refuses. `Simplex.solve` asks first, so
    /// no test of the engines sees that branch; this is a caller that does not ask.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aCallerOfPostsolvedThatDidNotAskGetsNoUnboundedFromARefusedRecord(_ method: Simplex.Method) async throws {
        let lp = restBesideAThinColumn()
        let strategy = Simplex(method)
        let pre = Presolve.run(lp, tolerances: strategy.tolerances, mode: .full)
        #expect(pre.unboundedColumn == 2)
        try #require(pre.reduced.m > 0 && pre.reduced.n > 0, "presolve settled the model: \(pre.reduced.m)x\(pre.reduced.n)")
        #expect(!Simplex.presolveRayHolds(pre, on: lp, tolerance: strategy.tolerances.dualFeasibility))
        let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
        var engine = SimplexEngine(lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(outcome.status == .optimal)
        #expect(Simplex.presolveRecordIsRefused(for: outcome, presolve: pre, original: lp, tolerance: 1e-7))
        let analysis = Simplex.postsolved(outcome, presolve: pre, original: lp, seconds: 0, warnings: [])
        #expect(analysis.status == .numericalFailure(Simplex.unverifiedPresolveRay), "\(analysis.status)")
        #expect(analysis.primalRay == nil)
        #expect(analysis.objectiveValue == nil && analysis.dual == nil)
        #expect(analysis.warnings.contains(Simplex.unverifiedPresolveRay))
    }

    /// Mutant B (`mutants/B-second-solve-drops-the-warm-start.diff`): the second solve of a
    /// refused record starts from the caller's warm start. Handed the optimal basis of the
    /// problem as given, it takes no iteration; from nothing it takes at least one.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theSecondSolveStartsFromTheCallersWarmStart(_ method: Simplex.Method) async throws {
        let lp = restBesideAThinColumn()
        let cold = try await Simplex(method).solve(lp)
        #expect(cold.status == .optimal && cold.objectiveValue == 1)
        #expect(cold.warnings.contains(Simplex.refusedPresolveRay))
        #expect(cold.iterations > 0, "the model needs no iteration: the test would hold nothing")
        var context = SolveContext()
        context.warmStart = .basis(cold.basis)
        let warm = try await Simplex(method).solve(lp, context: context)
        #expect(warm.status == .optimal && warm.objectiveValue == 1)
        #expect(warm.warnings.contains(Simplex.refusedPresolveRay))
        #expect(warm.iterations == 0, "\(warm.iterations) iterations from the optimal basis")
    }

    /// Mutant C (`mutants/C-simplex-checks-at-the-default-tolerance.diff`): the check of
    /// presolve's ray is made at the caller's dual feasibility tolerance, not at the
    /// default one. `min −c·z`, z ≥ 0: the ray (1) falls by c for each unit.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func presolvesRayIsCheckedAtTheCallersTolerance(_ method: Simplex.Method) async throws {
        func alone(_ c: Double) -> CompiledLP {
            reviewLP(c: [-c], rows: [], rl: [], ru: [], xl: [0], xu: [reviewInf])
        }
        // A fall of 1e-9 passes at 1e-10 and is refused at the default 1e-7.
        var tight = Tolerances.default
        tight.dualFeasibility = 1e-10
        let passes = try await Simplex(method, tolerances: tight).solve(alone(1e-9))
        #expect(passes.status == .unbounded, "\(passes.status)")
        #expect(!passes.warnings.contains(Simplex.refusedPresolveRay), "\(passes.warnings)")
        // The engine's second place: a rest that presolve keeps beside the thin column.
        let beside = try await Simplex(method, tolerances: tight).solve(restBesideAThinColumn())
        #expect(beside.status == .unbounded, "beside a rest: \(beside.status)")
        #expect(!beside.warnings.contains(Simplex.refusedPresolveRay), "beside a rest: \(beside.warnings)")
        // A fall of 1e-5 is refused at 1e-3 and passes at the default.
        var loose = Tolerances.default
        loose.dualFeasibility = 1e-3
        let refused = try await Simplex(method, tolerances: loose).solve(alone(1e-5))
        #expect(refused.warnings.contains(Simplex.refusedPresolveRay), "\(refused.status), \(refused.warnings)")
        #expect(refused.status != .unbounded, "\(refused.status)")
    }

    // MARK: Settled by the repair of the overflow case (2026-12-13)

    // Moved here unchanged from the suite of open findings: finding F1 of the step review of
    // PRE-11.3 as it reached the default answer (matter C of the closing review). Red before
    // the repair (handoff/review-pre11/group/, handoff/redgreen-pre11/overflow/red.log), green
    // since: the engines read the postsolved point and solve again without presolve where a
    // coordinate is not finite (specification v0.2 §7.5).
    // The test asks only where the answer is "optimal". Since the repair that is the primal
    // simplex and the interior point with crossover (the point (1e9, 0)); the dual simplex
    // and the interior point without crossover answer with a numerical failure, as without
    // presolve, and do not reach the two expectations. `PresolvePointFinite…Tests` state
    // the claim for every status.

    /// Matter C of the brief: finding F1 of the review of PRE-11.3 (open) reaches a default
    /// answer since PRE-11.6.
    ///
    ///     min x + 1e-300·t     x + 1e-300·t = 1e9     x ≥ 0, t free
    ///
    /// The objective is 1e9 at every feasible point (x = 1e9, t = 0 is one). With the
    /// default presolve P6 takes t, x is left without a row and goes to 0, and t comes back
    /// as 1e9 / 1e-300 = +∞. Measured: status optimal, objective +∞, point [0, +∞], both
    /// methods, no warning. Without presolve the simplex says "numerical failure".
    /// What should hold: an answer "optimal" has a finite point and a finite objective.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anOptimalAnswerThroughAFreeSingletonHasAFinitePoint(_ method: Simplex.Method) async throws {
        let lp = reviewLP(
            c: [1, 1e-300], rows: [[1, 1e-300]], rl: [1e9], ru: [1e9], xl: [0, -reviewInf], xu: [reviewInf, reviewInf])
        let answer = try await Simplex(method).solve(lp)
        if answer.status == .optimal {
            let point = answer.primal ?? []
            #expect(point.allSatisfy { $0.isFinite }, "optimal with the point \(point)")
            #expect(answer.objectiveValue?.isFinite == true, "optimal with the objective \(String(describing: answer.objectiveValue))")
        }
    }
}
