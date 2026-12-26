// "Unbounded" of the interior point method at a point that the checker of specification v0.2 §13.4 accepts, by a ray that may
// hold within a tolerance only: the crossover's vertex and presolve's claim go through the step of the simplex's
// (`Simplex.unboundedWithinTheCheck`; the repair of `aModelWithAnOptimumIsNotCalledUnbounded`). The seeded
// family is in `UnboundedByAToleranceRayFamiliesTests` of the search's target.

import Testing
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedByAToleranceRayInteriorTests {
    static let inf = Double.infinity

    /// Of the nearly parallel rows: 233, 357 and 1416 have an optimum behind the ray, and 559 one so far out that no run
    /// ends there.
    static let models: [Int: CompiledLP] = [
        233: WithinTheCheckInteriorPointFindingTests.model(
            [
                [3, -2.0000000001], [0.8999999999189999, -0.6], [0.8999999999999999, -0.6], [-1.5, 1], [1, -1],
            ],
            rl: [999.999999, 300.0000003, 300, -inf, -inf], ru: [inf, inf, 300.075, -499.9999995, 3], c: [0, -1],
            xl: [0, 0], xu: [inf, inf]),
        357: WithinTheCheckInteriorPointFindingTests.model(
            [
                [300, 0.21, 0.03], [3000.0000001500002, 2.0999999999999996, 0.30000000000000004],
                [-1000.00000005, -0.7, -0.1],
            ],
            rl: [-1.499999955, -16.5, 4.9999989], ru: [-1.4249999549999999, -10.5, 4.999999], c: [0.5, -1, 1],
            xl: [0, -10000, -inf], xu: [inf, 10000, inf]),
        559: WithinTheCheckInteriorPointFindingTests.model(
            [[-2, 0.1], [-2, 0.1], [-0.6, 0.03]], rl: [-inf, 999.99999995, 300],
            ru: [999.99999995, inf, 300.00000002999997], c: [0.5, 0.5], xl: [-inf, -inf], xu: [inf, inf]),
        1416: WithinTheCheckInteriorPointFindingTests.model(
            [[1000, 0.1, 0.7], [1000, 0.1, 0.7], [2999.99999973, 0.30000000000000004, 2.0999999999999996]],
            rl: [0.99999995, -inf, 2.99999985], ru: [0.99999995, 1.5, inf], c: [0, 1, 1], xl: [0, 0, -inf],
            xu: [inf, inf, inf]),
    ]

    static func said(_ answer: InteriorPointAnalysis) -> [String] {
        answer.warnings.filter { $0.hasPrefix("the checker accepts the point of \"unbounded\"") }
    }

    /// The optimum of exact arithmetic is the answer, and its basis comes with it: as given, and for 1416 with every
    /// bound moved out by 0.999 of the limit, where the optimum as given is 7.6.
    @Test(arguments: [(233, -1388883099.024651), (357, -270040.8675716517), (1416, -31712.90850917375)], [true, false])
    func theOptimumBehindTheRayIsTheAnswerOfTheInteriorPointToo(
        _ set: (model: Int, optimum: Double), _ presolve: Bool
    ) async throws {
        let lp = try #require(Self.models[set.model])
        let answer = try await InteriorPoint(presolve: presolve).solve(lp, context: SolveContext())
        let said = Self.said(answer)
        #expect(answer.status == .optimal && said.count == 1, "\(answer.status) \(answer.warnings)")
        #expect(said.allSatisfy { $0.contains("and the answer is the optimum of that run") }, "\(said)")
        #expect(said.allSatisfy { $0.contains("moved out by 0.999 of it") == (set.model == 1416) }, "\(said)")
        #expect(WithinTheCheckInteriorPointTests.miss(answer.primal ?? [], lp) <= 1)
        #expect(abs((answer.objectiveValue ?? .nan) - set.optimum) <= 1e-9 * abs(set.optimum), "\(answer.objectiveValue ?? .nan)")
        #expect(answer.presolveRay == nil && answer.crossover?.status == .optimal)
        #expect(answer.crossover?.primal == answer.primal && answer.crossover?.primalRay == nil)
    }

    /// Presolve's own claim is asked for a proof as well, and one that is not found leaves it with its point and its
    /// ray, and a warning: 559 is wrongly unbounded, by a direction that goes to a side by the rounding of a decimal.
    @Test(arguments: [InteriorPoint(), InteriorPoint(crossover: .none)])
    func aClaimOfPresolvesThatIsNotProvedSaysSo(_ engine: InteriorPoint) async throws {
        let lp = try #require(Self.models[559])
        let answer = try await engine.solve(lp, context: SolveContext())
        let said = Self.said(answer)
        #expect(answer.status == .unbounded && said.count == 1, "\(answer.status) \(answer.warnings)")
        #expect(said.allSatisfy { $0.hasSuffix("; the answer is as it was, and the claim is not proved") }, "\(said)")
        #expect(WithinTheCheckInteriorPointTests.miss(answer.primal ?? [], lp) <= 1 && answer.crossover == nil)
        #expect(lp.wholeRay(near: try #require(answer.presolveRay)) == nil)
    }

    /// Typed in decimals, unbounded, and solved by presolve alone, at the logical basis, which is no vertex of that
    /// ray: 2.4x + 4.7y − 3.81z − 6.96t = −20.77 and 7.93x + 2.45y ≥ 20.28 at the cost −1.4x − 3.6y − 0.9z − w. A later
    /// run has a ray that is proved. The status and the point are presolve's, and the ray is that run's.
    @Test(arguments: [InteriorPoint(), InteriorPoint(crossover: .none)])
    func theRayOfALaterRunIsGivenWithPresolvesPoint(_ engine: InteriorPoint) async throws {
        let lp = WithinTheCheckInteriorPointFindingTests.model(
            [[2.4, 4.7, -3.81, 0, -6.96], [7.93, 2.45, 0, 0, 0]], rl: [-20.77, 20.28], ru: [-20.77, Self.inf],
            c: [-1.4, -3.6, -0.9, -1, 0], xl: [0, 0, -4.8, -Self.inf, 0], xu: [Self.inf, Self.inf, 1, -0.3, Self.inf])
        let answer = try await engine.solve(lp, context: SolveContext())
        let said = Self.said(answer)
        #expect(answer.status == .unbounded && said.count == 1, "\(answer.status) \(answer.warnings)")
        #expect(said.allSatisfy { $0.hasSuffix("beside it is one that holds with no tolerance") }, "\(said)")
        let point = [0, 8.277551020408163, 1, -0.3, 8.026507154585971], x = answer.primal ?? []
        #expect(x.count == lp.n && zip(x, point).allSatisfy { abs($0 - $1) <= 1e-12 }, "\(x)")
        let vertex = try #require(answer.crossover)
        #expect(answer.presolveRay == nil && vertex.primal == answer.primal && vertex.primalRay?.count == lp.n)
        #expect(lp.provingRay(from: vertex.primalRay ?? [], tolerance: 1e-9) != nil)
    }

    /// Healthy claims have no word and keep what they have, by all three ways: a ray in whole numbers, and one that
    /// is proved in decimals from the crossover's vertex.
    @Test func aHealthyClaimIsNotSolvedAgain() async throws {
        let whole = WithinTheCheckInteriorPointFindingTests.model(
            [[1, -1]], rl: [-1], ru: [2], c: [-1, 0], xl: [0, 0], xu: [Self.inf, Self.inf])
        let decimal = WithinTheCheckInteriorPointFindingTests.model(
            [[0.3, -0.7], [0.6, -1.4]], rl: [0.5, -Self.inf], ru: [0.5, 1], c: [-1, 0], xl: [0, 0], xu: [Self.inf, Self.inf])
        for (lp, isWhole) in [(whole, true), (decimal, false)] {
            for engine in [InteriorPoint(), InteriorPoint(presolve: false), InteriorPoint(crossover: .none)] {
                let answer = try await engine.solve(lp, context: SolveContext())
                #expect(Self.said(answer).isEmpty, "\(answer.warnings)")
                guard answer.status == .unbounded else { continue }
                let ray = try #require(answer.crossover?.primalRay ?? answer.presolveRay)
                #expect((lp.wholeRay(near: ray) != nil) == isWhole, "\(ray)")
            }
        }
    }
}
