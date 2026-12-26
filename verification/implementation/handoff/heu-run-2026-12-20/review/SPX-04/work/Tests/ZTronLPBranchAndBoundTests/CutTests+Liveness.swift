// Cuts and the gate (specification v0.2 §6.8; rows CUT-16.1 and CUT-16.2): a stop inside a
// separator keeps the cuts found so far, and a stop inside the loop ends the loop and not the
// search.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    /// Row CUT-16.1. With the gate's stop flag raised before the call, each separator tries
    /// its first row and returns the cuts of it, without throwing; without the flag it tries
    /// every row.
    @Test func aStopInsideSeparationKeepsTheCutsSoFar() throws {
        // Gomory: the two candidate rows of the textbook example of Conforti, Cornuéjols and
        // Zambelli (both columns basic at (1.3, 3.3)).
        let lp = denseMIP(
            c: [5.5, 2.1], rows: [[-1, 1], [8, 2]], rl: [-.infinity, -.infinity], ru: [2, 17], xu: [10, 10],
            integer: [0, 1], sense: .maximize)
        let basis = Basis(status: [.basic, .basic, .atUpper, .atUpper], basic: [0, 1])
        let x = [-0.2 * 2 + 0.1 * 17, 0.8 * 2 + 0.1 * 17]
        let all = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 10, minEfficacy: 0)
        try #require(all.cuts.count + all.refused.count == 2)
        let flag = StopFlag()
        var stopped = WorkGate(deadline: .none)
        stopped.stopFlag = flag
        flag.set()
        let some = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 10, minEfficacy: 0, gate: &stopped)
        #expect(some.cuts.count + some.refused.count == 1, "one row tried")
        // A gate that does not stop gives the whole answer.
        var running = WorkGate(deadline: .none)
        let same = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 10, minEfficacy: 0, gate: &running)
        #expect(same.cuts.count == all.cuts.count && same.refused.count == all.refused.count)

        // Covers: two copies of one knapsack row, each with a violated cover at (1, 1, 0.5, 0).
        let knapsack = denseMIP(
            c: [8, 11, 6, 4], rows: [[5, 7, 4, 3], [5, 7, 4, 3]], rl: [-.infinity, -.infinity], ru: [14, 14],
            xu: [1, 1, 1, 1], integer: [0, 1, 2, 3], sense: .maximize)
        let point = [1, 1, 0.5, 0]
        let covers = KnapsackCoverCuts.coverCuts(lp: knapsack, x: point, feasibility: 1e-9, minEfficacy: 0)
        try #require(covers.count == 2)
        var stoppedAgain = WorkGate(deadline: .none)
        stoppedAgain.stopFlag = flag
        let first = KnapsackCoverCuts.coverCuts(
            lp: knapsack, x: point, feasibility: 1e-9, minEfficacy: 0, gate: &stoppedAgain)
        #expect(first.count == 1, "the cuts of the first row")
    }

    /// The loop, given a gate that has stopped before its first round, ends with no round and
    /// throws nothing: the search goes on from the root it has (row CUT-16.2).
    @Test func aStoppedGateEndsTheLoopWithoutARound() async throws {
        let lp = roundsKnapsack()
        var context = SolveContext()
        context.threads = 1
        let solved = try await Simplex(.dual, presolve: false).solve(lp, context: context)
        var gate = WorkGate(deadline: .after(seconds: 0))
        let loop = try await CutLoop.runCutLoop(
            lp: lp, x: solved.base.primal ?? [], basis: solved.basis, objective: solved.base.objectiveValue ?? 0,
            options: .default, tolerances: .default, context: context, gate: &gate)
        #expect(loop.summary.rounds == 0)
        #expect(!loop.infeasible)
    }
}

extension CutTests {
    /// CUT-16 review, finding 4: after a stop in the Gomory separator `separate` does not try the
    /// covers. On the knapsack the covers find cuts at the LP optimum; with the gate stopped
    /// before the call the answer has none of them.
    @Test func aStopInTheGomorySeparatorSkipsTheCovers() async throws {
        let solved = try await roundsRoot(roundsKnapsack())
        let all = CutLoop.separate(
            lp: solved.lp, x: solved.x, basis: solved.basis, propagated: nil, options: .default, tolerances: .default)
        try #require(all.cuts.contains { $0.family == .knapsackCover }, "no cover at the knapsack's optimum")
        let flag = StopFlag()
        flag.set()
        var gate = WorkGate(deadline: .none)
        gate.stopFlag = flag
        let stopped = CutLoop.separate(
            lp: solved.lp, x: solved.x, basis: solved.basis, propagated: nil, options: .default, tolerances: .default,
            gate: &gate)
        #expect(!stopped.cuts.contains { $0.family == .knapsackCover })
    }

    /// CUT-16 review, finding 6: a passed deadline and a cancelled task stop the separators as a
    /// raised flag does (`pendingStop` answers all three): one row tried.
    @Test func aDeadlineOrACancellationStopsTheSeparatorToo() async throws {
        let lp = denseMIP(
            c: [5.5, 2.1], rows: [[-1, 1], [8, 2]], rl: [-.infinity, -.infinity], ru: [2, 17], xu: [10, 10],
            integer: [0, 1], sense: .maximize)
        let basis = Basis(status: [.basic, .basic, .atUpper, .atUpper], basic: [0, 1])
        let x = [-0.2 * 2 + 0.1 * 17, 0.8 * 2 + 0.1 * 17]
        var late = WorkGate(deadline: .after(seconds: 0))
        let byDeadline = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 10, minEfficacy: 0, gate: &late)
        #expect(byDeadline.cuts.count + byDeadline.refused.count == 1, "deadline")
        let task = Task { () -> Int in
            withUnsafeCurrentTask { $0?.cancel() }
            var gate = WorkGate(deadline: .none)
            let r = GomoryCuts.gomoryCuts(lp: lp, basis: basis, x: x, limit: 10, minEfficacy: 0, gate: &gate)
            return r.cuts.count + r.refused.count
        }
        #expect(await task.value == 1, "cancellation")
    }
}

extension CutTests {
    /// CUT-16 review, finding 1 (medium, not reproduced): the reviewer read that a stop landing
    /// while a round separates could still see that round applied, since `nextRound` does not
    /// look at the gate after the separation and the re-solve may end before its first check.
    /// Here the stop flag is raised by the separator of round k + 1, which returns its cuts, on a
    /// gate whose stride has grown as in the root LP's solve; on every k the loop ends with k
    /// rounds (row CUT-16.2, "the previous round"). A guard, green on the code as it stands.
    @Test(arguments: 1...8)
    func aStopRaisedDuringSeparationEndsTheLoopWithThePreviousRound(_ k: Int) async throws {
        let solved = try await roundsRoot(
            InstanceGenerator.randomMILP(rows: 8, columns: 30, seed: 17, upper: 1))
        let flag = StopFlag()
        let separator: @Sendable (CutLoopResult) -> CutLoop.Separation = { result in
            let found = CutLoop.separate(
                lp: result.lp, x: result.x, basis: result.basis, propagated: nil, options: .default,
                tolerances: .default)
            if result.summary.rounds == k { flag.set() }
            return found
        }
        var gate = WorkGate(deadline: .none)
        gate.stopFlag = flag
        // In the search the gate comes to the loop from the root LP's solve, whose iterations
        // have lengthened its stride (up to 64 ticks between checks); the same here.
        for _ in 0..<20_000 { try await gate.tick() }
        let loop = try await CutLoop.runCutLoop(
            lp: solved.lp, x: solved.x, basis: solved.basis, objective: loopObjective(solved),
            options: .default, tolerances: .default, context: SolveContext(), separator: separator,
            keepingSlackCuts: true, gate: &gate)
        try #require(flag.isSet, "the loop ended before round \(k + 1)")
        #expect(loop.summary.rounds == k, "\(loop.summary.rounds) rounds after a stop raised in round \(k + 1)")
    }
}
