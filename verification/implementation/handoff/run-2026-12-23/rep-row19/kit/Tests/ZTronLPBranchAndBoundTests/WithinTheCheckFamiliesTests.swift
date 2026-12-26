// The default LP solve on the families of the search's tests, against the independent checker of
// specification v0.2 §13.4 (`Simplex.withinTheCheck`; the seeded tests of the repair of
// `anOptimumOfTheDefaultLPSolveIsWithinTheCheckersLimit`, §13.17 item 80). What the step does and
// does not do is in `WithinTheCheckTests` of the simplex's target.

import Foundation
import Testing
import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPInteriorPoint
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct WithinTheCheckFamiliesTests {
    /// The largest miss of a bound or a side at `x`, as a multiple of what the checker allows:
    /// 1e-6 times max(1, its size).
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

    /// The 3,200 models the finding came from: 1,600 with a planted point and coefficients over
    /// three to six decades, and the same with one number moved. Every planted one is optimal, the
    /// statuses are those of before the repair, and no optimal point is beyond the limit: before
    /// it that of model 294 was, at five decades and at six, with either method.
    @Test(arguments: [(Simplex.Method.dual, [314, 309, 302, 289]), (.primal, [314, 309, 303, 290])])
    func everyOptimumOfThePlantedModelsIsWithinTheLimit(_ set: (method: Simplex.Method, moved: [Int])) async throws {
        for (decades, count) in zip([3.0, 4, 5, 6], set.moved) {
            var optimal = [0, 0]
            for seed in UInt64(0)..<400 {
                let planted = HandedOnEndsTests.planted(seed, decades: decades)
                for (kind, lp) in [planted, HandedOnEndsTests.moved(planted, seed)].enumerated() {
                    let answer = try await Simplex(set.method).solve(lp, context: SolveContext())
                    guard answer.status == .optimal else { continue }
                    optimal[kind] += 1
                    let miss = Self.miss(answer.primal ?? [], lp)
                    #expect(miss <= 1, "\(decades) decades, \(kind == 0 ? "planted" : "moved") \(seed): \(miss)")
                }
            }
            #expect(optimal == [400, count], "\(decades) decades: \(optimal)")
        }
    }

    /// The 1,500 models of nearly parallel rows as LPs. Before the repair 557 of them were optimal, 15 of
    /// those at points beyond the limit, by up to 1,152 times. Ten have a nearer point now. Re-read on
    /// 2026-12-24: the other five were still called optimal (557 in all, `beyond` the five), and are
    /// "infeasible" now. No point of theirs is within the limit (every one misses it by 1.09, 1.95,
    /// 1.67, 1.15 and 3.44 times at least, the same in exact arithmetic), and the certificate that
    /// comes with each answer proves it. No other model is called infeasible that was not.
    /// Re-read on 2026-12-25: 564 are optimal, not 552. Twelve that were called infeasible by a certificate
    /// that leaves a column out have the optimum of exact arithmetic now (`Simplex.pastTheCertificate`;
    /// `LeftOutColumnsFamiliesTests.reached` has their seeds). And 569, not 564, later that day: five more had
    /// ended in the failure of a claim that nothing proves (`LeftOutColumnsFamiliesTests.reachedPastAClaim`).
    /// And 570, not 569, later still: 756 was "unbounded" at a point that the checker refuses, by a direction that is no
    /// ray, and has an optimum over the points that the checker accepts (`Simplex.unboundedWithinTheCheck`).
    /// And 585, not 570, last: 15 more were "unbounded" by such a direction, at a point that the checker accepts
    /// (`UnboundedByAToleranceRayFamiliesTests.optimal` has their seeds).
    @Test func anOptimumOfANearlyParallelModelIsBeyondTheLimitOnlyWhereEveryPointIs() async throws {
        var optimal = 0
        var beyond: [UInt64] = []
        var without: [UInt64] = []
        for seed in UInt64(0)..<1500 {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let answer = try await Simplex().solve(lp, context: SolveContext())
            if answer.warnings.contains(where: { $0.hasSuffix("it accepts no point") }) {
                without.append(seed)
                let proof = Simplex.proofThatNonePasses(answer.dualRay ?? [], on: lp)
                #expect(answer.status == .infeasible && proof == answer.dualRay, "seed \(seed): \(answer.status)")
            }
            guard answer.status == .optimal else { continue }
            optimal += 1
            if Self.miss(answer.primal ?? [], lp) > 1 { beyond.append(seed) }
        }
        #expect(optimal == 585, "\(optimal)")
        #expect(beyond.isEmpty, "\(beyond)")
        #expect(without == [235, 335, 395, 769, 1358], "\(without)")
    }

    /// The interior point on the models with one number moved over five and six decades, and on the
    /// nearly parallel rows: it ended at eight points beyond the limit, by up to 50 times it, at the
    /// vertices of its crossover. Now at none: seven have a nearer point, and the last is a model without
    /// one (1358). The other four without one it calls infeasible, or fails on them, as before.
    ///
    /// Of the nearly parallel rows 557 are optimal, not 556 as before 2026-12-25: 1254 was "unbounded" at a point that
    /// the checker refuses, by a direction that is no ray, and has an optimum (`UnboundedPointFamiliesTests`). And 562,
    /// not 557, later that day: five more were "unbounded" by such a direction at a point that it accepts.
    @Test func everyOptimumOfTheInteriorPointIsWithinTheLimit() async throws {
        var optimal = [0, 0, 0]
        var without: [UInt64] = []
        func see(_ lp: CompiledLP, _ family: Int, _ seed: UInt64) async throws {
            let answer = try await InteriorPoint().solve(lp, context: SolveContext())
            if answer.warnings.contains(where: { $0.hasSuffix("it accepts no point") }) { without.append(seed) }
            guard answer.status == .optimal else { return }
            optimal[family] += 1
            let miss = Self.miss(answer.primal ?? [], lp)
            #expect(miss <= 1, "family \(family), seed \(seed): \(miss)")
        }
        for seed in UInt64(0)..<400 {
            for (family, decades) in [5.0, 6].enumerated() {
                try await see(HandedOnEndsTests.moved(HandedOnEndsTests.planted(seed, decades: decades), seed), family, seed)
            }
        }
        for seed in UInt64(0)..<1500 { try await see(ReviewPRE14GroupFamilies.lp(seed), 2, seed) }
        #expect(optimal == [303, 289, 562] && without == [1358], "\(optimal) \(without)")
    }

    /// The same models as mixed-integer models, half of the columns integer: the default search on the
    /// three whose leaf had no point that it accepts, and ended there in a numerical failure, is
    /// "infeasible" now. The three models whose optimum misses the rows by 1.5e-4, 0.09 and 0.09 of the
    /// limit, which a certificate as written calls infeasible, stay optimal.
    @Test(arguments: [(335, nil), (395, nil), (1358, nil), (75, 1.5), (481, 0), (1104, 0)] as [(UInt64, Double?)])
    func theSearchEndsInfeasibleOnlyWhereNoPointIsAccepted(_ model: (seed: UInt64, optimum: Double?)) async throws {
        let given = ReviewPRE14GroupFamilies.lp(model.seed)
        var rng = SeededGenerator(seed: model.seed &* 31 &+ 5)
        let integer = (0..<given.n).filter { _ in rng.chance(0.5) }.map { Int32($0) }
        let lp = CompiledLP(
            a: given.a, c: given.c, xl: given.xl, xu: given.xu, rl: given.rl, ru: given.ru, integerColumns: integer)
        let answer = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
        guard let optimum = model.optimum else {
            #expect(answer.status == .infeasible, "\(answer.status)")
            return
        }
        #expect(answer.status == .optimal && abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-9, "\(answer.status)")
        #expect(Self.miss(answer.primal ?? [], lp) <= 0.1)
    }
}
