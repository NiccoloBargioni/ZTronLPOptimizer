// What the cut loop's result carries for the search (CUT-14.2, CUT-14.4): the objective and
// the reduced costs of its last re-solve, and its bound after each round.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    // MARK: CUT-14.2: the objective and the reduced costs of the last re-solve

    /// A loop that made a round hands back the objective of its last re-solve, which is the
    /// value of its point, and one reduced cost for each column and each row of its LP. A
    /// loop without a round hands back neither.
    @Test func theResultCarriesTheObjectiveAndTheReducedCostsOfItsLastReSolve() async throws {
        var rounds = 0
        for (k, solved) in try await roundsRelaxations(seed: 0x14_02).enumerated() {
            for keeping in [false, true] {
                let result = try await roundsRun(solved, keepingSlackCuts: keeping)
                guard result.summary.rounds > 0, !result.infeasible else { continue }
                rounds += 1
                let objective = try #require(result.objective, "LP \(k)")
                let value = zip(result.lp.c, result.x).reduce(result.lp.c0) { $0 + $1.0 * $1.1 }
                #expect(abs(objective - value) <= 1e-9 * max(1, abs(value)), "LP \(k): \(objective), the point has \(value)")
                let d = try #require(result.reducedCosts, "LP \(k)")
                #expect(d.count == result.lp.n + result.lp.m, "LP \(k): \(d.count) reduced costs")
                // A basic column has no reduced cost.
                for index in result.basis.basic { #expect(abs(d[Int(index)]) <= 1e-9, "LP \(k), column \(index): \(d[Int(index)])") }
            }
        }
        #expect(rounds >= 60, "\(rounds) results with a round")
        // An integral root: no round, and nothing of a re-solve.
        let none = try await roundsRun(try await roundsRoot(lastResolveCorner), keepingSlackCuts: false)
        #expect(none.summary.rounds == 0 && none.objective == nil && none.reducedCosts == nil && none.roundBounds.isEmpty)
    }

    /// min −x − y, x ≤ 2, x + 2y ≤ 8, integers in [0, 9]: the LP optimum (2, 3) is integral.
    var lastResolveCorner: CompiledLP {
        denseMIP(
            c: [-1, -1], rows: [[1, 0], [1, 2]], rl: [-.infinity, -.infinity], ru: [2, 8], xu: [9, 9], integer: [0, 1])
    }

    /// The reduced costs handed back are those of the LP handed back at the basis handed back:
    /// the engine's run on it from that basis, where it takes no pivot, gives the same numbers
    /// to 1e-7 of the largest cost. (It takes a pivot on about 1 result in 100, §13.17 item 47.)
    @Test func theReducedCostsAreThoseOfTheLPWithoutTheSlackCuts() async throws {
        var (compared, dropped) = (0, 0)
        for (k, solved) in try await roundsRelaxations(seed: 0x14_03).enumerated() {
            let result = try await roundsRun(solved, keepingSlackCuts: false)
            guard result.summary.rounds > 0, !result.infeasible, let d = result.reducedCosts else { continue }
            var gate = WorkGate(deadline: .none)
            var engine = Simplex(.dual, presolve: false).makeEngine(for: result.lp, context: SolveContext())
            let outcome = try await engine.run(
                method: .dual, warmStart: .basis(result.basis), cutoff: nil, iterationLimit: nil, gate: &gate)
            guard case .optimal = outcome.status, outcome.iterations == 0 else { continue }
            compared += 1
            if result.summary.kept < result.summary.applied.values.reduce(0, +) { dropped += 1 }
            let scale = max(1, result.lp.c.map { abs($0) }.max() ?? 0)
            let worst = zip(d, outcome.d).map { abs($0 - $1) }.max() ?? 0
            #expect(d.count == outcome.d.count && worst <= 1e-7 * scale, "LP \(k): the reduced costs differ by \(worst)")
        }
        #expect(compared >= 30 && dropped >= 20, "\(compared) results compared, \(dropped) of them without a slack cut that went")
    }

    /// The dropping takes the reduced costs of the logicals that go and leaves the others, as
    /// it does with the statuses; a list of another length is not handed on.
    @Test func droppingTakesTheReducedCostsOfTheCutsThatGo() async throws {
        var lost = 0
        for (k, solved) in try await roundsRelaxations(seed: 0x14_04).enumerated() {
            let whole = try await roundsRun(solved, keepingSlackCuts: true)
            guard whole.summary.rounds > 0, !whole.infeasible, let d = whole.reducedCosts else { continue }
            let (n, m) = (solved.lp.n, solved.lp.m)
            let binding = CutLoop.bindingCuts(of: whole, originalRows: m)
            let reduced = CutLoop.droppingSlackCuts(whole, original: solved.lp)
            #expect(reduced.reducedCosts == Array(d[..<(n + m)]) + binding.map { d[n + $0] }, "LP \(k)")
            #expect(reduced.reducedCosts?.count == n + reduced.lp.m, "LP \(k)")
            #expect(reduced.objective == whole.objective && reduced.roundBounds == whole.roundBounds, "LP \(k)")
            guard binding.count < whole.cuts.count else { continue }
            lost += 1
            var short = whole
            short.reducedCosts = Array(d.dropLast())
            #expect(CutLoop.droppingSlackCuts(short, original: solved.lp).reducedCosts == nil, "LP \(k)")
            var none = whole
            none.reducedCosts = nil
            #expect(CutLoop.droppingSlackCuts(none, original: solved.lp).reducedCosts == nil, "LP \(k)")
        }
        #expect(lost >= 20, "\(lost) results lost a cut")
    }

    // MARK: CUT-14.4: the bound after each round

    /// One bound for each round that finished, never decreasing, never below the bound handed
    /// in, the last of them the bound of the result; none without a round. The bound after
    /// round k is the bound of the loop that may make k rounds.
    @Test func theResultCarriesTheBoundOfEveryRound() async throws {
        var (rounds, raised) = (0, 0)
        for (k, solved) in try await roundsRelaxations(seed: 0x14_05).enumerated() {
            let result = try await roundsRun(solved)
            let bounds = result.roundBounds
            #expect(bounds.count == result.summary.rounds, "LP \(k): \(bounds.count) bounds, \(result.summary.rounds) rounds")
            guard let last = bounds.last else { continue }
            rounds += 1
            #expect(last == result.bound && bounds[0] >= loopObjective(solved), "LP \(k): \(bounds)")
            #expect(zip(bounds, bounds.dropFirst()).allSatisfy { $0 <= $1 }, "LP \(k): \(bounds)")
            if last > loopObjective(solved) { raised += 1 }
            if k % 8 == 0 {
                for round in 1...bounds.count {
                    let shorter = try await roundsRun(solved, Cuts(maxRounds: round))
                    #expect(shorter.roundBounds == Array(bounds.prefix(round)), "LP \(k), \(round) rounds")
                }
            }
        }
        #expect(rounds >= 30 && raised >= 30, "\(rounds) loops with a round, \(raised) raised the bound")
    }

    /// A round that ends infeasible has an entry too: the bound of the round before.
    @Test func anInfeasibleRoundKeepsTheBoundOfTheRoundBefore() async throws {
        var infeasible = 0
        for k in [4, 19, 29] {
            let solved = try await roundsRoot(validityModel(k))
            let result = try await roundsRun(solved)
            guard result.infeasible else { continue }
            infeasible += 1
            let bounds = result.roundBounds
            #expect(bounds.count == result.summary.rounds && bounds.count >= 2, "model \(k): \(bounds)")
            #expect(bounds.last == result.bound && bounds.last == bounds.dropLast().last, "model \(k): \(bounds)")
        }
        #expect(infeasible >= 2)
    }
}
