// The overflow case of presolve's postsolve (specification v0.2 §7.5) at the interior point,
// where the reduced problem is not empty, and on a healthy family. The model and its
// derivation are those of ZTronLPSimplexTests/PresolvePointFiniteReducedEngineTests.swift,
// repeated here: the two test targets share no code.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct PresolvePointFiniteReducedInteriorPointTests {
    static let inf = Double.infinity

    /// `min x + 3u + 2v`, `x + 1e-300·s = 1e9`, `x + u + v ≥ 2`, `u − v ≤ 0.5`, x, s ≥ 0,
    /// u, v in [0, 10]. Presolve removes the slack s and its row and keeps three columns and
    /// two rows; every point of the reduced problem with x below about 8.2e8 gives s a value
    /// that is no double, and its optimum has x = 2.
    static let lp: CompiledLP = {
        let a = SparseCSC.fromTriplets(rows: 3, cols: 4, [
            (row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1e-300),
            (row: 1, col: 0, value: 1.0), (row: 1, col: 2, value: 1.0), (row: 1, col: 3, value: 1.0),
            (row: 2, col: 2, value: 1.0), (row: 2, col: 3, value: -1.0),
        ])
        return CompiledLP(
            a: a, c: [1, 0, 3, 2], xl: [0, 0, 0, 0], xu: [inf, inf, 10, 10], rl: [1e9, 2, -inf], ru: [1e9, inf, 0.5])
    }()

    /// What should hold: the record has no coordinate and no objective that is not finite,
    /// its status is the one of the run without presolve, and the warning is in the record
    /// once and reaches a progress listener once.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func aReducedPointThatCannotBeWrittenBackGetsTheAnswerOfTheRunWithoutPresolve(_ crossover: InteriorPoint.Crossover) async throws {
        let lp = Self.lp
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced && pre.reduced.n == 3 && pre.reduced.m == 2)
        let recorder = EventRecorder()
        let answer = try await InteriorPoint(crossover: crossover).solve(lp, context: recorder.context)
        let events = await recorder.finish()
        let without = try await InteriorPoint(crossover: crossover, presolve: false).solve(lp)
        if let point = answer.primal { #expect(point.allSatisfy { $0.isFinite }, "\(answer.status) with the point \(point)") }
        if let objective = answer.objectiveValue { #expect(objective.isFinite, "\(answer.status) with the objective \(objective)") }
        #expect(answer.status == without.status, "\(answer.status) with presolve, \(without.status) without")
        #expect(answer.warnings.filter { $0 == Simplex.unwrittenPresolvePoint }.count == 1, "\(answer.warnings)")
        var heard = 0
        for event in events { if case .warning(let text) = event, text == Simplex.unwrittenPresolvePoint { heard += 1 } }
        #expect(heard == 1)
    }

    /// A healthy case is not touched: on the 100 planted problems of PRE-11 no record carries
    /// the warning, and every point returned is finite.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func noPlantedProblemIsSolvedAgainForItsPoint(_ crossover: InteriorPoint.Crossover) async throws {
        for seed in UInt64(0)..<100 {
            var options = ConstructedOptions()
            options.degenerate = seed % 5 == 1
            options.freeColumns = seed % 5 == 2
            options.rangeRows = seed % 5 == 3
            options.maximize = seed % 5 == 4
            let constructed = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
            let lp = InstanceGenerator.planted(constructed, columns: 4, seed: seed, kinds: [.freeSingleton]).lp
            let answer = try await InteriorPoint(crossover: crossover).solve(lp)
            #expect(!answer.warnings.contains(Simplex.unwrittenPresolvePoint), "seed \(seed)")
            if let point = answer.primal { #expect(point.allSatisfy { $0.isFinite }, "seed \(seed)") }
        }
    }
}
