import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport

// Specification v0.2 §4.4, row STB-03.4: where an interior-point run stops, its `bound` is the
// checked bound (`CompiledLP.dualBound`) of the multipliers it holds, on the problem as given.
// It is not an objective, of the iterate or of a simplex vertex.

@Suite struct CheckedBoundTests {
    /// The row's check: 20 generated LPs with a known optimum, at 3, 6 and 10 iterations. A
    /// bound that is reported never passes the optimum: it is at most the minimum of a model
    /// that minimizes, at least the maximum of one that maximizes. The counts keep the check
    /// from passing on runs that never stop or never report a bound. Three more are printed
    /// only (review of the step, item 1): the bounds of stopped runs of maximizing models and
    /// how many of those maxima are positive, and the models presolve changes; the constant c0
    /// is 0 in every model of this suite. `CheckedBoundTests+Gaps.swift` has the models that
    /// these counts show to be missing.
    @Test func aStoppedInteriorPointBoundIsValid() async throws {
        let suite = InstanceGenerator.constructedSuite(count: 20, seed: 3_404)
        var stoppedRuns = 0
        var boundsOfStoppedRuns = 0
        var maximizingBounds = 0
        var positiveMaximumBounds = 0
        var presolveChanges = 0
        for instance in suite {
            let optimum = instance.objective
            let slack = 1e-7 * (1 + abs(optimum))
            let presolved = Presolve.run(instance.lp)
            if presolved.removedRows + presolved.removedColumns > 0 { presolveChanges += 1 }
            for limit in [3, 6, 10] {
                let analysis = try await InteriorPoint(maxIterations: limit).solve(instance.lp)
                let isStopped = analysis.status == .noSolution(stoppedBy: .iterationLimit)
                if isStopped { stoppedRuns += 1 }
                guard let bound = analysis.bound else { continue }
                if isStopped { boundsOfStoppedRuns += 1 }
                if isStopped && instance.lp.sense == .maximize {
                    maximizingBounds += 1
                    if optimum > 0 { positiveMaximumBounds += 1 }
                }
                let passesTheOptimum = instance.lp.sense == .maximize ? bound < optimum - slack : bound > optimum + slack
                #expect(
                    !passesTheOptimum,
                    "seed \(instance.seed), limit \(limit), \(analysis.status): bound \(bound), optimum \(optimum)")
            }
        }
        print("aStoppedInteriorPointBoundIsValid: \(stoppedRuns) of \(suite.count * 3) runs stop at their limit, \(boundsOfStoppedRuns) of them with a bound (\(maximizingBounds) of a maximizing model, \(positiveMaximumBounds) with a positive maximum); presolve changes \(presolveChanges) of \(suite.count) models")
        #expect(stoppedRuns > 0, "no run stopped at its limit")
        #expect(boundsOfStoppedRuns > 0, "no stopped run reports a bound: \(stoppedRuns) stopped")
    }

    /// The other half of the row: a time limit that lands in the simplex that finishes a
    /// stalled run. The answer is `.noSolution` with that simplex beside it, and its bound is
    /// the checked one of the interior iterate's multipliers, on the problem as given: it does
    /// not pass the optimum either. Limits are spread over the length of a free run, as in
    /// `StoppedCrossoverTests`; the count says how many landed in the simplex. Printed only
    /// (review of the step, item 2): how many of those carry the crossover's duals. A stopped
    /// simplex reports none, and the bound is the iterate's in every case (the owner's
    /// decision, 2026-12-08).
    @Test func aBoundThroughAStoppedCrossoverIsValid() async throws {
        let lp = stallPlusAssignment(hilbert: 8, assignment: 30)
        let strategy = InteriorPoint()
        _ = try await strategy.solve(lp)  // the first solve pays one-time costs
        let free = try await strategy.solve(lp)
        try #require(free.status == .optimal && free.crossover != nil, "free run: \(free.status)")
        let optimum = try #require(free.objectiveValue)
        let slack = 1e-7 * (1 + abs(optimum))
        var stoppedInTheSimplex = 0
        var boundsOfThoseRuns = 0
        var withCrossoverDuals = 0
        for _ in 0..<2 {
            for k in 1...30 {
                var context = SolveContext()
                context.timeLimit = free.seconds * Double(k) / 30
                let analysis = try await strategy.solve(lp, context: context)
                guard case .noSolution = analysis.status, analysis.crossover != nil else { continue }
                stoppedInTheSimplex += 1
                if analysis.crossover?.dual != nil { withCrossoverDuals += 1 }
                guard let bound = analysis.bound else { continue }
                boundsOfThoseRuns += 1
                let passesTheOptimum = lp.sense == .maximize ? bound < optimum - slack : bound > optimum + slack
                #expect(!passesTheOptimum, "limit \(context.timeLimit ?? 0) s: bound \(bound), optimum \(optimum)")
            }
        }
        print("aBoundThroughAStoppedCrossoverIsValid: \(stoppedInTheSimplex) of 60 runs stop in the finishing simplex, \(boundsOfThoseRuns) of them with a bound, \(withCrossoverDuals) with the crossover's duals")
        #expect(stoppedInTheSimplex > 0, "no limit landed in the simplex that finishes the run")
    }
}
