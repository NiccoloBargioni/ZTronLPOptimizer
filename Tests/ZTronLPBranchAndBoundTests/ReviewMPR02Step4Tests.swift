// Review of step MPR-02.4 (objectives are the original's: `.newIncumbent`, `incumbentHistory`,
// `objectiveValue` and `bound` of `BranchAndBound(presolve: .reduce)` are the problem's as
// given). Two suites: findings (bare failing tests, red on the tree as it is) and
// confirmations (green; what was checked and found sound that the group's tests do not pin,
// and the tests that kill the surviving mutants of the step's code).
// Target: ZTronLPBranchAndBoundTests.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The models of this review.
enum ReviewMPR02Step4Models {
    static let inf = Double.infinity

    /// A column z, free and continuous, in one equation only, `z + x1 = 1`, with the cost
    /// `big`: rule P6 of `.reduceMILP` removes z with its row, puts `big·1` into the reduced
    /// problem's constant and `cost − big` into x1's cost; x1 (binary) then has a cost of
    /// the other sign and an empty column, and leaves at 1 with `fl(big + fl(cost − big))`
    /// in the constant. With `big = 1e10` that sum is `cost` to within a unit in the last
    /// place of 1e10, 2⁻¹⁹ ≈ 1.9e-6: for `cost = 0.2` it is 0.20000076293945312, for 0.3 it
    /// is 0.2999992370605469. Beside it a covering row `2·x2 + 3·x3 ≥ 4` over integers in
    /// [0, 3] with the costs 1.1 and 1.7: the optimum is x = (0, 1, 2, 0), objective
    /// `cost + 2.2`. With `.maximize` every cost has the other sign (the same internal
    /// problem).
    static func freeSingletonOfLargeCost(
        big: Double = 1e10, cost: Double = 0.2, sense: ObjectiveSense = .minimize
    ) -> CompiledLP {
        // Columns: z, x1, x2, x3.
        denseMIP(
            c: [big, cost, 1.1, 1.7].map { sense == .maximize ? -$0 : $0 },
            rows: [[1, 1, 0, 0], [0, 0, 2, 3]], rl: [1, 4], ru: [1, inf],
            xl: [-inf, 0, 0, 0], xu: [inf, 1, 3, 3], integer: [1, 2, 3], sense: sense)
    }

    /// The free column z of cost 1e14 in `z + x1 + x2 = 1`, and `x1 + x2 ≤ 1` over binaries
    /// x1, x2 with the costs 0.30 and 0.29, minimized. z = 1 − x1 − x2, so the objective is
    /// 1e14 at x1 = x2 = 0, 0.30 at x1 = 1 and 0.29 at x2 = 1: the optimum is 0.29, at
    /// (0, 0, 1). P6 gives the reduced problem the constant 1e14 and the costs
    /// `fl(0.30 − 1e14)` and `fl(0.29 − 1e14)`, which are the same double
    /// (−99999999999999.703125: the unit in the last place of 1e14 is 1/64).
    static func tieInTheReducedCosts() -> CompiledLP {
        denseMIP(
            c: [1e14, 0.30, 0.29], rows: [[1, 1, 1], [0, 1, 1]], rl: [1, -inf], ru: [1, 1],
            xl: [-inf, 0, 0], xu: [inf, 1, 1], integer: [1, 2])
    }

    /// `ReducedSearchModels.fixedColumnOfCostFive(seed)` maximized: the same internal
    /// (minimization) problem, so the same search, with `sense: .maximize`. The model's
    /// objective is the negated internal one: about −4.4 at the optimum on seed 7.
    static func fixedColumnOfCostFiveMaximized(_ seed: UInt64 = 7) -> CompiledLP {
        let lp = ReducedSearchModels.fixedColumnOfCostFive(seed)
        return CompiledLP(
            a: lp.a, c: lp.c, sense: .maximize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
            integerColumns: lp.integerColumns)
    }

    /// Integer columns with an integer column fixed at 2 with the cost 5 in the middle
    /// (column 1), in both rows: `2·x0 + x1 + 3·x2 ≥ 6`, `x0 + x2 + 2·x3 ≥ 3`, costs 1.1, 5,
    /// 1.7, 0.9, every other column in [0, 3], minimized. The presolve of `.reduce` removes
    /// column 1, so the reduced problem's columns are 0, 2, 3 of the model.
    static func fixedColumnInTheMiddle() -> CompiledLP {
        denseMIP(
            c: [1.1, 5, 1.7, 0.9], rows: [[2, 1, 3, 0], [1, 0, 1, 2]], rl: [6, 3], ru: [inf, inf],
            xl: [0, 2, 0, 0], xu: [3, 2, 3, 3], integer: [0, 1, 2, 3])
    }
}

/// What one search reports: the answer's numbers, and the objectives of its `.newIncumbent`
/// and `.boundImproved` events in order.
struct ReviewMPR02Step4Run {
    struct Answer {
        let status: SolveStatus
        let objectiveValue: Double?
        let bound: Double?
        let gap: Double?
        let primal: [Double]?
        let violation: Violation?
        let incumbentHistory: [IncumbentEvent]
    }

    let analysis: Answer
    let incumbents: [Double]
    let bounds: [Double]

    static func solve(_ lp: CompiledLP, _ mode: MILPPresolve, gap: Gap = Gap(relative: 1e-9, absolute: 1e-9)) async throws
        -> ReviewMPR02Step4Run
    {
        let tap = EventTap()
        var context = SolveContext()
        context.progress = tap.callback
        let a = try await BranchAndBound(presolve: mode, gap: gap, deterministic: true).solve(lp, context: context)
        var incumbents: [Double] = []
        var bounds: [Double] = []
        for event in await tap.finish() {
            if case .newIncumbent(let objective, _, _) = event { incumbents.append(objective) }
            if case .boundImproved(let bound, _) = event { bounds.append(bound) }
        }
        let answer = Answer(
            status: a.status, objectiveValue: a.objectiveValue, bound: a.bound, gap: a.gap, primal: a.primal,
            violation: a.violation, incumbentHistory: a.incumbentHistory)
        return ReviewMPR02Step4Run(analysis: answer, incumbents: incumbents, bounds: bounds)
    }
}

@Suite("Review MPR-02.4: findings")
struct ReviewMPR02Step4FindingTests {
    /// Finding 1 (high). On `tieInTheReducedCosts` the search with `.reduce` answers
    /// `.optimal` at x1 = 1, objective 0.30, with `bound` 0.296875 and `gap` 0; the model's
    /// optimum is 0.29 at x2 = 1, which `.boundsOnly` finds. The reported objective is worse
    /// than the optimum by 0.01, and the reported bound of this minimization lies above the
    /// optimum by 0.006875. The reduced problem's costs of x1 and x2 are the same double
    /// after P6 moved 1e14 into the constant, so its search cannot tell them apart; step 4
    /// computes the objective on the model at the point it gets, and lowers the bound to
    /// it, but the bound of the reduced problem (0.296875) is not a bound of the model.
    @Test func theReducedSearchFindsTheOptimumOfAModelWithAFreeSingletonOfLargeCost() async throws {
        let lp = ReviewMPR02Step4Models.tieInTheReducedCosts()
        let reduced = try await ReviewMPR02Step4Run.solve(lp, .reduce).analysis
        let plain = try await ReviewMPR02Step4Run.solve(lp, .boundsOnly).analysis
        #expect(plain.status == .optimal && plain.objectiveValue == 0.29, ".boundsOnly: \(plain.status), \(String(describing: plain.objectiveValue))")
        #expect(
            abs((reduced.objectiveValue ?? .nan) - 0.29) <= 1e-9,
            ".reduce answers \(reduced.status) at \(String(describing: reduced.primal)), objective \(String(describing: reduced.objectiveValue)); the optimum is 0.29")
        #expect((reduced.bound ?? .nan) <= 0.29 + 1e-9, ".reduce reports the bound \(String(describing: reduced.bound)), above the optimum 0.29")
    }

    /// Finding 2 (medium). On `freeSingletonOfLargeCost()` (minimized, optimum 2.4 at
    /// (0, 1, 2, 0)) the `.boundImproved` event of the search with `.reduce` carries
    /// 2.4000007629394533, above the model's optimum 2.4000000000000004 by 7.6e-7, while the
    /// answer's `bound` is lowered to 2.4000000000000004 (step 4 lowers the answer's bound,
    /// not the events'). Maximized, the event is −2.4000007629394533, below the optimum
    /// −2.4000000000000004. With `.boundsOnly` the event is the optimum.
    @Test func noBoundEventPassesTheModelsOptimum() async throws {
        for sense in [ObjectiveSense.minimize, .maximize] {
            let lp = ReviewMPR02Step4Models.freeSingletonOfLargeCost(sense: sense)
            let run = try await ReviewMPR02Step4Run.solve(lp, .reduce)
            let plain = try await ReviewMPR02Step4Run.solve(lp, .boundsOnly)
            guard let optimum = plain.analysis.objectiveValue else {
                Issue.record("\(sense): .boundsOnly answers \(plain.analysis.status)")
                continue
            }
            let flip: Double = sense == .maximize ? -1 : 1
            for bound in run.bounds {
                #expect(
                    flip * (bound - optimum) <= 1e-9,
                    "\(sense): a bound event carries \(bound); the model's optimum is \(optimum) (off by \(abs(bound - optimum)))")
            }
        }
    }

    /// Finding 4 (low). On the row's own model (`fixedColumnOfCostFive`, seed 7) the last
    /// `.boundImproved` event is 4.4 and the answer's `bound` and `objectiveValue` are
    /// 4.3999999999999995: the event sequence of a minimization ends one unit in the last
    /// place above the answer's bound and above its objective. Before the step the answer
    /// was 4.4 and the event 4.4 (`.boundsOnly` ends at 4.3999999999999995 in both).
    @Test func theLastBoundEventIsNotAboveTheAnswersBound() async throws {
        let run = try await ReviewMPR02Step4Run.solve(ReducedSearchModels.fixedColumnOfCostFive(), .reduce)
        guard let bound = run.analysis.bound, let objective = run.analysis.objectiveValue, let last = run.bounds.last else {
            Issue.record("no bound, objective or bound event: \(run.analysis.status)")
            return
        }
        #expect(last <= bound && last <= objective, "the last bound event is \(last); the answer's bound \(bound), objective \(objective)")
    }

    /// Finding 5 (low). On `freeSingletonOfLargeCost(cost: 0.3)` with `Gap(relative: 0,
    /// absolute: 0)` the search with `.reduce` answers `.optimal` with `gap` 0.0, objective
    /// 2.5 and bound 2.499999237060547: the reported numbers are 7.6e-7 apart (a relative
    /// gap of 3.05e-7) where the reported gap says they meet (`BranchAndBoundAnalysis.gap`: "the relative gap between
    /// incumbent and bound"). The gap is the tree's, between the reduced problem's numbers
    /// (2.499999237060547 for both); `.boundsOnly` answers 2.5, 2.5, 0.
    @Test func theReportedGapIsTheGapOfTheReportedObjectiveAndBound() async throws {
        let lp = ReviewMPR02Step4Models.freeSingletonOfLargeCost(cost: 0.3)
        let analysis = try await ReviewMPR02Step4Run.solve(lp, .reduce, gap: Gap(relative: 0, absolute: 0)).analysis
        guard let objective = analysis.objectiveValue, let bound = analysis.bound, let gap = analysis.gap else {
            Issue.record("no objective, bound or gap: \(analysis.status)")
            return
        }
        let between = Swift.max(0, objective - bound) / Swift.max(1, abs(objective))
        #expect(abs(gap - between) <= 1e-12, "reported gap \(gap); objective \(objective) and bound \(bound) are \(between) apart")
    }

    /// Finding 3 (medium, a doc comment). `TreeSearch.offer` says the tree's number for a
    /// point and the model's objective at its expansion "differ by rounding only (the
    /// reduced problem's constant is the same sum in another order)", and `search` that
    /// they differ "by rounding". Rule P6 changes the costs (`c_k − c_j·a_ik/a`) and the
    /// constant (`c_j·b/a`): on `tieInTheReducedCosts` at x1 = 1 the reduced problem's sum
    /// is 0.296875 and the model's objective 0.30, 0.003125 apart, and at x2 = 1 they are
    /// 0.296875 and 0.29.
    @Test func theReducedSumIsTheModelsObjectiveToARounding() {
        let lp = ReviewMPR02Step4Models.tieInTheReducedCosts()
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.columnOrigin == [1, 2], "the presolve keeps \(pre.columnOrigin)")
        guard pre.columnOrigin == [1, 2] else { return }
        for x in [[1.0, 0.0], [0.0, 1.0]] {
            let reduced = pre.reduced.objective(at: x)
            let model = lp.objective(at: pre.expandPrimal(x))
            #expect(
                abs(reduced - model) <= 4 * Double.ulpOfOne * Swift.max(1, abs(model)),
                "at \(x): the reduced problem's sum \(reduced), the model's objective \(model)")
        }
    }

    /// The twin of the test above since the repair of §13.17 item 59 (j) (2026-12-23). Rule P6
    /// leaves x0 where it is now, because its cost would take the digits of the other two
    /// (`costLossIsSmall`), so the presolve keeps three columns and that test stops at its
    /// first line, which wants x0 gone. What it asks of the two sums holds.
    @Test func theReducedSumIsTheModelsObjectiveWithTheThreeColumnsKept() {
        let lp = ReviewMPR02Step4Models.tieInTheReducedCosts()
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.columnOrigin == [0, 1, 2], "the presolve keeps \(pre.columnOrigin)")
        guard pre.columnOrigin == [0, 1, 2] else { return }
        for x in [[0.0, 1.0, 0.0], [0.0, 0.0, 1.0]] {
            let reduced = pre.reduced.objective(at: x)
            let model = lp.objective(at: pre.expandPrimal(x))
            #expect(
                abs(reduced - model) <= 4 * Double.ulpOfOne * Swift.max(1, abs(model)),
                "at \(x): the reduced problem's sum \(reduced), the model's objective \(model)")
        }
    }
}

@Suite("Review MPR-02.4: confirmations")
struct ReviewMPR02Step4ConfirmationTests {
    /// A maximization (the group's step-4 tests minimize only): every `.newIncumbent`
    /// event equals its `incumbentHistory` entry, the last one and `objectiveValue` are the
    /// model's objective at the answer's point to the last bit (negative here: the model's
    /// sense), the bound of the maximization is at or above the objective and within the
    /// gap, and every bound event is at or above the objective but for the tree's rounding.
    /// Kills `reported = reduction.original.internalObjective(at: expanded)` in
    /// `TreeSearch.offer` and `Swift.min(boundValue, problem.objective(at: point))` for the
    /// lowered bound in `search`, which the group's tests let pass.
    @Test func aMaximizationReportsTheModelsObjectiveAndABoundAboveIt() async throws {
        let lp = ReviewMPR02Step4Models.fixedColumnOfCostFiveMaximized()
        let run = try await ReviewMPR02Step4Run.solve(lp, .reduce)
        let analysis = run.analysis
        #expect(analysis.status == .optimal, "the search ends \(analysis.status)")
        #expect(run.incumbents == analysis.incumbentHistory.map(\.objective), "events \(run.incumbents), history \(analysis.incumbentHistory.map(\.objective))")
        #expect(run.incumbents.count >= 2, "the search announced \(run.incumbents.count) incumbents")
        guard let x = analysis.primal, x.count == lp.n, let objective = analysis.objectiveValue, let bound = analysis.bound else {
            Issue.record("no point, objective or bound: \(analysis.status)")
            return
        }
        #expect(objective < 0, "the model's objective is \(objective): not in the model's sense")
        #expect(objective == lp.objective(at: x), "reported \(objective), the model's objective at the point \(lp.objective(at: x))")
        #expect(run.incumbents.last == objective, "the last event carries \(String(describing: run.incumbents.last)), the answer \(objective)")
        for (k, value) in run.incumbents.enumerated() {
            #expect(value < 0, "event \(k) carries \(value): not in the model's sense")
            if k > 0 { #expect(value > run.incumbents[k - 1], "event \(k) carries \(value) after \(run.incumbents[k - 1]): no improvement of a maximization") }
        }
        #expect(bound >= objective, "the bound \(bound) of a maximization is below the objective \(objective)")
        #expect(bound - objective <= 1e-9 * Swift.max(1, abs(objective)), "bound \(bound) is outside the gap of \(objective)")
        for value in run.bounds {
            #expect(value >= objective - 1e-12, "a bound event carries \(value), below the objective \(objective)")
        }
        let plain = try await ReviewMPR02Step4Run.solve(lp, .boundsOnly).analysis
        #expect(abs((plain.objectiveValue ?? .nan) - objective) <= 1e-9, ".boundsOnly: \(String(describing: plain.objectiveValue)), .reduce: \(objective)")
    }

    /// Index spaces through the whole search: the presolve of `.reduce` removes column 1 of
    /// 4 (the reduced columns are 0, 2, 3 of the model); the answer's point is the point of
    /// `.boundsOnly` bit for bit, with the fixed column back at 2 in its place, and the
    /// objective, the bound, the history's last entry and the record's violation are those
    /// of the model at that point.
    @Test func aColumnRemovedInTheMiddleComesBackInItsPlace() async throws {
        let lp = ReviewMPR02Step4Models.fixedColumnInTheMiddle()
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(!pre.columnOrigin.contains(1) && pre.reduced.c0 == 10, "the presolve keeps \(pre.columnOrigin), constant \(pre.reduced.c0)")
        let reduced = try await ReviewMPR02Step4Run.solve(lp, .reduce).analysis
        let plain = try await ReviewMPR02Step4Run.solve(lp, .boundsOnly).analysis
        #expect(reduced.status == .optimal && plain.status == .optimal, ".reduce \(reduced.status), .boundsOnly \(plain.status)")
        guard let x = reduced.primal, let objective = reduced.objectiveValue else {
            Issue.record("no point: \(reduced.status)")
            return
        }
        #expect(x == plain.primal, ".reduce \(x), .boundsOnly \(String(describing: plain.primal))")
        #expect(x.count == 4 && x[1] == 2, "the fixed column is not back in its place: \(x)")
        #expect(objective == lp.objective(at: x) && objective == plain.objectiveValue, "objective \(objective), the model's at the point \(lp.objective(at: x)), .boundsOnly \(String(describing: plain.objectiveValue))")
        #expect(reduced.incumbentHistory.last?.objective == objective && reduced.bound == objective, "history \(reduced.incumbentHistory.map(\.objective)), bound \(String(describing: reduced.bound))")
        #expect(reduced.violation == Violation(of: x, on: lp), "the record's violation \(String(describing: reduced.violation))")
    }
}
