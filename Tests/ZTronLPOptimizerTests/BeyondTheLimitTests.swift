// Confirmations beside the bare finding of `PlainJudgeFindingTests` (the session, 2026-12-24):
// what holds of the answers of the family of `ReviewMPR03GroupTests` whose point the checker of
// §13.4 refuses by the rounding of the row's own terms. Each says that it is such an answer, and
// its value is the optimum. Records: `handoff/run-2026-12-23/rep-limit/beyond/`.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPOptimizer
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct BeyondTheLimitTests {
    typealias Support = ReviewMPR03Group

    /// A search whose ".optimal" point the checker refuses says so: the record has the warning
    /// of the event `.pointRulesDisagreed`, with the row, the miss and the checker's limit
    /// (`BranchAndBound`, the final check). A repair that brings the point within the limit
    /// re-reads the first two expectations.
    @Test(
        arguments: [
            (2_260, false), (4_804, false), (112_720, false), (2_260, true), (4_804, true), (122_116, true),
        ] as [(UInt64, Bool)])
    func aSearchWhoseOptimumTheCheckerRefusesSaysSo(_ seed: UInt64, _ reduced: Bool) async throws {
        let model = Support.model(seed)
        let answer = try await BranchAndBound(
            engine: Simplex(.dual), presolve: reduced ? .reduce : .boundsOnly, gap: Gap(relative: 1e-9, absolute: 1e-9),
            deterministic: true
        ).solve(model.lp, context: Support.context())
        let miss = answer.primal.map { PlainJudgeFindingTests.miss($0, model) } ?? .nan
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(miss > 1, "\(miss)")
        #expect(
            answer.warnings.contains { $0.contains("passes by the rule for incumbents alone") },
            "\(answer.warnings)")
    }

    /// The LP solve on the relaxation of the same models: ".optimal" beyond the limit, with the
    /// warning of `Simplex.withinTheCheck` that names the miss and how the run for a nearer
    /// point ended.
    @Test(arguments: [2_260, 4_804, 112_720] as [UInt64])
    func anLPSolveWhoseOptimumTheCheckerRefusesSaysSo(_ seed: UInt64) async throws {
        let model = Support.model(seed).relaxed
        let answer = try await Simplex(.dual).solve(model.lp, context: Support.context())
        let miss = answer.primal.map { Simplex.missByTheCheck($0, on: model.lp) } ?? .nan
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(miss > 1, "\(miss)")
        #expect(
            answer.warnings.contains { $0.hasPrefix("the optimal point misses a bound or a row by") },
            "\(answer.warnings)")
    }

    /// The value of such an answer is the optimum: on model 2260 the exact optimum of the
    /// doubles as stored is 1525508333337.7498 (fractions, integer columns enumerated), and the
    /// default search, the search behind `presolve: .reduce` and the LP solve on the relaxation
    /// answer it to a part in 1e12.
    @Test func theValueOfSuchAnAnswerIsTheExactOptimum() async throws {
        let model = Support.model(2_260)
        let exact = 1_525_508_333_337.7498
        for presolve in [MILPPresolve.boundsOnly, .reduce] {
            let answer = try await BranchAndBound(
                engine: Simplex(.dual), presolve: presolve, gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true
            ).solve(model.lp, context: Support.context())
            let value = answer.objectiveValue ?? .nan
            #expect(abs(value - exact) <= 1e-12 * exact, "\(presolve): \(value)")
        }
        let relaxation = try await Simplex(.dual).solve(model.relaxed.lp, context: Support.context())
        let value = relaxation.objectiveValue ?? .nan
        #expect(abs(value - exact) <= 1e-12 * exact, "the relaxation: \(value)")
    }

    /// The one answer of the 89 that is not ".optimal": on model 26452 the default search ends
    /// ".feasible" at 5.875 with the whole values (-2, 2, -3), where the optimum of the doubles
    /// as stored is 6.374999999895 with (-1, 2, -3), which the search behind `presolve: .reduce`
    /// answers. The value is not one that no point has: in exact arithmetic the model has a
    /// point with the whole values (-2, 2, -3) once every side and bound moves out by
    /// 2.7e-6 of what the checker allows (3e-12 on a row), and with the whole allowance the best
    /// such point is worth 5.874976791771604. What is claimed here is that much and no more: the
    /// answer says that the checker refuses its point, it is not called optimal, and its value
    /// is not below what a point within the checker's rule has with these whole values.
    /// (`assign_share.py` in the records.) HiGHS 1.16.1 calls the model infeasible.
    @Test func theOneAnswerThatIsNotCalledOptimalSaysSoAndHasAValueThatAPointWithinTheRuleHas() async throws {
        let model = Support.model(26_452)
        let answer = try await BranchAndBound(
            engine: Simplex(.dual), presolve: .boundsOnly, gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true
        ).solve(model.lp, context: Support.context())
        let point = try #require(answer.primal)
        var isFeasible = false
        if case .feasible = answer.status { isFeasible = true }
        #expect(isFeasible, "\(answer.status)")
        #expect(PlainJudgeFindingTests.miss(point, model) > 1)
        #expect(
            answer.warnings.contains { $0.contains("passes by the rule for incumbents alone") },
            "\(answer.warnings)")
        #expect(model.integer.map { point[Int($0)] } == [-2, 2, -3], "\(model.integer.map { point[Int($0)] })")
        let value = answer.objectiveValue ?? .nan
        #expect(value >= 5.874976791771604 - 1e-9 && value <= 5.875 + 1e-9, "\(value)")
        let reduced = try await BranchAndBound(
            engine: Simplex(.dual), presolve: .reduce, gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true
        ).solve(model.lp, context: Support.context())
        #expect(reduced.status == .optimal, "\(reduced.status)")
        #expect(abs((reduced.objectiveValue ?? .nan) - 6.374999999895) <= 1e-9, "\(reduced.objectiveValue ?? .nan)")
    }
}
