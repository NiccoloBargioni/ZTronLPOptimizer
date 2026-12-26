// The repair of the high finding of the review of group DEF-01 "a healthy answer is lost to the
// second solve", through the interior point: the crossover's vertex is asked for what the postsolve
// added to it, and a second solve that ends without an answer takes none away. The simplex's half
// is in `CarriedMissTests.swift` of ZTronLPSimplexTests. Target: ZTronLPInteriorPointTests.

import Testing
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint
import ZTronLPNumerics
@testable import ZTronLPSimplex

@Suite struct CarriedMissInteriorPointTests {
    typealias G = ReviewDEF01GroupIP

    /// Seeds the review did not use, 160 healthy LPs over 6 and 8 decades. (Of the review's 160, 12
    /// were solved again before the repair and one answer was lost.) One is solved again, 2167: its
    /// vertex has a dual of 1.6e-7 on a row with room, and a dominated column has 14 times that
    /// (`Presolve.carriedMisses` says why such a column carries nothing). No answer is lost to it.
    @Test func noHealthyVertexIsLostOnOtherSeeds() async throws {
        var solved = 0, excused = 0
        var again: [String] = [], lost: [String] = []
        for s in 2_000..<2_400 where (s / 5) % 5 >= 3 {
            let planted = G.healthy(s)
            let answer = try await InteriorPoint().solve(planted.lp)
            solved += 1
            if answer.postsolveViolation != nil && answer.postsolveRepairs == 0 { excused += 1 }
            guard answer.postsolveRepairs != 0 else { continue }
            again.append("s\(s)")
            if answer.status != .optimal || G.relative(answer.objectiveValue, planted.objective) > 1e-6 {
                lost.append("s\(s): \(answer.status)")
            }
        }
        print("DEF-01 other seeds, interior point: solved \(solved), a carried miss let pass \(excused), second solves \(again), lost \(lost)")
        #expect(solved == 160 && again.count <= 1 && lost.isEmpty, "\(again), \(lost)")
    }

    /// Decision D's line in numbers, as in `SecondSolveKeepsHealthyAnswersTests
    /// .theLineOfTheCheckersRuleInNumbers`: min −1e-3·x + weight·w, x in [0, 1], w fixed at 1, and
    /// the answer x = 0 with the duals 0 beside a second solve without time.
    @Test(arguments: [(1e7, true), (1.0, false)]) func aFarAnswerIsKeptWhereTheCheckersRuleHolds(weight: Double, isKept: Bool) async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0)]), c: [-1e-3, weight], xl: [0, 1], xu: [1, 1],
            rl: [-.infinity], ru: [5])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: .fixedColumns))
        #expect(!pre.isIdentityMapping)
        let vertex = SimplexAnalysis(
            base: SolveRecord(
                status: .optimal, objectiveValue: weight, bound: weight, primal: [0, 1], dual: [0],
                reducedCosts: [-1e-3, weight, 0]),
            method: .primal, basis: Basis(status: [.atLower, .fixed, .basic], basic: [2]), iterations: 3,
            phase1Iterations: 0, refactorizations: 1, degeneracy: 0, primalRay: nil, dualRay: nil)
        let first = InteriorPointAnalysis(
            base: vertex.base, iterations: 5, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: vertex)
        var stopped = SolveContext()
        stopped.timeLimit = 0
        let answer = try await InteriorPoint().certifiedAfterPostsolve(
            first, presolve: pre, on: lp, context: stopped, sink: EventSink(nil), started: Deadline.now)
        #expect(answer.postsolveRepairs == 1 && answer.postsolveViolation?.dual == 1e-3)
        #expect((answer.status == .optimal) == isKept, "\(answer.status)")
        #expect(isKept ? answer.primal == [0, 1] && answer.dual == [0] : answer.dual == nil)
        #expect(answer.warnings.contains { $0.contains("does not hold") && $0.contains(isKept ? "the answer is the postsolve's" : "is not returned") }, "\(answer.warnings)")
        // With time the second solve has the optimum, x = 1, and that is the answer.
        let replaced = try await InteriorPoint().certifiedAfterPostsolve(
            first, presolve: pre, on: lp, context: SolveContext(), sink: EventSink(nil), started: Deadline.now)
        #expect(replaced.status == .optimal && replaced.primal == [1, 1], "\(String(describing: replaced.primal))")
    }
}
