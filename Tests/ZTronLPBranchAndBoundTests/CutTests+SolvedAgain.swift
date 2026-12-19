// The solve after the dropping: `Cuts.AfterDropping.solvedAgain`, the third way of
// specification v0.2 §13.17 item 47, built behind a switch on the owner's word (2026-12-18).
// The default, `.lastResolveStands`, is rows CUT-13.2 and CUT-13.4 as they were built.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    /// The number of loop results the tests of the switch read: that of `droppingKeepsTheOptimum`.
    private var solvedAgainCount: Int {
        #if DEBUG
        return 10
        #else
        return 30
        #endif
    }

    /// The default options with the solve after the dropping switched on.
    var solvingAgain: Cuts { Cuts(afterDropping: .solvedAgain) }

    /// The roots of `droppingOptimumResults`, each run through the loop as the search calls it,
    /// once under each setting.
    func solvedAgainPairs(count: Int) async throws -> [(solved: SolvedLP, left: CutLoopResult, again: CutLoopResult)] {
        var pairs: [(solved: SolvedLP, left: CutLoopResult, again: CutLoopResult)] = []
        for (solved, _) in try await droppingOptimumResults(count: count) {
            pairs.append((solved, try await droppingRun(solved), try await droppingRun(solved, solvingAgain)))
        }
        return pairs
    }

    /// The root of result 18 of `droppingOptimumResults`: the one whose reduced basis the
    /// engine leaves by two pivots (`theRunFromTheReducedBasisTakesNoPivot` in
    /// `CutReviewFindingTests` is the failing test of it). The same in every build.
    func solvedAgainMovingRoot() async throws -> SolvedLP {
        try #require(try await droppingOptimumResults(count: 19).last).solved
    }

    private func solvedAgainClose(_ a: Double, _ b: Double, _ tolerance: Double) -> Bool {
        abs(a - b) <= tolerance * max(1, abs(b))
    }

    private func solvedAgainApplied(_ result: CutLoopResult) -> Int { result.summary.applied.values.reduce(0, +) }

    // MARK: The switch

    /// The switch is off unless it is asked for: `Cuts()`, `.default` and `.none` leave the last
    /// re-solve as it stands, which is the row. It is a field as the others are: it takes part
    /// in `==`, and `normalized` leaves it alone.
    @Test func theLastResolveStandsUnlessAsked() {
        #expect(Cuts().afterDropping == .lastResolveStands && Cuts.default.afterDropping == .lastResolveStands)
        #expect(Cuts.none.afterDropping == .lastResolveStands)
        #expect(solvingAgain.afterDropping == .solvedAgain && solvingAgain != .default && solvingAgain.anyFamilyOn)
        #expect(solvingAgain.normalized.afterDropping == .solvedAgain && Cuts.default.normalized.afterDropping == .lastResolveStands)
        var changed = Cuts.default
        changed.afterDropping = .solvedAgain
        #expect(changed == solvingAgain && changed.hashValue == solvingAgain.hashValue)
        #expect(Cuts.AfterDropping.allCases == [.lastResolveStands, .solvedAgain])
        // The other fields are those of the default.
        changed.afterDropping = .lastResolveStands
        #expect(changed == .default)
    }

    // MARK: What the solve changes and what it leaves

    /// The solve after the dropping decides nothing about the cuts: under both settings the
    /// loop hands back the same LP, the same cuts, the same bound and bounds of the rounds, and
    /// the same summary but for the pivots of the solve (and the seconds). Where no cut went
    /// the two results are the same to the last bit, and so are those of a loop that is asked
    /// to keep every cut. (That no solve runs there is `theSolveRunsOnlyWhereACutWent`: a solve
    /// of 0 pivots from the same basis gives the same bits.)
    @Test func solvingAgainLeavesTheLPTheCutsAndTheBound() async throws {
        let pairs = try await solvedAgainPairs(count: solvedAgainCount)
        var (lostACut, whole) = (0, 0)
        for (k, (solved, left, again)) in pairs.enumerated() {
            #expect(again.lp.a == left.lp.a && again.lp.rl == left.lp.rl && again.lp.ru == left.lp.ru, "result \(k): the LP")
            #expect(again.lp.names.rows == left.lp.names.rows, "result \(k): the names of the rows")
            #expect(roundsSame(again.cuts, left.cuts), "result \(k): the cuts")
            #expect(again.bound == left.bound && again.roundBounds == left.roundBounds, "result \(k): the bound")
            #expect(again.infeasible == left.infeasible, "result \(k)")
            var summary = again.summary.withoutTime
            #expect(summary.lpIterations >= left.summary.lpIterations, "result \(k): \(summary.lpIterations) pivots")
            summary.lpIterations = left.summary.lpIterations
            #expect(summary == left.summary.withoutTime, "result \(k): \(again.summary) against \(left.summary)")
            #expect(again.summary.kept == again.cuts.count, "result \(k)")
            if left.summary.kept < solvedAgainApplied(left) {
                lostACut += 1
            } else {
                whole += 1
                #expect(again.x == left.x && again.basis == left.basis, "result \(k): no cut went, and the point moved")
                #expect(again.objective == left.objective && again.reducedCosts == left.reducedCosts, "result \(k)")
                #expect(again.summary.lpIterations == left.summary.lpIterations, "result \(k)")
            }
            // Every cut kept on request: nothing is solved again.
            let keptAll = try await roundsRun(solved)
            let keptAllAgain = try await roundsRun(solved, solvingAgain)
            #expect(roundsSame(keptAllAgain, keptAll), "result \(k): the loop that keeps every cut")
            #expect(keptAllAgain.objective == keptAll.objective && keptAllAgain.reducedCosts == keptAll.reducedCosts, "result \(k)")
        }
        #expect(pairs.count == solvedAgainCount, "\(pairs.count) results of \(solvedAgainCount)")
        #expect(3 * lostACut >= 2 * pairs.count && whole >= 1, "\(lostACut) results lost a cut, \(whole) none")
    }

    /// What the switch is for. After the solve the engine has nothing left to do on the LP the
    /// tree gets: its run from the basis handed back is optimal in 0 pivots on every result
    /// that lost a cut, and the point, the objective and the reduced costs handed back are
    /// that run's, the point and the objective to 1e-9, the reduced costs to 1e-7 of the
    /// largest cost. (Under the default the same run takes pivots on about 1 result in 100.)
    @Test func afterTheSolveTheEngineHasNothingToPivot() async throws {
        let pairs = try await solvedAgainPairs(count: solvedAgainCount)
        var checked = 0
        for (k, (_, left, again)) in pairs.enumerated() where left.summary.kept < solvedAgainApplied(left) {
            checked += 1
            let run = try await loopRun(again.lp, from: .basis(again.basis))
            guard case .optimal = run.status else {
                Issue.record("result \(k): the run from the basis handed back ends \(run.status)")
                continue
            }
            #expect(run.iterations == 0, "result \(k): \(run.iterations) pivots from the basis handed back")
            let objective = try #require(again.objective, "result \(k)")
            #expect(solvedAgainClose(objective, run.objective, 1e-9), "result \(k): \(objective), the run \(run.objective)")
            let value = zip(again.lp.c, again.x).reduce(again.lp.c0) { $0 + $1.0 * $1.1 }
            #expect(solvedAgainClose(objective, value, 1e-9), "result \(k): \(objective), the point has \(value)")
            #expect(again.x.count == run.x.count, "result \(k)")
            for (j, (a, b)) in zip(again.x, run.x).enumerated() {
                #expect(solvedAgainClose(a, b, 1e-9), "result \(k), column \(j): \(a) against \(b)")
            }
            let d = try #require(again.reducedCosts, "result \(k)")
            let scale = max(1, again.lp.c.map { abs($0) }.max() ?? 0)
            let worst = zip(d, run.d).map { abs($0 - $1) }.max() ?? 0
            #expect(d.count == again.lp.n + again.lp.m && d.count == run.d.count, "result \(k): \(d.count) reduced costs")
            #expect(worst <= 1e-7 * scale, "result \(k): the reduced costs differ by \(worst)")
        }
        #expect(3 * checked >= 2 * solvedAgainCount, "\(checked) results that lost a cut")
    }

    /// The solve ends at the optimum of the LP without the slack cuts, as a cold solve of that
    /// LP finds it: to 1e-7 on every result and to 1e-9 on all but at most one in ten (two
    /// solves of one LP from two bases agree as far as the engine's tolerances go). The loop's
    /// bound, which is of the LP with every cut, is not above the objective handed back by more
    /// than 1e-9: the tree's root keeps a bound that is not above its own LP value.
    @Test func theSolveEndsAtTheOptimumOfTheSmallerLP() async throws {
        let pairs = try await solvedAgainPairs(count: solvedAgainCount)
        var (checked, looser) = (0, 0)
        for (k, (_, left, again)) in pairs.enumerated() where left.summary.kept < solvedAgainApplied(left) {
            checked += 1
            let objective = try #require(again.objective, "result \(k)")
            let cold = try await Simplex(.dual, presolve: false).solve(again.lp)
            guard cold.status == .optimal, let reported = cold.objectiveValue else {
                Issue.record("result \(k): the cold solve of the LP handed back is \(cold.status)")
                continue
            }
            let optimum = again.lp.sense == .maximize ? -reported : reported
            #expect(solvedAgainClose(objective, optimum, 1e-7), "result \(k): \(objective), cold \(optimum)")
            if !solvedAgainClose(objective, optimum, 1e-9) { looser += 1 }
            #expect(
                again.bound - objective <= 1e-9 * max(1, abs(objective)), "result \(k): bound \(again.bound) above \(objective)")
        }
        #expect(3 * checked >= 2 * solvedAgainCount, "\(checked) results that lost a cut")
        #expect(looser <= solvedAgainCount / 10, "\(looser) of \(checked) objectives off the cold optimum by more than 1e-9")
    }

    /// The result that shows the difference, the same in every build (result 18 of
    /// `droppingOptimumResults`). Under the default the engine leaves the basis handed back by
    /// two pivots and ends 1.75 away in two columns. Under the switch those two pivots are the
    /// loop's: they are in `lpIterations`, the point handed back is the one the engine ends on,
    /// its objective is the lower one, which is the cold optimum of the LP handed back, and
    /// from the basis handed back there is nothing to pivot. The bound is the default's.
    @Test func theRootThatMovesUnderTheDefaultIsSettledByTheSolve() async throws {
        let solved = try await solvedAgainMovingRoot()
        let left = try await droppingRun(solved)
        let again = try await droppingRun(solved, solvingAgain)
        // The default, as the finding has it.
        let moved = try await loopRun(left.lp, from: .basis(left.basis))
        guard case .optimal = moved.status else {
            Issue.record("the run from the default's basis ends \(moved.status)")
            return
        }
        #expect(moved.iterations == 2, "\(moved.iterations) pivots from the default's basis")
        // The switch.
        #expect(again.summary.lpIterations == left.summary.lpIterations + moved.iterations, "\(again.summary.lpIterations)")
        #expect(again.basis != left.basis && again.basis == moved.basis)
        #expect(again.x == moved.x && again.objective == moved.objective && again.reducedCosts == moved.d)
        // Measured: 1.7500027747 in one column.
        let farthest = zip(again.x, left.x).map { abs($0 - $1) }.max() ?? 0
        #expect(abs(farthest - 1.75) <= 1e-5, "the point moved by \(farthest)")
        let (objective, before) = (try #require(again.objective), try #require(left.objective))
        #expect(objective < before && solvedAgainClose(objective, before, 1e-7), "\(objective) against \(before)")
        let settled = try await loopRun(again.lp, from: .basis(again.basis))
        guard case .optimal = settled.status else {
            Issue.record("the run from the basis handed back ends \(settled.status)")
            return
        }
        #expect(settled.iterations == 0, "\(settled.iterations) pivots from the basis handed back")
        #expect(again.bound == left.bound && again.bound <= objective, "bound \(again.bound), objective \(objective)")
        #expect(roundsSame(again.cuts, left.cuts) && again.lp.a == left.lp.a)
    }

    // MARK: A solve that does not end optimal

    /// `CutLoop.solvedAgain` alone, on the result of the default for the root that moves. With
    /// nothing in its way it gives what the loop gives under the switch. A stop leaves the
    /// result as it was and is not thrown. A solve that uses up its budget leaves the point,
    /// the basis, the objective and the reduced costs as they were, and its pivots are counted.
    @Test func aSolveThatDoesNotEndOptimalLeavesTheDefaultsResult() async throws {
        let solved = try await solvedAgainMovingRoot()
        let left = try await droppingRun(solved)
        let again = try await droppingRun(solved, solvingAgain)
        func same(_ a: CutLoopResult, _ b: CutLoopResult) -> Bool {
            a.x == b.x && a.basis == b.basis && a.objective == b.objective && a.reducedCosts == b.reducedCosts
                && a.bound == b.bound && roundsSame(a.cuts, b.cuts) && a.lp.a == b.lp.a
        }
        var open = WorkGate(deadline: .none)
        let direct = try await CutLoop.solvedAgain(left, context: SolveContext(), gate: &open)
        #expect(same(direct, again) && !same(direct, left), "the solve alone against the loop under the switch")
        #expect(direct.summary.lpIterations == again.summary.lpIterations)

        let flag = StopFlag()
        flag.set()
        var closed = WorkGate(deadline: .none, checkEvery: 1)
        closed.stopFlag = flag
        let stopped = try await CutLoop.solvedAgain(left, context: SolveContext(), gate: &closed)
        #expect(same(stopped, left) && stopped.summary.withoutTime == left.summary.withoutTime, "a stop")

        var short = WorkGate(deadline: .none)
        let limited = try await CutLoop.solvedAgain(left, context: SolveContext(), iterationLimit: 1, gate: &short)
        #expect(same(limited, left), "a budget of one pivot where two are needed")
        #expect(limited.summary.lpIterations == left.summary.lpIterations + 1, "\(limited.summary.lpIterations)")
    }

    /// A stop that comes after the last round, inside the solve after the dropping, ends the
    /// loop with the default's result and is not thrown (§3.2). The separator gives a cut that
    /// makes the one before it slack, twice; asked a third time it raises the flag and gives
    /// nothing, so that the loop ends with a slack cut to drop and a gate that is closed.
    @Test func aStopInTheSolveAfterTheDroppingIsNotThrown() async throws {
        let lp = denseMIP(c: [-1], rows: [[1]], rl: [-.infinity], ru: [2.5], xu: [10], integer: [0])
        let solved = try await roundsRoot(lp)
        func run(_ options: Cuts, stopping flag: StopFlag?) async throws -> CutLoopResult {
            var gate = WorkGate(deadline: .none, checkEvery: 1)
            gate.stopFlag = flag
            return try await CutLoop.runCutLoop(
                lp: lp, x: solved.x, basis: solved.basis, objective: loopObjective(solved), options: options,
                tolerances: .default, context: SolveContext(),
                separator: { result in
                    if result.summary.rounds == 2 {
                        flag?.set()
                        return ([], [])
                    }
                    var cut = Cut(columns: [0], coefficients: [1], atMost: result.x[0] - 4e-5, family: .gomory)
                    cut.setEfficacy(at: result.x)
                    return ([cut], [])
                }, gate: &gate)
        }
        let left = try await run(.default, stopping: nil)
        #expect(left.summary.rounds == 2 && left.summary.kept == 1, "\(left.summary)")
        let stopped = try await run(solvingAgain, stopping: StopFlag())
        #expect(stopped.x == left.x && stopped.basis == left.basis && stopped.objective == left.objective)
        #expect(stopped.reducedCosts == left.reducedCosts && roundsSame(stopped.cuts, left.cuts) && stopped.lp.a == left.lp.a)
        #expect(stopped.summary.withoutTime == left.summary.withoutTime, "\(stopped.summary) against \(left.summary)")
        // Without the stop the solve runs, and the tree gets the same LP and cuts.
        let again = try await run(solvingAgain, stopping: nil)
        #expect(again.summary.kept == 1 && roundsSame(again.cuts, left.cuts) && again.lp.a == left.lp.a)
        let settled = try await loopRun(again.lp, from: .basis(again.basis))
        #expect(settled.iterations == 0, "\(settled.iterations) pivots from the basis handed back")
    }

    // MARK: The search under both settings

    /// The switch is an option of the search. On the small models of row CUT-12.6, with both
    /// simplex engines: the search ends with the same status under both settings, at the
    /// optimum by enumeration to 1e-6 where there is an integer point, at a point that is
    /// integral and feasible for the model as given; the loop makes the same rounds and keeps
    /// the same number of cuts, and its pivots under the switch are at least the default's.
    @Test func theSearchFindsTheSameOptimumUnderBothSettings() async throws {
        var (kept, optimal) = (0, 0)
        for k in 0..<solvedAgainCount {
            let lp = validityModel(k)
            let expected = bruteForce(lp)
            for engine in [Simplex(.primal), Simplex(.dual)] {
                let left = try await BranchAndBound(engine: engine, cuts: .default).solve(lp)
                let again = try await BranchAndBound(engine: engine, cuts: solvingAgain).solve(lp)
                let label = "model \(k), \(engine.method)"
                #expect(again.status == left.status, "\(label): \(again.status) under the switch, \(left.status) without")
                #expect(again.cuts.rounds == left.cuts.rounds && again.cuts.kept == left.cuts.kept, "\(label): \(again.cuts)")
                #expect(again.cuts.lpIterations >= left.cuts.lpIterations, "\(label): \(again.cuts.lpIterations) pivots")
                if again.cuts.kept > 0 { kept += 1 }
                guard let expected else {
                    #expect(again.status == .infeasible && again.primal == nil, "\(label): \(again.status)")
                    continue
                }
                #expect(again.status == .optimal, "\(label): \(again.status)")
                guard let objective = again.objectiveValue, let x = again.primal else {
                    Issue.record("\(label): no incumbent under the switch")
                    continue
                }
                #expect(abs(objective - expected) <= 1e-6, "\(label): \(objective), enumeration \(expected)")
                #expect(isIntegralAndFeasible(lp, x), "\(label)")
                optimal += 1
            }
        }
        #expect(kept >= solvedAgainCount && optimal >= solvedAgainCount, "\(kept) searches with a kept cut, \(optimal) optimal")
    }
}
