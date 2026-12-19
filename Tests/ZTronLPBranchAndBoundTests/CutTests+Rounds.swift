// The cut loop (CUT-12): `CutLoop.runCutLoop`, its separators and its ways to end. The
// mathematics is in `verification/lean/CutLoopRounds.lean` (C1 to C7).

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

extension CutTests {
    /// The relaxation of `lp` solved by the simplex with the presolve off.
    func roundsRoot(_ lp: CompiledLP) async throws -> SolvedLP {
        let analysis = try await Simplex(.dual, presolve: false).solve(lp)
        try #require(analysis.status == .optimal)
        return SolvedLP(lp: lp, basis: analysis.basis, x: try #require(analysis.primal))
    }

    /// Four binaries and one row: max 8a + 11b + 6c + 4d, 5a + 7b + 4c + 3d ≤ 14. The LP optimum
    /// is 22, the integer optimum 21. With `minimize`, the same model written as a minimization.
    func roundsKnapsack(minimize: Bool = false) -> CompiledLP {
        let profit: [Double] = [8, 11, 6, 4]
        return denseMIP(
            c: minimize ? profit.map { -$0 } : profit, rows: [[5, 7, 4, 3]], rl: [-inf], ru: [14], xu: [1, 1, 1, 1],
            integer: [0, 1, 2, 3], sense: minimize ? .minimize : .maximize)
    }

    /// The loop on a solved relaxation, from its objective, without a deadline. It hands back
    /// every cut of its rounds (CUT-13.4): the tests of the rounds read them all. The loop as
    /// the search calls it, which ends by dropping the slack ones, is `droppingRun`.
    func roundsRun(
        _ solved: SolvedLP, _ options: Cuts = .default
        , iterationLimit: Int? = nil
        , separator: (@Sendable (CutLoopResult) -> CutLoop.Separation)? = nil
        , keepingSlackCuts: Bool = true
    ) async throws -> CutLoopResult {
        var gate = WorkGate(deadline: .none)
        return try await CutLoop.runCutLoop(
            lp: solved.lp, x: solved.x, basis: solved.basis, objective: loopObjective(solved), options: options,
            tolerances: .default, context: SolveContext(), iterationLimit: iterationLimit, separator: separator,
            keepingSlackCuts: keepingSlackCuts, gate: &gate)
    }

    /// 20 relaxations over integers in [0, 3] and 20 over binaries, where there are covers too.
    func roundsRelaxations(seed: UInt64) async throws -> [SolvedLP] {
        var solved = try await solvedRelaxations(20, seed: seed)
        for k in 0..<20 {
            solved.append(
                try await roundsRoot(
                    InstanceGenerator.randomMILP(rows: 4 + k % 3, columns: 10 + k % 4, seed: seed &+ 100 &+ UInt64(k))))
        }
        return solved
    }

    func roundsSame(_ a: [Cut], _ b: [Cut]) -> Bool {
        a.count == b.count
            && zip(a, b).allSatisfy {
                $0.columns == $1.columns && $0.coefficients == $1.coefficients && $0.lower == $1.lower
                    && $0.family == $1.family && $0.efficacy == $1.efficacy
            }
    }

    /// Everything but the seconds, to the last bit.
    func roundsSame(_ a: CutLoopResult, _ b: CutLoopResult) -> Bool {
        a.x == b.x && a.basis == b.basis && a.bound == b.bound && roundsSame(a.cuts, b.cuts)
            && a.infeasible == b.infeasible && a.lp.rl == b.lp.rl && a.lp.ru == b.lp.ru && a.lp.a == b.lp.a
            && a.lp.names.rows == b.lp.names.rows && a.summary.withoutTime == b.summary.withoutTime
    }

    // MARK: CUT-12.1: the result, the separators and the bounds they are given

    /// Row CUT-12.1. Where the relaxation's optimum is integral there is nothing to separate:
    /// no round, the same LP, point, basis and bound, and an empty summary.
    @Test func anIntegralRootNeedsNoRound() async throws {
        var integral = 0
        let corner = denseMIP(
            c: [-1, -1], rows: [[1, 0], [1, 2]], rl: [-inf, -inf], ru: [2, 8], xu: [9, 9], integer: [0, 1])
        for solved in [try await roundsRoot(corner)] + (try await solvedRelaxations(60, seed: 0x12_01))
        where solved.x.allSatisfy({ $0 == $0.rounded() }) {
            integral += 1
            let result = try await roundsRun(solved)
            #expect(result.summary.rounds == 0 && result.summary.withoutTime == .empty)
            #expect(result.lp.m == solved.lp.m && result.lp.a == solved.lp.a && result.cuts.isEmpty)
            #expect(result.x == solved.x && result.basis == solved.basis && !result.infeasible)
            #expect(result.bound == loopObjective(solved))
        }
        #expect(integral >= 1)
    }

    /// The bounds of the Gomory separator are those the rows imply at the integer points:
    /// 2x + 3y ≤ 6 with x and y in [0, 10] has x ≤ 3 and y ≤ 2.
    @Test func thePropagatedBoundsAreThoseOfTheRows() {
        let lp = denseMIP(c: [1, 1], rows: [[2, 3]], rl: [-inf], ru: [6], xu: [10, 10], integer: [0, 1])
        let bounds = CutLoop.propagatedBounds(of: lp, tolerances: .default)
        #expect(bounds.lower == [0, 0] && bounds.upper == [3, 2])
    }

    /// The problem's own bounds come back when the rows contradict each other (x ≥ 5 and x ≤ 3):
    /// a separator concludes nothing.
    @Test func contradictoryRowsLeaveTheOwnBounds() {
        let lp = denseMIP(
            c: [1, 1], rows: [[2, 3], [1, 0], [1, 0]], rl: [-inf, 5, -inf], ru: [6, inf, 3], xu: [10, 10],
            integer: [0, 1])
        var propagator = LinearPropagator(lp)
        let result = propagator.propagate(workLimit: .max)
        guard case .infeasible = result, propagator.upper != lp.xu else {
            Issue.record("\(result): another problem is needed for this test")
            return
        }
        let bounds = CutLoop.propagatedBounds(of: lp, tolerances: .default)
        #expect(bounds.lower == lp.xl && bounds.upper == lp.xu)
    }

    /// x ≤ 1 and the row x ≥ 1 + 1.5e-7: a point within the tolerance of both exists, so the
    /// propagator ends consistent, with the lower bound of x a little above 1. A crossed pair
    /// would refuse every tableau row with x in it: x keeps [0, 1], and y its propagated bound.
    @Test func aColumnWhosePropagatedBoundsCrossKeepsItsOwn() {
        let lp = denseMIP(
            c: [1, 1], rows: [[1, 0], [0, 2]], rl: [1 + 1.5e-7, -inf], ru: [inf, 7], xu: [1, 10], integer: [1])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.lower[0] > propagator.upper[0], "another problem is needed for this test")
        let bounds = CutLoop.propagatedBounds(of: lp, tolerances: .default)
        #expect(bounds.lower == [0, 0] && bounds.upper == [1, 3])
    }

    /// Rows whose bounds creep (2x + 2y = −9 has no integer point and moves a bound by one unit a
    /// pass) end at the limit, with the bounds found by then.
    @Test func thePropagationStopsAtItsLimit() {
        let lp = denseMIP(
            c: [1, 1], rows: [[2, 2]], rl: [-9], ru: [-9], xl: [-inf, -2], xu: [4, inf], integer: [0, 1])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: CutLoop.propagationPasses * lp.nnz) == .limit)
        let bounds = CutLoop.propagatedBounds(of: lp, tolerances: .default)
        #expect(bounds.lower == propagator.lower && bounds.upper == propagator.upper)
        #expect(bounds.upper != lp.xu, "nothing found by the limit")
    }

    /// Each family is separated where it is on, by its own separator and with its own bounds: the
    /// Gomory cuts with the propagated ones, the covers with the problem's.
    @Test func theSeparatorsAreTheOnesSwitchedOn() async throws {
        var (gomory, covers, moved) = (0, 0, 0)
        for solved in try await roundsRelaxations(seed: 0x12_02) {
            let (lp, x, basis) = (solved.lp, solved.x, solved.basis)
            let propagated = CutLoop.propagatedBounds(of: lp, tolerances: .default)
            func found(_ options: Cuts) -> CutLoop.Separation {
                CutLoop.separate(
                    lp: lp, x: x, basis: basis, propagated: propagated, options: options, tolerances: .default)
            }
            let ofGomory = GomoryCuts.gomoryCuts(
                lp: lp, basis: basis, x: x, bounds: GomoryCuts.bounds(of: lp, lower: propagated.lower, upper: propagated.upper),
                limit: 3, minEfficacy: 1e-5)
            let ofCovers = KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: 1e-5)
            let both = found(Cuts(maxCutsPerRound: 3))
            #expect(roundsSame(both.cuts, ofGomory.cuts + ofCovers) && both.refused == ofGomory.refused)
            #expect(roundsSame(found(Cuts(knapsackCover: false, maxCutsPerRound: 3)).cuts, ofGomory.cuts))
            let coversAlone = found(Cuts(gomory: false))
            #expect(roundsSame(coversAlone.cuts, ofCovers) && coversAlone.refused.isEmpty)
            #expect(found(.none).cuts.isEmpty)
            let own = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 3, minEfficacy: 1e-5)
            if !roundsSame(own.cuts, ofGomory.cuts) { moved += 1 }
            gomory += ofGomory.cuts.count
            covers += ofCovers.count
        }
        #expect(gomory > 0 && covers > 0 && moved > 0, "\(gomory) Gomory, \(covers) covers, \(moved) moved by the bounds")
    }

    // MARK: CUT-12.2: one round

    /// Row CUT-12.2, on the knapsack written as a minimization and as a maximization. The bound of
    /// the result rises in the minimization form; the summary has both bounds in the model's sense.
    @Test func oneRoundRaisesTheBound() async throws {
        for minimize in [true, false] {
            let solved = try await roundsRoot(roundsKnapsack(minimize: minimize))
            let result = try await roundsRun(solved, Cuts(maxRounds: 1))
            let summary = result.summary
            #expect(abs(loopObjective(solved) + 22) <= 1e-9)
            #expect(result.bound > loopObjective(solved) + 0.01 && result.bound <= -21 + 1e-9, "\(result.bound)")
            let (before, after) = (try #require(summary.rootBoundBefore), try #require(summary.rootBoundAfter))
            #expect(minimize ? after > before : after < before, "from \(before) to \(after)")
            #expect(before == solved.lp.reportedObjective(loopObjective(solved)))
            #expect(after == solved.lp.reportedObjective(result.bound))
            #expect(summary.rounds == 1 && summary.lpIterations > 0 && summary.seconds > 0)
            let applied = CutFamily.allCases.reduce(0) { $0 + summary.applied[$1, default: 0] }
            #expect(applied > 0 && applied == result.lp.m - solved.lp.m && applied == result.cuts.count)
            #expect(result.basis.status.count == result.lp.n + result.lp.m && result.x != solved.x)
        }
    }

    /// A round is its parts in order: the separators at the point of the round, the pool, its
    /// selection, the rows, the re-solve. To the last bit, with the counts of each.
    @Test func aRoundIsMadeOfItsParts() async throws {
        var (rounds, skipped, refusals) = (0, 0, 0)
        for solved in try await roundsRelaxations(seed: 0x12_03) {
            let options = Cuts(maxRounds: 1, maxCutsPerRound: 4)
            let result = try await roundsRun(solved, options)
            let found = CutLoop.separate(
                lp: solved.lp, x: solved.x, basis: solved.basis,
                propagated: CutLoop.propagatedBounds(of: solved.lp, tolerances: .default), options: options,
                tolerances: .default)
            var pool = CutPool()
            for cut in found.cuts { pool.add(cut) }
            let chosen = pool.select(options)
            for family in CutFamily.allCases {
                #expect(result.summary.separated[family, default: 0] == found.cuts.filter { $0.family == family }.count)
            }
            for reason in GomoryRefusal.allCases {
                #expect(
                    result.summary.gomoryRowsRefused[reason, default: 0]
                        == found.refused.filter { $0.reason == reason }.count)
            }
            refusals += found.refused.count
            skipped += found.cuts.count - chosen.count
            guard !chosen.isEmpty else {
                #expect(result.summary.rounds == 0)
                continue
            }
            rounds += 1
            let augmented = CutLoop.augmented(solved.lp, with: chosen, firstName: 1)
            var gate = WorkGate(deadline: .none)
            let outcome = try await CutLoop.resolve(
                lp: augmented, from: solved.basis, context: SolveContext(), gate: &gate)
            #expect(roundsSame(result.cuts, chosen) && result.lp.a == augmented.a && result.lp.rl == augmented.rl)
            #expect(result.lp.names.rows == augmented.names.rows)
            #expect(result.x == outcome.x && result.basis == outcome.basis)
            #expect(result.summary.lpIterations == outcome.iterations)
            #expect(result.bound == max(loopObjective(solved), try #require(outcome.dualBound)))
        }
        #expect(rounds >= 10 && skipped > 0 && refusals > 0, "\(rounds) rounds, \(skipped) skipped, \(refusals) refused")
    }

    /// A refusal is counted by its reason, whatever the column.
    @Test func aRefusalIsCountedWithoutItsColumn() {
        typealias Refusal = GomoryCuts.Refusal
        let pairs: [(Refusal, GomoryRefusal)] = [
            (.fraction, .fraction), (.unbounded(column: 3), .unbounded), (.unbounded(column: 4), .unbounded),
            (.crossedBounds(column: 1), .crossedBounds), (.notFinite, .notFinite), (.trivial, .trivial),
            (.noTerm, .noTerm), (.continuousBasicColumn, .continuousBasicColumn), (.cleaned, .cleaned),
        ]
        var summary = CutSummary.empty
        for (refusal, reason) in pairs {
            #expect(refusal.reason == reason)
            summary.count(refused: refusal.reason)
        }
        #expect(Set(pairs.map(\.1)) == Set(GomoryRefusal.allCases))
        #expect(summary.gomoryRowsRefused[.unbounded] == 2 && summary.gomoryRowsRefused[.fraction] == 1)
        #expect(summary != .empty && CutSummary(gomoryRowsRefused: [.trivial: 0]) == .empty)
    }

    // MARK: CUT-12.3: how the loop ends

    /// Row CUT-12.3. Models that go on for more than two rounds stop after two when told to, with
    /// the first two rounds of the longer run; at 0 none runs.
    @Test func theLoopStopsAtMaxRounds() async throws {
        var longer = 0
        for solved in try await solvedRelaxations(12, seed: 0x12_04) {
            let all = try await roundsRun(solved)
            let two = try await roundsRun(solved, Cuts(maxRounds: 2))
            let none = try await roundsRun(solved, Cuts(maxRounds: 0))
            #expect(two.summary.rounds == min(2, all.summary.rounds) && all.summary.rounds <= 10)
            #expect(roundsSame(two.cuts, Array(all.cuts.prefix(two.cuts.count))) && two.bound <= all.bound)
            #expect(none.summary.withoutTime == .empty && none.x == solved.x && none.cuts.isEmpty)
            if all.summary.rounds > 2 { longer += 1 }
        }
        #expect(longer >= 3, "\(longer) models with more than two rounds")
    }

    /// Over several rounds the rows are numbered on, the counts are those of the rows, and the
    /// result is an optimal solution of its LP.
    @Test func theResultBelongsTogetherAfterManyRounds() async throws {
        for (k, solved) in try await solvedRelaxations(12, seed: 0x12_04).enumerated() {
            let result = try await roundsRun(solved)
            #expect(result.lp.m == solved.lp.m + result.cuts.count, "model \(k)")
            let names = (0..<result.cuts.count).map { "cut\($0 + 1)" }
            #expect(Array(result.lp.names.rows.suffix(names.count)) == names, "model \(k)")
            for (i, cut) in result.cuts.enumerated() {
                let row = result.lp.aT.range(ofColumn: solved.lp.m + i)
                #expect(Array(result.lp.aT.rowIndex[row]) == cut.columns, "model \(k), cut \(i)")
                #expect(Array(result.lp.aT.values[row]) == cut.coefficients, "model \(k), cut \(i)")
                #expect(result.lp.rl[solved.lp.m + i] == cut.lower, "model \(k), cut \(i)")
            }
            #expect(result.summary.applied.values.reduce(0, +) == result.cuts.count, "model \(k)")
            let cold = try await Simplex(.dual, presolve: false).solve(result.lp)
            let reference = -(try #require(cold.objectiveValue))
            let objective = zip(result.lp.c, result.x).reduce(result.lp.c0) { $0 + $1.0 * $1.1 }
            #expect(relativelyClose(objective, reference, 1e-9) && relativelyClose(result.bound, reference, 1e-9), "model \(k)")
            let again = try await roundsRun(solved)
            #expect(roundsSame(again, result), "model \(k): a second run differs")
        }
    }

    /// Row CUT-12.3. 3 ≤ 2x + 2y ≤ 3.5 has points and no integer one. The cut x + y ≥ 2 leaves
    /// none: the result says so, with the LP that has no point.
    @Test func anInfeasibleCutLPIsReported() async throws {
        let lp = denseMIP(c: [1, 2], rows: [[2, 2]], rl: [3], ru: [3.5], xu: [3, 3], integer: [0, 1])
        #expect(try #require(IntegerEnumeration.feasiblePoints(of: lp)).isEmpty)
        let solved = try await roundsRoot(lp)
        let result = try await roundsRun(solved)
        #expect(result.infeasible)
        #expect(result.summary.rounds == 1 && !result.cuts.isEmpty && result.lp.m == lp.m + result.cuts.count)
        #expect(result.basis.status.count == result.lp.n + result.lp.m)
        #expect(result.bound == loopObjective(solved) && result.summary.rootBoundAfter == result.bound)
        let cold = try await Simplex(.dual, presolve: false).solve(result.lp)
        #expect(cold.status == .infeasible)
    }

    /// Row CUT-12.3. With a budget that the first rounds keep to and a later one does not, the
    /// result is that of the rounds before it, and the iterations of the lost one are counted.
    @Test func aResolveAtItsBudgetKeepsThePreviousRound() async throws {
        var (atFirst, later) = (0, 0)
        for (k, solved) in try await solvedRelaxations(12, seed: 0x12_04).enumerated() {
            let all = try await roundsRun(solved)
            for limit in [1, 2, 3, 4] {
                let limited = try await roundsRun(solved, iterationLimit: limit)
                let finished = limited.summary.rounds
                if finished == all.summary.rounds { continue }
                if finished == 0 { atFirst += 1 } else { later += 1 }
                let before = try await roundsRun(solved, Cuts(maxRounds: finished))
                #expect(limited.x == before.x && limited.basis == before.basis, "model \(k), limit \(limit)")
                #expect(limited.bound == before.bound && roundsSame(limited.cuts, before.cuts), "model \(k), limit \(limit)")
                #expect(limited.lp.m == before.lp.m && !limited.infeasible, "model \(k), limit \(limit)")
                #expect(limited.summary.applied == before.summary.applied, "model \(k), limit \(limit)")
                #expect(limited.summary.lpIterations == before.summary.lpIterations + limit, "model \(k), limit \(limit)")
            }
        }
        #expect(atFirst >= 3 && later >= 3, "\(atFirst) lost at the first round, \(later) later")
    }

    /// What the propagated bounds can cost (`C6_tighter_bounds_cost`): min y, 2x + y = 1 over
    /// integers, x in [−1, 1], y in [0, 3]. The LP ends at (1/2, 0). The rows imply x ≤ 0 and y ≥ 1,
    /// and measured from y = 1 the tableau row has no fraction: no cut. With the problem's own
    /// bounds the row gives y ≥ 1, the optimum. So does the LP that has the propagated bounds as
    /// its own, without a cut. (`theLoopLosesNoCutToThePropagatedBounds` fails on the first.)
    @Test func propagatedBoundsCanCostTheCutOfARow() async throws {
        let lp = denseMIP(c: [0, 1], rows: [[2, 1]], rl: [1], ru: [1], xl: [-1, 0], xu: [1, 3], integer: [0, 1])
        let solved = try await roundsRoot(lp)
        #expect(abs(solved.x[0] - 0.5) <= 1e-9 && abs(solved.x[1]) <= 1e-9)
        let bounds = CutLoop.propagatedBounds(of: lp, tolerances: .default)
        #expect(bounds.lower == [-1, 1] && bounds.upper == [0, 3])
        let asBuilt = try await roundsRun(solved)
        #expect(asBuilt.summary.rounds == 0 && asBuilt.summary.gomoryRowsRefused == [.fraction: 1])
        let own = try await roundsRun(solved) { result in
            CutLoop.separate(
                lp: result.lp, x: result.x, basis: result.basis, propagated: nil, options: .default,
                tolerances: .default)
        }
        #expect(own.summary.rounds >= 1 && abs(own.bound - 1) <= 1e-6, "\(own.bound)")
        let tightened = try await roundsRoot(lp.withColumnBounds(xl: bounds.lower, xu: bounds.upper))
        #expect(abs(loopObjective(tightened) - 1) <= 1e-9)
    }

    // MARK: CUT-12.4: the stall

    /// min −scale·x, x ≤ 2.5, x an integer in [0, 10], and a separator whose k-th round (from 0)
    /// moves the LP optimum from where it is down by `steps[k]`, 4e-5 after the last.
    private func roundsStall(
        scale: Double = 1, steps: [Double] = [], _ options: Cuts = .default
    ) async throws -> CutLoopResult {
        let lp = denseMIP(c: [-scale], rows: [[1]], rl: [-inf], ru: [2.5], xu: [10], integer: [0])
        return try await roundsRun(try await roundsRoot(lp), options) { result in
            let step = result.summary.rounds < steps.count ? steps[result.summary.rounds] : 4e-5
            var cut = Cut(columns: [0], coefficients: [1], atMost: result.x[0] - step, family: .gomory)
            cut.setEfficacy(at: result.x)
            return ([cut], [])
        }
    }

    /// Row CUT-12.4. Cuts that hold (x ≤ 2 at every integer point) and are barely violated: three
    /// rounds that each move the bound by 4e-5, under 1e-4·2.5, and no fourth.
    @Test func theLoopStopsWhenTheBoundStalls() async throws {
        let result = try await roundsStall()
        #expect(result.summary.rounds == 3 && result.cuts.count == 3)
        #expect(abs(result.x[0] - (2.5 - 3 * 4e-5)) <= 1e-9)
        #expect(result.summary.separated[.gomory] == 3)
    }

    /// The three rounds are three in a row: one that moves the bound by enough starts the count
    /// again.
    @Test func aRoundThatMovesTheBoundStartsTheCountAgain() async throws {
        let result = try await roundsStall(steps: [4e-5, 4e-5, 0.1])
        #expect(result.summary.rounds == 6)
        let never = try await roundsStall(steps: [Double](repeating: 0.01, count: 10))
        #expect(never.summary.rounds == 10)
    }

    /// The threshold is 1e-4 of the bound's magnitude, and 1e-4 itself for a bound below 1.
    @Test func theStallIsRelativeToTheBound() async throws {
        // |bound| about 25,000: moves of 2 are stalled (under 2.5), moves of 3 are not.
        #expect(try await roundsStall(scale: 1e4, steps: [Double](repeating: 2e-4, count: 10)).summary.rounds == 3)
        #expect(try await roundsStall(scale: 1e4, steps: [Double](repeating: 3e-4, count: 10)).summary.rounds == 10)
        // |bound| about 0.025: moves of 9e-5 are stalled, though 1e-4 of the bound is 2.5e-6.
        #expect(try await roundsStall(scale: 1e-2, steps: [Double](repeating: 9e-3, count: 10)).summary.rounds == 3)
        #expect(try await roundsStall(scale: 1e-2, steps: [Double](repeating: 1.1e-2, count: 10)).summary.rounds == 10)
    }

    /// A round can have a bound below the one before (a bound, not the objective): the larger is
    /// kept, so a start from a bound above the objective of every round never moves.
    @Test func theLargerBoundIsKept() async throws {
        let solved = try await roundsRoot(roundsKnapsack())
        var gate = WorkGate(deadline: .none)
        let result = try await CutLoop.runCutLoop(
            lp: solved.lp, x: solved.x, basis: solved.basis, objective: -20.5, options: .default, tolerances: .default,
            context: SolveContext(), gate: &gate)
        #expect(result.bound == -20.5 && result.summary.rootBoundAfter == 20.5)
        // From no bound at all the first round's is taken.
        let fresh = try await CutLoop.runCutLoop(
            lp: solved.lp, x: solved.x, basis: solved.basis, objective: -inf, options: .default, tolerances: .default,
            context: SolveContext(), gate: &gate)
        #expect(fresh.bound > -22 && fresh.bound.isFinite && fresh.summary.rootBoundBefore == inf)
    }

    /// An LP that the simplex gives up on is a round that did not finish, like one at its budget.
    @Test func aResolveThatFailsKeepsThePreviousRound() async throws {
        let (solved, cuts) = try #require(try await loopWideCase(seed: 1136))
        let outcome = try await loopResolve(solved, with: cuts)
        guard case .numericalFailure = outcome.status else {
            Issue.record("\(outcome.status): another LP is needed for this test")
            return
        }
        let options = Cuts(maxCutsPerRound: cuts.count, maxParallelism: 1)
        let result = try await roundsRun(solved, options) { _ in (cuts, []) }
        #expect(result.summary.rounds == 0 && result.cuts.isEmpty && !result.infeasible)
        #expect(result.x == solved.x && result.basis == solved.basis && result.lp.m == solved.lp.m)
        #expect(result.summary.lpIterations > 0 && result.summary.applied.isEmpty)
    }

    // MARK: CUT-12.5: a stop

    /// Row CUT-12.5. With the flag raised, or the deadline passed, before the call: no round, the
    /// LP as it came, nothing thrown and nothing separated.
    @Test func aStopInsideTheLoopIsNotAnError() async throws {
        let solved = try await roundsRoot(roundsKnapsack())
        let flag = StopFlag()
        flag.set()
        var raised = WorkGate(deadline: .none)
        raised.stopFlag = flag
        let separated = StopFlag()
        for gate in [raised, WorkGate(deadline: Deadline(uptimeNanoseconds: 0))] {
            var gate = gate
            let result = try await CutLoop.runCutLoop(
                lp: solved.lp, x: solved.x, basis: solved.basis, objective: -22, options: .default,
                tolerances: .default, context: SolveContext(),
                separator: { _ in
                    separated.set()
                    return ([], [])
                }, gate: &gate)
            #expect(result.summary.withoutTime == .empty && result.x == solved.x && result.lp.m == solved.lp.m)
        }
        #expect(!separated.isSet, "a round was separated after the stop")
    }

    /// A stop inside the third round, before its re-solve, leaves the first two.
    @Test func aStopInAReSolveKeepsTheRoundsThatFinished() async throws {
        let solved = try #require(
            try await solvedRelaxations(12, seed: 0x12_04).asyncFirst(where: { try await roundsRun($0).summary.rounds > 2 }))
        let propagated = CutLoop.propagatedBounds(of: solved.lp, tolerances: .default)
        let flag = StopFlag()
        var gate = WorkGate(deadline: .none, checkEvery: 1)
        gate.stopFlag = flag
        let stopped = try await CutLoop.runCutLoop(
            lp: solved.lp, x: solved.x, basis: solved.basis, objective: loopObjective(solved), options: .default,
            tolerances: .default, context: SolveContext(),
            separator: { result in
                if result.summary.rounds == 2 { flag.set() }
                return CutLoop.separate(
                    lp: result.lp, x: result.x, basis: result.basis, propagated: propagated, options: .default,
                    tolerances: .default)
            }, keepingSlackCuts: true, gate: &gate)
        let two = try await roundsRun(solved, Cuts(maxRounds: 2))
        #expect(stopped.summary.rounds == 2 && stopped.x == two.x && stopped.basis == two.basis)
        #expect(stopped.bound == two.bound && roundsSame(stopped.cuts, two.cuts) && stopped.lp.a == two.lp.a)
        #expect(stopped.summary.lpIterations == two.summary.lpIterations)
    }
}

extension Array {
    /// The first element for which `predicate` holds.
    fileprivate func asyncFirst(where predicate: (Element) async throws -> Bool) async rethrows -> Element? {
        for element in self where try await predicate(element) { return element }
        return nil
    }
}
