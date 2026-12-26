// A finding met by the session on 2026-12-24 while it proved the repair of
// `theDefaultSearchHasNoValueThatNoPointHas` (§13.17 item 100): bare failing tests, red on
// purpose. They are the claim of
// `ReviewMPR03GroupTests/withTheRuleTheSearchAnswersWhatItAnswersWithoutIt`, "no 'optimal' of
// it comes with a point that the checker's rule refuses", read with the sums that the checker
// makes and not with the plain sums of the family's own judge (`PlainJudgeMeasurementTests`).
// That test is left as it is and stays green: its judge cannot see these misses.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPOptimizer
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct PlainJudgeFindingTests {
    typealias Support = ReviewMPR03Group

    /// The largest miss of a bound, a side or a whole number at `x`, as a multiple of what the
    /// checker of §13.4 allows (1e-6·max(1, |b|); 1e-6 for a whole number), with the sum of each
    /// row compensated (`Simplex.missByTheCheck`, which agreed with fractions to twelve digits
    /// on the eighteen points of `handoff/run-2026-12-23/rep-limit/probe-38452`). At most 1: the
    /// checker accepts the point.
    static func miss(_ x: [Double], _ model: Support.Model) -> Double {
        guard x.count == model.n else { return .infinity }
        var worst = Simplex.missByTheCheck(x, on: model.lp)
        for j in model.integer {
            let value = x[Int(j)]
            worst = Swift.max(worst, Swift.abs(value - value.rounded()) / 1e-6)
        }
        return worst
    }

    /// Critical by the grade of its class (finding 1 of the group review of DEF-04: "an answer
    /// leaves the search as `.optimal` whose point the independent checker rejects"), small by
    /// its size, older than the repairs of 2026-12-24 and not changed by them. On the family's
    /// 122,400 models the default search is ".optimal" at a point that the checker refuses on 77,
    /// the search behind `presolve: .reduce` on 82, the facade on 16 of the 20,400 it is asked,
    /// all of kind 4 (a chain of equations previous − ratio·new = d whose values reach 1e13),
    /// by up to 63.7, 48.3 and 108.3 times the limit. The point is the LP solve's vertex:
    /// `Simplex(.dual)` on the relaxation is ".optimal" beyond the limit on 80 of them and says so
    /// in a warning. It is the cause of
    /// `ReviewDEF04GroupFindingTests/anOptimumOfAnLPWhoseTermsCancelIsWithinTheCheckersLimitOnEveryRow`:
    /// the miss is less than one rounding of the row's terms, and the limit is finer than the
    /// doubles there. Three models of it behind the option have a test since the repair of item 96
    /// (`ReviewMPR03GroupRepairFindingTests/aChainOfTrillionsComesBackWithAPointTheCheckerAccepts`,
    /// graded low there); this is the count over the family, and the default paths.
    ///
    /// What exact arithmetic says of the 89 models (`handoff/run-2026-12-23/rep-limit/beyond`):
    /// every one has a point that the checker accepts. The sides and bounds have to move out by
    /// nothing on the 49 that have an optimum as the doubles are stored, by at most 5.7e-10 of
    /// the allowance on 39 more, and by 0.015 of it on one (64024); 87 by enumeration of the
    /// whole values, 2 with the whole values of the answer. Model 100504 has no point at all as
    /// typed or as stored, and one within 5.3e-10 of the allowance. Where an optimum exists, the
    /// value of an ".optimal" answer is that optimum (2260: 1525508333337.7498; within 6.2e-12
    /// of its size for the default search on 48 models as stored and 87 as typed, within
    /// 1.7e-11 for the search behind `presolve: .reduce` on 49 and 88). One answer of the default
    /// search is ".feasible" and 0.5 below the optimum (26452; a confirmation of its own in
    /// `BeyondTheLimitTests`). So ".infeasible" would be a wrong answer on every one of them.
    /// HiGHS 1.16.1 answers the relaxations "Optimal" at the same vertex (77 of 89) and the
    /// mixed models "Infeasible" (81 of 89 without its presolve), which is not followed.
    /// The answers say what they are (`BeyondTheLimitTests`): each of them has the warning of
    /// the final check with the row, the miss and the checker's limit.
    @Test(
        arguments: [
            (2_260, false), (4_804, false), (112_720, false), (2_260, true), (4_804, true), (122_116, true),
        ] as [(UInt64, Bool)])
    func noOptimumOfTheFamilysSearchesIsRefusedByTheCheckersRule(_ seed: UInt64, _ reduced: Bool) async throws {
        let model = Support.model(seed)
        let answer = try await BranchAndBound(
            engine: Simplex(.dual), presolve: reduced ? .reduce : .boundsOnly, gap: Gap(relative: 1e-9, absolute: 1e-9),
            deterministic: true
        ).solve(model.lp, context: Support.context())
        let miss = answer.primal.map { Self.miss($0, model) } ?? .nan
        #expect(
            answer.status != .optimal || miss <= 1,
            "\(answer.status): the point misses a bound or a row by \(miss) times what the checker allows")
    }

    /// The same through the facade: model 97348, 108.27 times the limit.
    @Test func noOptimumOfTheFacadeOnTheFamilyIsRefusedByTheCheckersRule() async throws {
        let model = Support.model(97_348)
        let answer = try await Automatic().solve(model.lp, context: Support.context())
        let miss = answer.primal.map { Self.miss($0, model) } ?? .nan
        #expect(
            answer.status != .optimal || miss <= 1,
            "\(answer.status): the point misses a bound or a row by \(miss) times what the checker allows")
    }
}
