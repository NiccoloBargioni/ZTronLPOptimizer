// The point and the ray that the interior point method gives with "unbounded" (specification v0.2 §4.1 and §13.4):
// where the checker refuses the point, the answer goes through the step of the simplex's
// (`Simplex.unboundedWithinTheCheck`; the repair of
// `anUnboundedAnswerOfTheInteriorPointHasAPointThatTheCheckerAccepts`). The seeded family is in
// `UnboundedPointFamiliesTests` of the search's target, and the way through `Automatic()` in
// `UnboundedPointAutomaticTests` of the optimizer's.

import Testing
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint
@testable import ZTronLPSimplex
import ZTronLPTestSupport

private func denseLP(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double]
) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, value) in row.enumerated() where value != 0 { entries.append((row: i, col: j, value: value)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru,
        integerColumns: [])
}

@Suite struct UnboundedPointInteriorTests {
    static let inf = Double.infinity

    /// The three ways to an answer: a claim of presolve's or of the crossover's vertex, the vertex alone, presolve's
    /// alone.
    static let engines: [(name: String, engine: InteriorPoint)] = [
        ("default", InteriorPoint()), ("no presolve", InteriorPoint(presolve: false)),
        ("no crossover", InteriorPoint(crossover: .none)),
    ]

    static func said(_ answer: InteriorPointAnalysis) -> [String] {
        answer.warnings.filter { $0.hasPrefix("the point of \"unbounded\" misses") }
    }

    /// `c·x ≥ gap` and `c·x ≤ 0`, and y ≥ 0 in no row that improves the cost forever: unbounded over the points that
    /// the checker accepts where the gap is at most twice its limit, by the ray (0, 1), and without one where it is
    /// more. Presolve claims it by itself, and the crossover's vertex without presolve. The point was the
    /// one that misses a row by the whole gap. It is one that the checker accepts, or the answer is infeasible, and
    /// a gap within the limit is left alone.
    @Test(arguments: [1e3, 1e4, 1e5], [5e-7, 1.5e-6, 1.9e-6, 2.1e-6, 1e-5])
    func aClaimOverRowsThatContradictEachOtherIsJudgedByTheLimit(_ c: Double, _ gap: Double) async throws {
        let lp = denseLP(
            c: [0, -1], rows: [[c, 0], [c, 0]], rl: [gap, -Self.inf], ru: [Self.inf, 0], xl: [-Self.inf, 0],
            xu: [Self.inf, Self.inf])
        for (name, engine) in Self.engines {
            let answer = try await engine.solve(lp, context: SolveContext())
            let said = Self.said(answer)
            let what = "\(name): \(answer.status) \(answer.primal ?? []) \(said)"
            if gap > 2e-6 {
                #expect(answer.status == .infeasible && said.count == 1, "\(what)")
                #expect(said.allSatisfy { $0.hasSuffix("it accepts no point") }, "\(what)")
                let proof = try #require(answer.crossover?.dualRay)
                #expect(proof.count == lp.m && lp.farkasCheck(proof).certifies, "\(what) \(proof)")
                #expect(answer.presolveRay == nil && answer.crossover?.primalRay == nil)
                continue
            }
            #expect(answer.status == .unbounded && answer.objectiveValue == nil, "\(what)")
            #expect(WithinTheCheckInteriorPointTests.miss(answer.primal ?? [], lp) <= 1, "\(what)")
            let ray = try #require(answer.crossover?.primalRay ?? answer.presolveRay)
            #expect(lp.wholeRay(near: ray) != nil, "\(what) \(ray)")
            if gap < 1e-6 {
                #expect(said.isEmpty, "\(what)")
            } else {
                #expect(said.count == 1 && said[0].hasSuffix("and a ray that holds with no tolerance"), "\(what)")
                #expect(answer.presolveRay == nil && lp.wholeRay(near: ray) == ray, "\(what) \(ray)")
                #expect(answer.crossover?.primal == answer.primal, "\(what)")
            }
        }
    }

    /// A gap of 1.9995 times the limit is between twice the largest share of it that a run moves the sides out by, 0.999,
    /// and twice the limit: the checker accepts a point there, no run finds it, and nothing proves that there is none.
    /// The answer is what it was, with presolve's own ray where presolve claimed it, and says that it is not proved.
    @Test(arguments: [1e3, 1e4, 1e5])
    func aClaimThatIsNotProvedKeepsItsPointAndItsRay(_ c: Double) async throws {
        let lp = denseLP(
            c: [0, -1], rows: [[c, 0], [c, 0]], rl: [1.9995e-6, -Self.inf], ru: [Self.inf, 0], xl: [-Self.inf, 0],
            xu: [Self.inf, Self.inf])
        for (name, engine) in Self.engines {
            let answer = try await engine.solve(lp, context: SolveContext())
            let said = Self.said(answer), miss = WithinTheCheckInteriorPointTests.miss(answer.primal ?? [], lp)
            let what = "\(name): \(answer.status) \(answer.primal ?? []) \(miss) \(said)"
            #expect(answer.status == .unbounded && said.count == 1 && miss > 1, "\(what)")
            #expect(said.allSatisfy { $0.hasSuffix("the answer is as it was, and is not proved") }, "\(what)")
            let ofPresolve = name != "no presolve"
            #expect((answer.presolveRay != nil) == ofPresolve && (answer.crossover == nil) == ofPresolve, "\(what)")
            let ray = try #require(answer.presolveRay ?? answer.crossover?.primalRay, "\(what)")
            #expect(lp.wholeRay(near: ray) != nil, "\(what) \(ray)")
        }
    }

    /// 1205 and 1254 of the nearly parallel rows have an optimum behind a ray that holds within a tolerance only, as
    /// given and over the points that the checker accepts, and were unbounded at a refused point. They are optimal, by a
    /// basis that the answer has with it, at the optimum of exact arithmetic with the bounds moved out by the
    /// share that the warning names.
    @Test(arguments: [(1205, false, 14997.855901715966), (1254, true, -8887981.15243975), (1254, false, -8887981.15243975)])
    func anOptimumIsFoundBehindTheRayOfTheInteriorPointToo(
        _ set: (model: Int, presolve: Bool, optimum: Double)
    ) async throws {
        let lp = try #require(UnboundedAnswerPointInteriorFindingTests.models[set.model])
        let answer = try await InteriorPoint(presolve: set.presolve).solve(lp, context: SolveContext())
        let said = Self.said(answer)
        #expect(answer.status == .optimal && said.count == 1, "\(answer.status) \(answer.warnings)")
        #expect(said.allSatisfy { $0.contains("and the answer is the optimum of that run") }, "\(said)")
        #expect(WithinTheCheckInteriorPointTests.miss(answer.primal ?? [], lp) <= 1)
        #expect(abs((answer.objectiveValue ?? .nan) - set.optimum) <= 1e-9 * abs(set.optimum), "\(answer.objectiveValue ?? .nan)")
        #expect(answer.presolveRay == nil && answer.crossover?.status == .optimal)
        #expect(answer.crossover?.primal == answer.primal && answer.crossover?.primalRay == nil)
    }

    /// A healthy "unbounded" keeps what it has: on the 20 generated unbounded models nothing is said, by any of the
    /// three ways, and the answer is that of the vertex or of presolve's claim.
    @Test func aHealthyUnboundedOfTheInteriorPointIsNotSolvedAgain() async throws {
        let family = InstanceGenerator.unboundedSuite(count: 20, seed: 1301, maxSize: (30, 60))
        #expect(family.count == 20)
        var unbounded = 0
        for (k, model) in family.enumerated() {
            for (name, engine) in Self.engines {
                let answer = try await engine.solve(model.lp, context: SolveContext())
                #expect(Self.said(answer).isEmpty, "\(k) \(name): \(answer.warnings)")
                guard answer.status == .unbounded else { continue }
                unbounded += 1
                let ray = try #require(answer.crossover?.primalRay ?? answer.presolveRay, "\(k) \(name)")
                #expect(model.lp.provingRay(from: ray, tolerance: 1e-7) == ray, "\(k) \(name): \(ray)")
                #expect(WithinTheCheckInteriorPointTests.miss(answer.primal ?? [], model.lp) <= 1, "\(k) \(name)")
            }
        }
        #expect(unbounded >= 40, "\(unbounded)")
    }
}
