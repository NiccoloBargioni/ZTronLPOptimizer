import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The group review of TRE-01 (2026-12-23, Fable 5.2): global bounds, propagation at the root and
// in the nodes, the option `nodePropagation`, and the three repair passes of the default search
// (`rep-tre1`, `rep-tre1b`, `rep-search3`). Findings are the failing tests of
// `ReviewTRE01GroupFindingTests`; what the review measured and found sound is held by the green
// tests of `ReviewTRE01GroupConfirmationTests`. Nothing here repairs anything.

/// What the review's tests share.
enum ReviewTRE01Group {
    /// The default gap of a search, relative to the larger of 1 and the values compared.
    static let gap = 1e-4

    /// Whether `a` is better than `b` (a minimization) by more than the default gap.
    static func isBetter(_ a: Double, than b: Double) -> Bool {
        a < b - gap * Swift.max(1, Swift.abs(a), Swift.abs(b))
    }

    /// A planted mixed model of the step-3 review (`ReviewTRE01Step3.planted`, edge 0.9: built on
    /// the very edge of the rule for incumbents). All are minimizations.
    static func planted(_ seed: UInt64) -> CompiledLP { ReviewTRE01Step3.planted(seed: seed, mixed: true).lp }

    /// The models of `oneModelHasOneOptimumWhicheverEngineSolvesItsNodes`: a seed of the planted
    /// mixed family, and whether the presolve keeps its default rules.
    static let twoOptima: [(UInt64, Bool)] = [(63, false), (155, false), (85, true), (778, true)]

    /// The models of `anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits`: a seed of the planted
    /// mixed family and a point of that model, HiGHS 1.16.1's optimum (tolerances 1e-9, exact gap)
    /// of the model with every side widened by 0.95 of what the rule for incumbents allows.
    static let witnesses: [(UInt64, [Double])] = [
        (52, [-2.0, -2.0, 0.0, 2.0000000826363, 2.000000095]),
        (63, [-1.0, -2.0, 0.0, 9e-08, 0.0, 1.0]),
        (67, [1.0, 2.00000009, 3.0000000929586, 0.0, 3.0, 0.1291932626653, -1.6946550237256, 1.0]),
        (85, [2.000000095, 2.0, -1.0, -2.0000000900001, 3.000000095, 2.0, 1.787345566862, 2.0]),
        (406, [-9.5e-08, -1.0, -2.0000000415231, 3.0000000654143, 2.0, 3.000000095, 1.0, 1.0]),
        (793, [-1.000000095, 1.0, -1.0, 3.9225553030537, 1.0, 3.000000095, 3.0]),
        (980, [-8.97092e-08, -2.0000000898279, 1.000000095, 1.0, 2.0, 1.0000000906468]),
    ]

    /// A deterministic search with every option at its default but the node engine's method and,
    /// where `rules` is false, the presolve's rule set.
    static func search(_ method: Simplex.Method, rules: Bool = true) -> BranchAndBound<Simplex> {
        BranchAndBound(engine: Simplex(method), deterministic: true, presolveRules: rules ? .all : [])
    }

    /// Model `seed` of the review's own family, which no test of the group uses: 7 to 11 columns
    /// and 4 to 7 rows of whole numbers around a planted whole point, the first row an equality,
    /// a quarter of the columns with a range of 10 to 60, two of three models pure integer and
    /// the others mixed. Every fifth model has two more rows that no point meets together.
    /// Nothing in it sits on the edge of a tolerance.
    static func own(_ seed: UInt64) -> (lp: CompiledLP, feasible: Bool) {
        var rng = SeededGenerator(seed: 0x7E01_0000 + seed)
        let n = 7 + rng.integer(in: 0...4), m = 4 + rng.integer(in: 0...3)
        let pure = seed % 3 != 0, feasible = seed % 5 != 0
        var xl: [Double] = [], xu: [Double] = [], planted: [Double] = [], integer: [Int] = []
        for j in 0..<n {
            let wide = rng.chance(0.25)
            let l = Double(wide ? rng.integer(in: -40...0) : rng.integer(in: -2...1))
            let width = wide ? rng.integer(in: 10...60) : rng.integer(in: 1...4)
            xl.append(l)
            xu.append(l + Double(width))
            planted.append(l + Double(rng.integer(in: 0...width)))
            if pure || rng.chance(0.6) { integer.append(j) }
        }
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
        for i in 0..<m {
            var row = [Double](repeating: 0, count: n)
            for j in 0..<n where rng.chance(0.5) { row[j] = Double(rng.integer(in: -9...9)) }
            var activity = 0.0
            for j in 0..<n { activity += row[j] * planted[j] }
            rows.append(row)
            if i == 0 {
                rl.append(activity)
                ru.append(activity)
            } else if rng.chance(0.5) {
                rl.append(-.infinity)
                ru.append(activity + Double(rng.integer(in: 0...6)))
            } else {
                rl.append(activity - Double(rng.integer(in: 0...6)))
                ru.append(.infinity)
            }
        }
        if !feasible {
            // x0 + x1 ≥ k + 1 and x0 + x1 ≤ k.
            var row = [Double](repeating: 0, count: n)
            row[0] = 1
            row[1] = 1
            let k = planted[0] + planted[1]
            rows.append(row)
            rl.append(k + 1)
            ru.append(.infinity)
            rows.append(row)
            rl.append(-.infinity)
            ru.append(k)
        }
        var c: [Double] = []
        for _ in 0..<n { c.append(Double(rng.integer(in: -9...9))) }
        return (denseMIP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: integer), feasible)
    }
}

/// A node engine whose root answer and whole solve the test gives; a pure LP asks no more.
private struct ReviewTRE01ScriptedRoot: NodeLPStrategy {
    typealias State = Int
    struct Worker {}

    let root: [Double]
    let rootObjective: Double
    let whole: SolveRecord

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord { whole }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }

    private var answer: NodeLPResult<Int> {
        NodeLPResult(outcome: .optimal(objective: rootObjective, x: root, reducedCosts: []), state: 0, iterations: 7)
    }

    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> { answer }

    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> { answer }

    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal, objectiveValue: rootObjective, primal: root)
    }
}

@Suite struct ReviewTRE01GroupFindingTests {
    typealias G = ReviewTRE01Group

    // MARK: Item 2 (c) of the review: one optimum for one model

    /// **Finding (critical by the letter, narrow): one model, two optima.** Two deterministic
    /// searches of one model that differ in nothing but the method of the node engine both answer
    /// `.optimal`, with values further apart than the gap: of two such values at most one is the
    /// optimum, under any reading of the tolerances.
    ///
    /// - Seed 63, no presolve rules: 9.0 with the primal method, 5.0 with the dual one (both carry
    ///   the event `pointRulesDisagreed`: the leaf rule of the third repair pass). HiGHS 1.16.1:
    ///   infeasible, at its default tolerances and at 1e-9.
    /// - Seed 155, no presolve rules: 0.0708854761 primal, −0.2988060888 dual (the event). HiGHS:
    ///   0.0708854761 at both.
    /// - Seed 85, **every default**: −13.6984654516 primal (no event), −16.7012332056 dual (the
    ///   event). HiGHS: infeasible at both.
    /// - Seed 778, **every default**: 10.7202093469 primal, 4.6926390904 dual, neither with an
    ///   event: this one is older than the repairs. HiGHS: 4.6926390904 by default, 10.7202093469
    ///   at 1e-9.
    ///
    /// Measured on seeds 1 to 1000 of the family, eight configurations (8,000 searches): 20 models
    /// have two `.optimal` values further apart than the gap.
    ///
    /// What must hold: where both searches answer `.optimal`, their values agree to the gap.
    @Test(arguments: ReviewTRE01Group.twoOptima)
    func oneModelHasOneOptimumWhicheverEngineSolvesItsNodes(seed: UInt64, rules: Bool) async throws {
        let lp = G.planted(seed)
        let primal = try await G.search(.primal, rules: rules).solve(lp, context: SolveContext())
        let dual = try await G.search(.dual, rules: rules).solve(lp, context: SolveContext())
        guard primal.status == .optimal, dual.status == .optimal else { return }
        let (a, b) = (try #require(primal.objectiveValue), try #require(dual.objectiveValue))
        #expect(
            !G.isBetter(a, than: b) && !G.isBetter(b, than: a),
            "seed \(seed): .optimal \(a) with the primal method and .optimal \(b) with the dual one")
    }

    /// **Finding (critical by the letter, narrow): `.optimal` is worse than a point the search's
    /// own rule admits.** The default search (`BranchAndBound()`, deterministic) answers
    /// `.optimal` v on a model for which a point exists that its own rule for incumbents admits
    /// on the problem as given (`IncumbentRule.admits` at the default tolerance 1e-7; the checker
    /// of §13.4 accepts it too) and that is better than v by far more than the gap. So v is not
    /// the optimum of the points the search itself takes; and it is not the optimum of the model
    /// as written either (HiGHS at 1e-9, exact gap: infeasible for six of the seven, 22.8158422254
    /// for seed 52).
    ///
    /// The witness is HiGHS's optimum of the model with every side widened by 0.95 of the rule's
    /// allowance; the test checks it with the rule itself. HiGHS on the model as given, default
    /// tolerances / 1e-9: seed 52 12.0 / 22.8158422254; 63, 85, 406, 980 infeasible / infeasible;
    /// 67 no answer / infeasible; 793 −31.6195562 / infeasible.
    ///
    /// Only seed 52 carries the event `pointRulesDisagreed`: the other six answers are those of
    /// the search as it was before the three repair passes. Measured on seeds 1 to 1000: these
    /// seven with every default; 39 of 5,095 `.optimal` answers over eight configurations (10
    /// models) are the optimum of no reading, 28 of them without the event.
    ///
    /// Where the better point is lost, as far as one probe run and the reading tell: three judges
    /// of "is there a point here" work at three tolerances in one search. (1) The presolve's
    /// bound tightening with the default rules: seeds 63, 406 and 980 are answered at the root, in
    /// one node, from a problem that no longer holds the witness, although the LP relaxation of
    /// the model as given has the witness's value (5.0000006, −24.9999995, 11.00001 by
    /// `Simplex.solve`). (2) The node engine: a node whose LP it calls infeasible is closed with
    /// nothing kept and no second look (`TreeSearch.solveAndExpand`, `case .infeasible`); the LP
    /// with the integer columns fixed at the witness's values is infeasible for the primal, the
    /// dual and the unscaled primal method on seeds 52, 406 and 793, and the rule for incumbents
    /// admits the witness there. (3) The rule for incumbents, 1e-7 times the row's unit on the
    /// problem as given, and since the third repair pass the checker's 1e-6 at a leaf. The answer
    /// is the best point that (1) and (2) left over.
    ///
    /// What must hold: an answer `.optimal` is no worse, beyond the gap, than a point the
    /// search's own rule admits. (Which answer is right is the owner's choice of a reading: the
    /// witness's value with HiGHS's default tolerances, or "infeasible" as HiGHS says at both; a
    /// value between them is the optimum of no reading.)
    @Test(arguments: ReviewTRE01Group.witnesses)
    func anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits(seed: UInt64, witness: [Double]) async throws {
        let lp = G.planted(seed)
        // The witness is a point of the search's own kind, and of the checker's.
        try #require(IncumbentRule.admits(witness, on: lp, feasibility: Tolerances().primalFeasibility))
        try #require(FinalCheck.isAcceptedByTheChecker(witness, on: lp))
        let worth = lp.objective(at: witness)

        let answer = try await G.search(.primal).solve(lp, context: SolveContext())
        guard answer.status == .optimal else { return }
        let value = try #require(answer.objectiveValue)
        #expect(
            !G.isBetter(worth, than: value),
            "seed \(seed): .optimal \(value), and a point the rule for incumbents admits is worth \(worth)")
    }

    /// **The same finding on a model of the review's own** (model 225 of its family "hair", seven
    /// integer columns, nothing from the step-3 review's generator): one column has the lower
    /// bound 9e-8 and one equality row the side −3.99999991, each a hair off a whole number.
    /// As written the model has no point (HiGHS 1.16.1 at 1e-9: infeasible). With HiGHS's default
    /// tolerances the optimum is 4, at a whole point that misses the bound and the row by 9e-8;
    /// the rule for incumbents admits that point. The default search answers `.optimal` 6, at the
    /// root: its presolve rounds the bound up to 1 (the reading as written), and its rule for
    /// incumbents then lets the row be missed by 9e-8 (the reading within tolerances). 6 is the
    /// optimum of neither reading.
    ///
    /// On the review's five families built on the edge of a tolerance (1,200 models, both
    /// engines, 7,200 searches) this is the one model where a deterministic search with every
    /// default is worse than a point of HiGHS's that its own rule admits and is not the optimum
    /// as written either.
    @Test func aBoundAndASideAHairOffWholeAreReadTwoWaysInOneAnswer() async throws {
        let inf = Double.infinity
        let lp = denseMIP(
            c: [2, -3, 6, 2, -5, 2, 8],
            rows: [
                [0, 0, 0, 7, 0, 0, 0], [9, -8, 0, 0, -1, 4, 0], [0, -9, 0, 0, 5, 0, 0], [4, 4, 0, 0, 1, 0, -6],
                [-2, 0, -7, 1, -5, 0, -8],
            ],
            rl: [-0.18895523262448696, -3.99999991, -inf, 5, 6.844848601375368],
            ru: [inf, -3.99999991, -13.284227729863183, inf, 10.413180168321476],
            xl: [-1, -1, -1, 9e-08, -2, 0, -1], xu: [2, 1, 2, 1, 1, 3, 1.99999991], integer: [0, 1, 2, 3, 4, 5, 6])
        let witness: [Double] = [-1, 1, 1, 0, -1, 3, -1]
        try #require(IncumbentRule.admits(witness, on: lp, feasibility: Tolerances().primalFeasibility))
        try #require(FinalCheck.isAcceptedByTheChecker(witness, on: lp))
        #expect(lp.objective(at: witness) == 4)
        for method in [Simplex.Method.primal, .dual] {
            let answer = try await G.search(method).solve(lp, context: SolveContext())
            guard answer.status == .optimal else { continue }
            let value = try #require(answer.objectiveValue)
            #expect(!G.isBetter(4, than: value), "\(method): .optimal \(value), and a point the rule for incumbents admits is worth 4")
        }
    }

    // MARK: Item 2 (d) of the review: a limit that ends the second whole solve

    /// **Finding (medium): in a pure LP, a time limit that ends the second whole solve is
    /// reported as a numerical failure, and the point that solve holds is dropped.** The root's
    /// point misses a row and the final check is going to refuse it, so the engine solves the
    /// problem once more, whole, in what is left of the time (`BranchAndBound.runSearch`, the
    /// block for a problem without integer columns). Where that solve is stopped by the clock:
    ///
    /// - with a point in hand that the final check accepts (`.feasible(stoppedBy: .timeLimit)`,
    ///   here the optimum itself), the search answers "the returned point failed its final check",
    ///   with no point: a healthy point is lost, and the status names a failure where time ran out;
    /// - without a point (`.noSolution(stoppedBy: .timeLimit)`), the same failure: a caller who
    ///   would give more time on a time limit is told of a numerical failure.
    ///
    /// In the tree the same stop is a stop (`theWholeSolveOfALeafStaysInsideTheTimeLimit`). The
    /// green test `FinalCheckRootTests.aWholeSolveThatIsNoBetterLeavesTheFailure` holds today's
    /// answer for both statuses, among nine others that are right to stay failures.
    ///
    /// What must hold: the stop is the answer, with the point where there is one.
    @Test func aPureLPWhoseSecondSolveIsStoppedByTheClockAnswersWithTheStop() async throws {
        // min 2·x, x in [0, 10], 3·x ≥ 3: the optimum is 2 at x = 1; the root's 0.9 misses the row by 0.3.
        let lp = denseMIP(c: [2], rows: [[3]], rl: [3], ru: [.infinity], xu: [10], integer: [])
        let stopped = ReviewTRE01ScriptedRoot(
            root: [0.9], rootObjective: 1.8,
            whole: SolveRecord(status: .feasible(stoppedBy: .timeLimit), objectiveValue: 2, primal: [1]))
        let kept = try await BranchAndBound(engine: stopped).solve(lp, context: SolveContext())
        #expect(kept.status == .feasible(stoppedBy: .timeLimit), "with a point: \(kept.status)")
        #expect(kept.primal == [1], "with a point: \(kept.primal ?? [])")

        let empty = ReviewTRE01ScriptedRoot(
            root: [0.9], rootObjective: 1.8, whole: SolveRecord(status: .noSolution(stoppedBy: .timeLimit)))
        let without = try await BranchAndBound(engine: empty).solve(lp, context: SolveContext())
        #expect(without.status == .noSolution(stoppedBy: .timeLimit), "without a point: \(without.status)")
    }

    // MARK: Beside the group: a root LP that does not finish

    /// **Finding (high by the letter, and not in the group's code): the default search fails on a
    /// model of six columns and five rows that HiGHS solves.** Model 131 of the review's family
    /// `wide` (entries from 0.0008 to 7.4 million in one matrix, four integer columns): every
    /// configuration the review ran (primal and dual node engine, deterministic, gap 1e-4 and 1e-9,
    /// three workers) answers `.numericalFailure("the root LP did not finish within its iteration
    /// limit")` with no node. HiGHS 1.16.1 answers -2.9283112893998 at its default tolerances and
    /// at 1e-9, at the point below, which the checker accepts (as printed it misses one row, the
    /// equality of side 371,638, by 8.8e-8). It is the root LP of the node engine, before anything
    /// of group TRE-01 runs; it was met on 1 of 240 models of that family and on none of the 3,260
    /// other models with integer columns that the review searched with a scaled engine.
    ///
    /// What must hold: a model this small with a point the checker accepts is solved.
    @Test func theRootLPOfASmallBadlyScaledModelFinishes() async throws {
        let inf = Double.infinity
        let lp = denseMIP(
            c: [-5, 1.48, 33.900000000000006, 6, -79.10000000000001, -1.48],
            rows: [
                [-9.055542009147317, 50.378110892179855, -5076.508315056264, -0.0024897770869156226, 60.273877696867295, 0.07193770699424126],
                [3.4436199266626613, -0.5167209724760214, 17.66584720675101, -0.0033278278137062103, 6125820.953023322, 0],
                [-0.0008798273297227268, 7.449709895504893, -5.830287461913818, 6.910035430368571, -6062476.379725529, -48.0237127038875],
                [0.07015743192790125, 0, 0.0047861428420723304, -0.0040962492968783844, 0.002841780602442015, 7350261.4214971205],
                [0.003334742891471356, 5.369913032820036, 2539.994391035035, -0.4910479305259681, -2807323.864464552, 0],
            ],
            rl: [-691.5593694410268, -810974.3720701514, 802393.3530738974, -inf, 371638.57067207963],
            ru: [8221.480044183627, inf, inf, 29401045.60726234, 371638.57067207963],
            xl: [-1, -2, -1, -1, -2, 1], xu: [0, -1, 0, 2, 0, 4], integer: [0, 2, 3, 5])
        let point: [Double] = [0, -2, 0, -1, -0.1323854451403, 3]
        try #require(FinalCheck.isAcceptedByTheChecker(point, on: lp))
        for method in [Simplex.Method.primal, .dual] {
            let answer = try await G.search(method).solve(lp, context: SolveContext())
            #expect(answer.status == .optimal, "\(method): \(answer.status)")
        }
    }

    // MARK: Row TRE-01.7 after the repairs

    /// **Finding (medium): the test of row TRE-01.7 holds a list that the repairs made false, and
    /// is red wherever it runs the row's 100 models.** `NodePropagationTests.propagationKeepsTheOptimum`
    /// expects the models of `numericalFailuresMeasured`, 27 and 57, to end `.numericalFailure`
    /// with the option on ("a model that joins or leaves this list turns the test red"). Since
    /// the repair passes both are `.optimal` with the option, with the objective of the search
    /// without it (586.9662419268603 and 509.94404496552164, both node engines, with cuts and
    /// with three workers: the review's probe on the same generator call). A debug run looks at
    /// models 1 to 25 and stays green; a release run looks at all 100 and finds the list wrong.
    /// The sentences of that test and of
    /// `NodePropagationFindingTests.propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays`
    /// ("models 27 and 57 … are `.numericalFailure` with it") are false with it.
    ///
    /// What must hold: the list names the models that fail, today none.
    @Test func theModelsListedAsFailingWithTheOptionStillFail() async throws {
        let listed = NodePropagationTests.numericalFailuresMeasured
        var failing: [Int] = []
        for k in listed {
            let outcomes = try await NodePropagationTests.outcomes(k...k, with: SearchOptions(nodePropagation: true))
            if case .numericalFailure = outcomes[0].status.on { failing.append(k) }
        }
        #expect(failing == listed, "listed as failing with the option: \(listed); failing today: \(failing)")
    }
}

@Suite struct ReviewTRE01GroupConfirmationTests {
    typealias G = ReviewTRE01Group

    /// The witnesses of `anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits` are what that test
    /// says: each planted point of the family (the point the step-3 review built the model
    /// around) passes the rule for incumbents, on all 1,000 seeds; the family is built on the
    /// edge of that rule and nowhere else.
    @Test func thePlantedPointsPassTheRuleForIncumbents() {
        var refused: [UInt64] = []
        for seed in UInt64(1)...1000 {
            let (lp, point) = ReviewTRE01Step3.planted(seed: seed, mixed: true)
            if !IncumbentRule.admits(point, on: lp, feasibility: Tolerances().primalFeasibility) { refused.append(seed) }
        }
        #expect(refused == [])
    }

    // MARK: Item 3 of the review: the option against `.none` on a family of the review's own

    /// What `propagationChangesNoAnswerOnTheReviewsFamily` measured on model `seed`.
    struct Pair: Sendable {
        var seed: UInt64
        var feasible: Bool
        var off: SolveStatus, on: SolveStatus
        var objectiveOff: Double?, objectiveOn: Double?
        var accepted: Bool
        var closed: Int
    }

    /// Item 3 of the review, on a family that no test of the group uses (`ReviewTRE01Group.own`:
    /// whole data, an equality row, columns with ranges up to 60, pure integer and mixed, every
    /// fifth model without a point): a deterministic search with `nodePropagation` and one with
    /// `.none`, both at a gap of 1e-9, have the same status on every model, the same objective to
    /// 1e-9 where both are optimal, a point the checker accepts, and never `.infeasible` for a
    /// model built around a point. The same was measured on 1,440 models read from files (six
    /// families, HiGHS 1.16.1 beside them): the numbers are in the review's report.
    @Test func propagationChangesNoAnswerOnTheReviewsFamily() async throws {
        #if DEBUG
        let seeds: ClosedRange<UInt64> = 1...60
        #else
        let seeds: ClosedRange<UInt64> = 1...300
        #endif
        let tight = Gap(relative: 1e-9, absolute: 1e-9)
        var pairs: [Pair] = []
        for seed in seeds {
            let (lp, feasible) = G.own(seed)
            var context = SolveContext()
            context.timeLimit = 20
            let off = try await BranchAndBound(search: .none, gap: tight, deterministic: true).solve(lp, context: context)
            let on = try await BranchAndBound(search: SearchOptions(nodePropagation: true), gap: tight, deterministic: true)
                .solve(lp, context: context)
            pairs.append(
                Pair(
                    seed: seed, feasible: feasible, off: off.status, on: on.status, objectiveOff: off.objectiveValue,
                    objectiveOn: on.objectiveValue,
                    accepted: on.primal.map { FinalCheck.isAcceptedByTheChecker($0, on: lp) } ?? true,
                    closed: on.nodesClosedByPropagation))
        }
        for p in pairs {
            #expect(p.on == p.off, "model \(p.seed): \(p.on) with the option, \(p.off) without")
            #expect(p.off == (p.feasible ? .optimal : .infeasible), "model \(p.seed): \(p.off) without the option")
            #expect(p.accepted, "model \(p.seed): the point with the option is not one the checker accepts")
            if p.on == .optimal, p.off == .optimal, let a = p.objectiveOff, let b = p.objectiveOn {
                #expect(abs(a - b) <= 1e-9 * Swift.max(1, abs(a)), "model \(p.seed): \(a) without, \(b) with")
            }
        }
        let closed = pairs.reduce(0) { $0 + $1.closed }
        print("TRE-01 group review, own family: \(pairs.count) models, \(pairs.filter { !$0.feasible }.count) without a point, nodes closed by propagation \(closed)")
    }

    /// Item 3, determinism: three deterministic runs with the option, on one, three and one
    /// worker, are one search to the bit and to the event (`NodePropagationTests.fingerprint`),
    /// on the first models of the review's own family; and item 4: a search made without naming
    /// `search`, one with `.none` and one with `SearchOptions()` are one search to the bit and to
    /// the event.
    @Test func runsWithTheOptionAreOneSearchAndTheOptionOffIsTheSearchWithoutIt() async throws {
        #if DEBUG
        let seeds: ClosedRange<UInt64> = 1...12
        #else
        let seeds: ClosedRange<UInt64> = 1...60
        #endif
        var differing: [UInt64] = [], off: [UInt64] = []
        for seed in seeds {
            let lp = G.own(seed).lp
            let with = BranchAndBound(search: SearchOptions(nodePropagation: true), deterministic: true)
            let first = try await NodePropagationTests.fingerprint(with, lp, threads: 1)
            for threads in [3, 1] {
                let again = try await NodePropagationTests.fingerprint(with, lp, threads: threads)
                if again != first { differing.append(seed) }
            }
            let plain = try await NodePropagationTests.fingerprint(BranchAndBound(deterministic: true), lp, threads: 1)
            let named: [BranchAndBound<Simplex>] = [
                BranchAndBound(search: .none, deterministic: true), BranchAndBound(search: SearchOptions(), deterministic: true),
            ]
            for other in named {
                let again = try await NodePropagationTests.fingerprint(other, lp, threads: 1)
                if again != plain { off.append(seed) }
            }
        }
        #expect(differing == [])
        #expect(off == [])
    }

    /// Item 2 (b), the side that holds: on the first planted mixed models, with every default and
    /// both node engines, each `.optimal` answer returns a point that the checker of §13.4
    /// accepts, with every integer column whole, and a bound that is not above its objective.
    /// (On seeds 1 to 1000 and eight configurations: 5,095 `.optimal` answers, none with a point
    /// the checker rejects.) What these answers do not hold is in the finding tests of item 2 (c).
    @Test func everyOptimalAnswerOnThePlantedModelsIsAPointTheCheckerAccepts() async throws {
        #if DEBUG
        let seeds: ClosedRange<UInt64> = 1...100
        #else
        let seeds: ClosedRange<UInt64> = 1...1000
        #endif
        var rejected: [String] = [], above: [String] = [], optimal = 0
        for seed in seeds {
            let lp = G.planted(seed)
            for method in [Simplex.Method.primal, .dual] {
                let answer = try await G.search(method).solve(lp, context: SolveContext())
                guard answer.status == .optimal, let x = answer.primal, let value = answer.objectiveValue else { continue }
                optimal += 1
                let whole = lp.integerColumns.allSatisfy { x[Int($0)] == x[Int($0)].rounded() }
                if !whole || !FinalCheck.isAcceptedByTheChecker(x, on: lp) { rejected.append("\(seed) \(method)") }
                if let bound = answer.bound, bound > value + 1e-9 * Swift.max(1, abs(value)) { above.append("\(seed) \(method)") }
            }
        }
        #expect(rejected == [])
        #expect(above == [])
        print("TRE-01 group review, planted mixed models \(seeds): \(optimal) optimal answers")
    }
}
