import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Met in the fourth repair pass of the search (2026-12-23): each test was red when it was written.
// `SearchRepair4Tests` holds the repairs.

/// Two models of the family `cancel` of the group review of TRE-01, bit for bit: two integer columns
/// with coefficients of 1e7 to 1e9 that cancel, beside others of ordinary size. The checker of §13.4
/// allows such a row 1e-6 of its side, 440 on the second row of `cancel34`, so to it the rest of the
/// row says nothing.
enum CancelLeafModels {
    private static let inf = Double.infinity

    static var cancel34: CompiledLP {
        NodePropagationTests.problem(
            c: [9, 5, 4, 3, 2, -8, -7, 3, 1], xl: [1, -1, 0, 1, -1, -2, 1, 0, -1], xu: [4, 2, 3, 4, 0, 1, 3, 3, 1],
            integers: [2, 3, 4, 5, 6, 7],
            rows: [
                ([(0, -1), (2, 7), (4, 55998516.073979385), (7, -55998516.073979385)], -55998512.506686196, -55998512.087213255),
                ([(4, -4), (6, -8), (7, 8), (2, 439760582.20270467), (5, -439760582.6424653)], 439760574.20270467,
                 439760574.20270467),
                ([(0, 8), (1, 2), (2, 9), (3, 2), (5, -3), (6, -9), (7, -2)], 16.16692999720954, 17.532848811862944),
                ([(0, -5), (1, 8), (2, 2), (3, -1), (4, 6), (5, -7), (8, 5)], -inf, -9.985765512013058),
                ([(0, 3), (1, 8), (3, 7), (6, 9), (8, -6)], 36.12373140947557, 38.546903854317904),
            ])
    }

    static var cancel128: CompiledLP {
        NodePropagationTests.problem(
            c: [-6, 5, 1, 8, 8, -2, -4, 8, 6], xl: [-1, 0, 0, -1, 0, -2, 1, -1, 1], xu: [2, 1, 3, 0, 3, -1, 4, 2, 2],
            integers: [0, 1, 2, 3, 4, 5, 6, 8],
            rows: [
                ([(0, -6), (1, 2), (2, -9), (7, -5), (3, 67758529.86906835), (6, -67758529.93682688)], -203275594.64066622,
                 -203275594.64066622),
                ([(3, -6), (5, -4), (6, 7), (4, 435781968.2908655), (7, -435781968.2908655)], 1147833555.213497,
                 1147833558.117537),
                ([(2, 3), (3, 3), (4, 1), (8, -5)], -4, inf),
            ])
    }

    /// A model, its optimum as HiGHS 1.16.1 gives it at its default tolerances and at 1e-9 with an
    /// exact gap, and a point of the checker's kind that is worth less: HiGHS's optimum of the model
    /// with every side widened by 0.95 of what the checker allows.
    static func model(_ number: Int) -> (lp: CompiledLP, optimum: Double, witness: [Double]) {
        number == 34
            ? (cancel34, 21.4612453959667, [2.1458645673283, -1.00000095, 2, 2, -1, 1, 2, 0, -1.00000095])
            : (cancel128, 29.9282968997955, [2, 0, 1, -1, 2, -1, 2, -0.6339653957258, 1])
    }
}

@Suite struct SearchRepair4FindingTests {
    /// **Critical, the default search: `.optimal` on a leaf point that only the checker's rule
    /// admits.** The third repair pass takes the LP point of a leaf that `IncumbentRule.admits`
    /// refuses and the checker of §13.4 accepts (the event `.pointRulesDisagreed`), and the answer
    /// was `.optimal` with it. That point proves nothing about the leaves that were closed because
    /// they hold no point by the narrower judgement: the checker accepts better ones there. On
    /// model 34 all configurations of the review answered `.optimal` 12.48, where HiGHS has 21.46
    /// at both tolerances and the checker accepts a point worth 3.31; on model 128 the primal node
    /// engine 8.93, against 29.93 and −8.07.
    ///
    /// What must hold: an answer `.optimal` is the optimum of the model as written, or no worse than
    /// a point that the rule which admitted its own point accepts.
    @Test(arguments: [34, 128], [Simplex.Method.primal, .dual])
    func anOptimalAnswerIsTheOptimumOfOneOfTheTwoRules(_ number: Int, _ method: Simplex.Method) async throws {
        let (lp, optimum, witness) = CancelLeafModels.model(number)
        try #require(FinalCheck.isAcceptedByTheChecker(witness, on: lp), "the premise")
        let worth = lp.objective(at: witness)
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp, context: SolveContext())
        guard answer.status == .optimal else { return }
        let value = try #require(answer.objectiveValue)
        #expect(
            abs(value - optimum) <= 1e-4 * max(1, abs(optimum)) || !ReviewTRE01Group.isBetter(worth, than: value),
            "\(method): .optimal \(value); as written the optimum is \(optimum), and the checker accepts a point worth \(worth)")
    }

    /// **Medium, an option (a wide gap), older code: a search that closed every node within its gap is
    /// not called proven.** Seen on the tree by the step-4 review of TRE-03
    /// (`ReviewTRE03Step4FindingTests.aSearchAtAWideGapEndsWithAProof`), here through `BranchAndBound`
    /// on its models. With whole data the least value of a node can be the cutoff itself. The engine
    /// ends such a node at the cutoff, the multipliers carry the rounding of the solve, and the checked
    /// bound the node hands over is a few units in the last place below the cutoff: -3.0000000000000018
    /// beside -3. The tree runs empty with that bound, and the answer is
    /// `.feasible(stoppedBy: .searchExhausted)`.
    ///
    /// The models are the knapsacks of the step-7 review of TRE-02 that have a point (by enumeration,
    /// 41 of the 50 odd seeds below 100), and one continuous column of cost 1 more, at zero in every
    /// optimum: without it the objective has a step, and a search with a step is not judged by its gap.
    /// The unrepaired search ended unproven on model 17 with the dual node engine.
    ///
    /// What must hold: a search that ends by itself with an incumbent within the gap says `.optimal`.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aSearchAtAWideGapThatClosedEveryNodeIsOptimal(_ method: Simplex.Method) async throws {
        var unproven: [String] = []
        var models = 0
        for seed in stride(from: 1, through: 99, by: 2) {
            let whole = ReviewTRE02Step7.knapsacks(seed)
            guard let least = IntegerEnumeration.feasiblePoints(of: whole)?.map({ whole.objective(at: $0) }).min() else { continue }
            models += 1
            let rows = (0..<whole.m).map { i in
                (
                    entries: (whole.aT.colStart[i]..<whole.aT.colStart[i + 1]).map { (Int(whole.aT.rowIndex[$0]), whole.aT.values[$0]) },
                    lower: whole.rl[i], upper: whole.ru[i]
                )
            }
            let lp = NodePropagationTests.problem(
                c: whole.c + [1], xl: whole.xl + [0], xu: whole.xu + [1], integers: Array(whole.integerColumns), rows: rows)
            let answer = try await BranchAndBound(
                engine: Simplex(method), branching: .mostFractional, nodeSelection: .bestBound, heuristics: .none,
                gap: Gap(relative: 0.5, absolute: 1), deterministic: true
            ).solve(lp)
            let value = answer.objectiveValue ?? .infinity
            if answer.status != .optimal || value - least > Swift.max(1, 0.5 * abs(value)) + 1e-6 {
                unproven.append("\(seed): \(answer.status), \(value) for \(least), bound \(answer.bound ?? .nan)")
            }
        }
        #expect(unproven.isEmpty && models == 41, "\(method): \(unproven), \(models) models")
    }

    /// **Medium, an option (`presolveRules: []`), older code: "infeasible" for a model with a point.**
    /// Model 598 of the planted mixed family, found while the snap of rule 6 was repaired: with the
    /// presolve's rules the search has the optimum -9.8410062902, as HiGHS 1.16.1 has at its default
    /// tolerances and at 1e-9; without them both node engines end `.infeasible`. The point misses the
    /// second row by 6e-10, less than the rule for incumbents allows for a row of that size (6.6e-10).
    /// One more case of the three readings of a side behind `oneModelHasOneOptimumWhicheverEngineSolvesItsNodes`.
    ///
    /// What must hold: a model with a point that the search's own rule admits is not called infeasible.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aModelWithAPointIsNotInfeasibleWithoutThePresolvesRules(_ method: Simplex.Method) async throws {
        let lp = ReviewTRE01Step3.planted(seed: 598, mixed: true).lp
        let held = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        let point = try #require(held.primal, "the premise: with the rules the search has a point")
        try #require(IncumbentRule.admits(point, on: lp, feasibility: 1e-7), "the premise: its own rule admits it")
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true, presolveRules: []).solve(lp)
        #expect(answer.status != .infeasible, "\(method): \(answer.status), and \(point) is worth \(lp.objective(at: point))")
    }
}
