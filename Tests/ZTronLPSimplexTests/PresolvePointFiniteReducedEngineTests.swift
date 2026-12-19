// The overflow case of presolve's postsolve (specification v0.2 §7.5; the repair of finding
// F1 of the step review of PRE-11.3) where the reduced problem is not empty, where a caller
// of `Simplex.postsolved` did not ask, and on a healthy family. The defect tests of the
// finding are in PresolvePointFiniteEngineTests.swift; their three models all end with the
// presolve solving the model alone.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

enum PresolvePointFiniteReducedModel {
    static let inf = Double.infinity

    /// A slack beside a tiny entry, and a rest that presolve cannot remove:
    ///
    ///     min x + 3u + 2v
    ///     r0: x + 1e-300·s = 1e9
    ///     r1: x + u + v ≥ 2
    ///     r2: u − v ≤ 0.5
    ///     x, s ≥ 0;  u, v in [0, 10]
    ///
    /// s has no cost and is in one row: rule P5 removes it, r0 becomes x ≤ 1e9, a singleton
    /// row, and goes. x, u and v each have a cost above 0 and a row that lowering them can
    /// violate (r1; for v also r2), so no rule fixes them, and neither r1 nor r2 is
    /// redundant or forcing over the bounds: the reduced problem keeps three columns and two
    /// rows. Its optimum is x = 2, u = v = 0 (a unit of r1 costs 1 through x, 3 through u,
    /// 2 through v). The postsolve gives s = (1e9 − 2)/1e-300, about 1e309, which is no
    /// double: the reduced point is finite and the postsolved one is not.
    static let lp: CompiledLP = {
        let a = SparseCSC.fromTriplets(rows: 3, cols: 4, [
            (row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1e-300),
            (row: 1, col: 0, value: 1.0), (row: 1, col: 2, value: 1.0), (row: 1, col: 3, value: 1.0),
            (row: 2, col: 2, value: 1.0), (row: 2, col: 3, value: -1.0),
        ])
        return CompiledLP(
            a: a, c: [1, 0, 3, 2], xl: [0, 0, 0, 0], xu: [inf, inf, 10, 10], rl: [1e9, 2, -inf], ru: [1e9, inf, 0.5])
    }()
}

@Suite struct PresolvePointFiniteReducedEngineTests {
    /// What should hold where the engine solves a reduced problem and presolve cannot write
    /// its point back: the record has no coordinate and no objective that is not finite, its
    /// status is the one of the run without presolve, and the warning is in the record once
    /// and reaches a progress listener once.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aReducedPointThatCannotBeWrittenBackGetsTheAnswerOfTheRunWithoutPresolve(_ method: Simplex.Method) async throws {
        let lp = PresolvePointFiniteReducedModel.lp
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced && pre.reduced.n == 3 && pre.reduced.m == 2, "\(pre.outcome), \(pre.reduced.n) columns, \(pre.reduced.m) rows")
        #expect(pre.statistics.fired(.slackColumns) == 1)
        // The optimum of the reduced problem, by hand, cannot be written back; a point with
        // x = 1e9 can (s = 0).
        #expect(Simplex.presolvePointIsUnwritten([2, 0, 0], presolve: pre))
        #expect(!Simplex.presolvePointIsUnwritten([1e9, 0, 0], presolve: pre))
        // A reduced point that is itself not finite is not presolve's doing.
        #expect(!Simplex.presolvePointIsUnwritten([.infinity, 0, 0], presolve: pre))

        let recorder = EventRecorder()
        let answer = try await Simplex(method).solve(lp, context: recorder.context)
        let events = await recorder.finish()
        let without = try await Simplex(method, presolve: false).solve(lp)
        if let point = answer.primal { #expect(point.allSatisfy { $0.isFinite }, "\(answer.status) with the point \(point)") }
        if let objective = answer.objectiveValue { #expect(objective.isFinite, "\(answer.status) with the objective \(objective)") }
        #expect(answer.status == without.status, "\(answer.status) with presolve, \(without.status) without")
        #expect(answer.warnings.filter { $0 == Simplex.unwrittenPresolvePoint }.count == 1, "\(answer.warnings)")
        #expect(!without.warnings.contains(Simplex.unwrittenPresolvePoint))
        var heard = 0
        for event in events { if case .warning(let text) = event, text == Simplex.unwrittenPresolvePoint { heard += 1 } }
        #expect(heard == 1)
    }

    /// What should hold for a caller of `Simplex.postsolved` that did not ask first: a
    /// numerical failure with the reason `Simplex.unwrittenPresolvePoint`, the warning once,
    /// and no point, objective, bound, duals or ray. The outcome is the engine's own on the
    /// reduced problem of the model above, optimal at a finite point.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aCallerOfThePostsolveThatDidNotAskGetsAFailureWithoutAPoint(_ method: Simplex.Method) async throws {
        let lp = PresolvePointFiniteReducedModel.lp
        let pre = Presolve.run(lp)
        let strategy = Simplex(method, presolve: false, scaling: .none)
        var engine = strategy.engine(on: pre.reduced, given: pre.reduced, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: Deadline.after(seconds: nil))
        let outcome = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(outcome.status == .optimal && outcome.x.allSatisfy { $0.isFinite }, "\(outcome.status), \(outcome.x)")
        #expect(Simplex.presolvePointIsUnwritten(for: outcome, presolve: pre))
        let record = Simplex.postsolved(outcome, presolve: pre, original: lp, seconds: 0, warnings: [])
        #expect(record.status == .numericalFailure(Simplex.unwrittenPresolvePoint), "\(record.status)")
        #expect(record.warnings.filter { $0 == Simplex.unwrittenPresolvePoint }.count == 1, "\(record.warnings)")
        #expect(record.primal == nil && record.objectiveValue == nil && record.bound == nil)
        #expect(record.dual == nil && record.reducedCosts == nil && record.primalRay == nil && record.dualRay == nil)
    }

    /// A healthy case is not touched: on the 100 planted problems of PRE-11 (four free
    /// column singletons each, a known optimum, entries of ordinary size) every postsolved
    /// point is finite, and no record carries the warning.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func noPlantedProblemIsSolvedAgainForItsPoint(_ method: Simplex.Method) async throws {
        for seed in UInt64(0)..<100 {
            var options = ConstructedOptions()
            options.degenerate = seed % 5 == 1
            options.freeColumns = seed % 5 == 2
            options.rangeRows = seed % 5 == 3
            options.maximize = seed % 5 == 4
            let constructed = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
            let lp = InstanceGenerator.planted(constructed, columns: 4, seed: seed, kinds: [.freeSingleton]).lp
            let answer = try await Simplex(method).solve(lp)
            #expect(!answer.warnings.contains(Simplex.unwrittenPresolvePoint), "seed \(seed)")
            #expect(answer.status == .optimal, "seed \(seed): \(answer.status)")
            if let point = answer.primal { #expect(point.allSatisfy { $0.isFinite }, "seed \(seed)") }
        }
    }
}
