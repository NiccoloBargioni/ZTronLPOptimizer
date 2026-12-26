// What the interior point returns as optimal, against the independent checker of specification v0.2
// §13.4: the vertex of its crossover is asked as an answer of the simplex is
// (`Simplex.withinTheCheck`; the repair of `anOptimumOfTheInteriorPointIsWithinTheCheckersLimit`).

import Foundation
import Testing
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct WithinTheCheckInteriorPointTests {
    typealias F = WithinTheCheckInteriorPointFindingTests

    /// The largest miss of a bound or a side at `x`, as a multiple of what the checker allows.
    static func miss(_ x: [Double], _ lp: CompiledLP) -> Double {
        let activity = lp.compensatedRowActivity(at: x)
        var worst = 0.0
        func see(_ value: Double, _ lower: Double, _ upper: Double) {
            if lower.isFinite { worst = max(worst, (lower - value) / (1e-6 * max(1, abs(lower)))) }
            if upper.isFinite { worst = max(worst, (value - upper) / (1e-6 * max(1, abs(upper)))) }
        }
        for j in 0..<lp.n { see(x[j], lp.xl[j], lp.xu[j]) }
        for i in 0..<lp.m { see(activity[i], lp.rl[i], lp.ru[i]) }
        return worst
    }

    static func isWarned(_ warnings: [String]) -> Bool { warnings.contains { $0.contains("that the checker allows") } }

    /// The relaxation of model 1358 of the nearly parallel rows (`WithinTheCheckTests.beyond` of the
    /// simplex's target): every point misses a row or a bound by 3.4 times the limit.
    static let beyond = F.model(
        [[1, 0.003], [1e6, 3000.0000001500002], [3000, 9.000000000000002], [3000, 9], [1, -1]],
        rl: [-0.0005, -0.00015, 3e-6, -F.inf, -F.inf], ru: [F.inf, -0.00015, F.inf, 9e-7, 3], c: [0.5, 0], xl: [-1e4, 0],
        xu: [1e4, 10])

    /// The defect: the crossover's vertex misses row 2 by 1.049 times the limit. The answer is now the
    /// one of `Simplex()`: the optimum of the rows moved out by 0.037 of the limit, and in the record,
    /// its bound, its warnings and its `crossover` it is one answer.
    @Test(arguments: [true, false])
    func aVertexBeyondTheLimitIsReplacedByANearerOne(presolve: Bool) async throws {
        let lp = F.moved294
        let twin = CompiledLP(a: lp.a, c: lp.c, sense: .maximize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
        for (problem, sign) in [(lp, 1.0), (twin, -1)] {
            let answer = try await InteriorPoint(presolve: presolve).solve(problem, context: SolveContext())
            #expect(answer.status == .optimal && answer.iterations > 0, "\(answer.status)")
            let point = try #require(answer.primal), vertex = try #require(answer.crossover)
            #expect(Self.miss(point, lp) <= 0.04, "\(Self.miss(point, lp))")
            #expect(abs(sign * (answer.objectiveValue ?? .nan) + 2.522445013765135) <= 1e-9, "\(String(describing: answer.objectiveValue))")
            #expect(answer.objectiveValue == problem.objective(at: point) && answer.bound == answer.objectiveValue)
            #expect(vertex.status == .optimal && vertex.primal == point && vertex.dual == answer.dual)
            #expect(vertex.basis.basic.count == lp.m)
            #expect(answer.warnings.filter { $0.contains("with the sides of the rows moved out by 0.037") }.count == 1, "\(answer.warnings)")
            #expect(Set(answer.warnings).count == answer.warnings.count, "\(answer.warnings)")
        }
    }

    /// Where the checker accepts no point the answer is "infeasible", with the certificate in
    /// `crossover`, as for every other "infeasible" of the interior point.
    @Test(arguments: [true, false])
    func aModelWithoutAnAcceptedPointEndsInfeasible(presolve: Bool) async throws {
        let lp = Self.beyond
        let answer = try await InteriorPoint(presolve: presolve).solve(lp, context: SolveContext())
        #expect(answer.status == .infeasible && answer.objectiveValue == nil && answer.dual == nil, "\(answer.status)")
        let ray = try #require(answer.crossover?.dualRay)
        #expect(answer.crossover?.status == .infeasible && lp.farkasCheck(ray).certifies)
        #expect(Simplex.proofThatNonePasses(ray, on: lp) == ray)
        #expect(answer.warnings.filter { $0.hasSuffix("it accepts no point") }.count == 1, "\(answer.warnings)")
    }

    /// Healthy input: 240 seeded LPs with a known optimum, rows and columns spread over up to four
    /// decades. No vertex is solved again, and every optimum is the planted one at a point within the
    /// limit: 238, as before the repair; on the other two the crossover gives up. An answer without a
    /// vertex is asked nothing.
    @Test func aVertexWithinTheLimitIsNotSolvedAgain() async throws {
        var optimal = 0
        for s in 0..<400 where (s / 5) % 5 <= 2 {
            let planted = ReviewDEF01GroupIP.healthy(s)
            let answer = try await InteriorPoint().solve(planted.lp, context: SolveContext())
            #expect(!Self.isWarned(answer.warnings), "\(s): \(answer.warnings)")
            guard answer.status == .optimal else { continue }
            optimal += 1
            #expect(ReviewDEF01GroupIP.relative(answer.objectiveValue, planted.objective) <= 1e-6, "\(s)")
            #expect(Self.miss(answer.primal ?? [], planted.lp) <= 1, "\(s)")
        }
        #expect(optimal == 238, "\(optimal)")
        let inside = try await InteriorPoint(crossover: .none).solve(F.moved294, context: SolveContext())
        #expect(inside.crossover == nil && !Self.isWarned(inside.warnings), "\(inside.status)")
    }
}
