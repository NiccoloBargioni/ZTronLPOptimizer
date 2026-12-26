// What forcing rows gave up as rounding, asked again by the interior point (specification v0.2 §13.17 item 101;
// `InteriorPoint.certifiedAfterPostsolve`): the repair of the finding
// `GivenUpSlackInteriorPointFindingTests/aSlackOfRoundingThatARowMultipliesIsNotLost`.
// Target: ZTronLPInteriorPointTests.

import Testing
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct GivenUpSlackInteriorPointTests {
    /// The seeded proof: the first 256 models of `GivenUpSlackModel`, one of each shape, with the crossover and
    /// without. Every answer is the optimum of the doubles as they are stored, to 1e-6, it is a vertex of the dual
    /// simplex (`crossover`), and the checker accepts its point. Before the repair none of them was.
    @Test(arguments: [InteriorPoint.Crossover.lite, InteriorPoint.Crossover.none], 0..<4)
    func noSlackThatRowsMultiplyIsLost(_ crossover: InteriorPoint.Crossover, _ slice: Int) async throws {
        var lost: [Int] = [], beyond: [Int] = [], asked = 0
        for k in 0..<256 where (k / 8) % 4 == slice {
            let model = GivenUpSlackModel(k)
            let answer = try await InteriorPoint(crossover: crossover).solve(model.lp, context: SolveContext())
            let loss = answer.status == .optimal ? model.loss(at: answer.primal) : .infinity
            if loss > 1e-6 { lost.append(k) }
            if loss < -1e-6 { beyond.append(k) }
            if answer.defenses.contains(where: { $0.detail.contains("what forcing rows gave up") }) { asked += 1 }
            #expect(answer.crossover?.primal == answer.primal && answer.postsolveRepairs == 0, "\(k)")
            #expect(Simplex.missBeyondTheCheck(answer.primal ?? [], on: model.lp) == 0, "\(k)")
        }
        #expect(lost.isEmpty, "\(lost.count) of 64 answers are worse than the optimum: \(lost)")
        #expect(beyond.isEmpty, "\(beyond.count) of 64 answers are beyond the optimum: \(beyond)")
        #expect(asked == 64, "\(asked) of 64 were asked again")
    }

    /// Healthy, and not lost: `v ≤ z` and `z + u ≤ 0` hold v at 0 beside `v ≤ 5e14·y`, and the dual that the
    /// postsolve gives the first row says that its slack is worth 18.54. The dual simplex ends no better, and the
    /// answer stands as it was, with one warning. A row that is forcing as typed, `0.7·x + y ≤ 700`, is not asked
    /// at all.
    @Test(arguments: [InteriorPoint.Crossover.lite, InteriorPoint.Crossover.none])
    func aRightAnswerStands(_ crossover: InteriorPoint.Crossover) async throws {
        let inf = Double.infinity
        func problem(_ entries: [(row: Int, col: Int, value: Double)], ru: [Double]) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 4, cols: 5, entries), c: [0, 0, -1, 0, 0], xl: [1000, 0, 0, 0, 0],
                xu: [2000, 1, 100, 5, 5], rl: [-inf, 0, 0, -inf], ru: ru)
        }
        let rest: [(row: Int, col: Int, value: Double)] = [(0, 1, 1), (1, 2, -1), (2, 2, -1), (2, 3, 1), (3, 3, 1), (3, 4, 1)]
        let held = try await InteriorPoint(crossover: crossover).solve(
            problem([(0, 0, 0.1), (1, 1, 5e14)] + rest, ru: [100.00000000000004, inf, inf, 0]), context: SolveContext())
        #expect(held.status == .optimal && held.objectiveValue == 0 && held.primal == [1000, 0, 0, 0, 0], "\(held.status)")
        #expect(held.warnings.filter { $0.contains("which is no better; the answer is the postsolve's") }.count == 1, "\(held.warnings)")
        #expect(held.defenses.map(\.kind) == [.postsolveRepaired], "\(held.defenses)")
        let written = try await InteriorPoint(crossover: crossover).solve(
            problem([(0, 0, 0.7), (1, 1, 5e14)] + rest, ru: [700, inf, inf, 0]), context: SolveContext())
        #expect(written.status == .optimal && written.objectiveValue == 0, "\(written.status)")
        #expect(written.warnings.isEmpty && written.defenses.isEmpty, "\(written.warnings)")
    }
}
