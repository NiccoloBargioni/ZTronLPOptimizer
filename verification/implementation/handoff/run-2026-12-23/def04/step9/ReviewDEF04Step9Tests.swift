import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Review of row DEF-04.9 (specification v0.2 §13.4): the final check of the point a search
// returns. Findings fail today and stay as bare failing tests; confirmations pass.

private let inf = Double.infinity

/// The largest miss of `x` in units of what the exact checker of §13.4 accepts on a bound or a
/// row, 1e-6·max(1, |side|): at most 1 is accepted.
private func missByTheChecker(_ x: [Double], _ lp: CompiledLP) -> Double {
    var worst = 0.0
    func side(_ miss: Double, _ side: Double) {
        if side.isFinite { worst = max(worst, miss / (1e-6 * max(1, abs(side)))) }
    }
    for j in 0..<lp.n {
        side(lp.xl[j] - x[j], lp.xl[j])
        side(x[j] - lp.xu[j], lp.xu[j])
    }
    let activity = lp.rowActivity(x)
    for i in 0..<lp.m {
        side(lp.rl[i] - activity[i], lp.rl[i])
        side(activity[i] - lp.ru[i], lp.ru[i])
    }
    return worst
}

private enum Step9Models {
    /// A pure LP of 3 columns and 2 rows over many decades (a random model; nothing planted).
    static var wideLP: CompiledLP {
        NodePropagationTests.problem(
            c: [0.592, 1.133, 3.364], xl: [0, 0, 0], xu: [0.7534564, 0.8102742, 1891.6919], integers: [],
            rows: [
                ([(0, 77629.0), (1, -0.445), (2, -44.766)], -46229.88853020591, inf),
                ([(0, -0.18286), (1, 2.783), (2, -68909.0)], -inf, -83752882.26110461),
            ])
    }

    /// Two blocks d·x = y with y whole; the first x has its bound 1/3 written with seven
    /// decimals. Each has a row over x and a binary that the column bounds imply, and one row
    /// joins the binaries.
    static var sevenDecimals: CompiledLP {
        NodePropagationTests.problem(
            c: [0, -2.1, -4, 0, -2.1, -1.7], xl: [0, 0, 0, 0, 0, 0], xu: [0.3333333, 3, 1, 1, 7, 1],
            integers: [1, 2, 4, 5],
            rows: [
                ([(0, 3.0), (1, -1.0)], 0, 0),
                ([(0, 6.0), (2, 1.0)], -inf, 2.9999998),
                ([(3, 7.0), (4, -1.0)], 0, 0),
                ([(3, 500_000.0), (5, 1.0)], -inf, 500_001),
                ([(2, 5.0), (5, 4.0)], -inf, 8),
            ])
    }

    /// min 0.1·x + M·a + 0.3·y − M·b with a = b = 1, x + y ≥ 2.3, y ≥ 0.7·a: the optimum is
    /// 0.37 at (1.6, 1, 0.7, 1), where the two terms of size M cancel.
    static func cancelling(_ M: Double, integers: [Int32]) -> CompiledLP {
        NodePropagationTests.problem(
            c: [0.1, M, 0.3, -M], xl: [0, 0, 0, 0], xu: [10, 1, 10, 1], integers: integers,
            rows: [
                ([(1, 1.0), (3, -1.0)], 0, 0), ([(1, 1.0)], 1, inf), ([(0, 1.0), (2, 1.0)], 2.3, inf),
                ([(2, 1.0), (1, -0.7)], 0, inf),
            ])
    }

    /// The same small part beside fixed costs of M in all and an objective constant of −M.
    static func constant(_ M: Double) -> CompiledLP {
        let lp = NodePropagationTests.problem(
            c: [0.1, 0.3, M / 4, M / 4, M / 2], xl: [0, 0, 0, 0, 0], xu: [10, 10, 1, 1, 1], integers: [2, 3, 4],
            rows: [
                ([(2, 1.0), (3, 1.0), (4, 1.0)], 3, inf), ([(0, 1.0), (1, 1.0)], 2.3, inf),
                ([(1, 1.0), (2, -0.7)], 0, inf),
            ])
        return CompiledLP(
            a: lp.a, c: lp.c, c0: -M, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru, integerColumns: lp.integerColumns)
    }

    /// max x, x in [0, 10], 2·x ≤ 3: the bounds-only presolve makes the row the bound 1.5.
    static var singletonRow: CompiledLP {
        denseMIP(c: [1], rows: [[2]], rl: [-inf], ru: [3], xu: [10], integer: [], sense: .maximize)
    }
}

@Suite struct ReviewDEF04Step9FindingTests {
    /// Finding 1 (high). A pure LP: the root's point is the answer, it comes from one engine run
    /// at the engine's scaled tolerance, unrefined, and nothing admitted it before the check.
    /// `Simplex(.primal)` alone solves the model; the default search answered `.optimal`
    /// 4088.711112967 with a point that misses a side of 46,230 by 7.7e-5 (1.7e-9 of it, 600
    /// times inside what the exact checker of §13.4 accepts) and now answers the numerical failure.
    @Test func aPureLPThatTheEngineAloneSolvesIsNotAFailureOfTheSearch() async throws {
        let lp = Step9Models.wideLP
        let alone = try await Simplex(.primal).solve(lp)
        #expect(alone.status == .optimal, "the premise: \(alone.status)")
        let search = try await BranchAndBound().solve(lp)
        #expect(search.status == .optimal, "\(search.status); \(search.defenses)")
        #expect(search.primal.map { missByTheChecker($0, lp) <= 1 } == true)
    }

    /// Finding 2 (high). In the tree a candidate is admitted on the problem after the
    /// bounds-only presolve, which has freed the row 6·x0 + w ≤ 2.9999998 (the bounds imply it).
    /// A node LP of the dual simplex has x0 = 1/3, 3.3e-8 over its bound and inside the
    /// tolerance: 2e-7 over the freed row. The exact checker accepts it (1e-6·2.9999998). The
    /// search answered −20.8; now that one point ends it as a numerical failure, though
    /// (0.3333333, 1, 1, 1, 7, 0) has the same objective and is admitted on the problem as given.
    @Test func aCandidateTheProblemAsGivenDoesNotAdmitDoesNotEndTheSearch() async throws {
        let lp = Step9Models.sevenDecimals
        #expect(IncumbentRule.admits([0.3333333, 1, 1, 1, 7, 0], on: lp, feasibility: 1e-7), "the premise")
        let search = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
        #expect(search.status == .optimal, "\(search.status); \(search.defenses)")
        #expect(search.objectiveValue.map { abs($0 + 20.8) <= 1e-9 } == true, "\(String(describing: search.objectiveValue))")
    }

    /// Finding 3 (high). The reported objective is a plain sum and the limit is 1e-9·max(1, |v|):
    /// where terms cancel, the rounding of the sum alone is more. Healthy points, exact in every
    /// row, are refused from M = 1e7 on (reported 0.3700000010430813 for 0.37).
    @Test(arguments: [1e7, 1e9, 1e12])
    func anObjectiveWhoseTermsCancelIsNotAFailure(_ M: Double) async throws {
        for (name, lp) in [
            ("integer", Step9Models.cancelling(M, integers: [1, 3])), ("pure LP", Step9Models.cancelling(M, integers: [])),
            ("objective constant", Step9Models.constant(M)),
        ] {
            for presolve in [MILPPresolve.boundsOnly, .reduce] {
                let search = try await BranchAndBound(presolve: presolve).solve(lp)
                #expect(search.status == .optimal, "\(name), \(presolve): \(search.status); \(search.defenses)")
            }
        }
    }

    /// Finding 4 (low). The README's row on `BranchAndBound` lists what ends a solve with
    /// `.numericalFailure`; the final check is a new cause and is not among them.
    @Test func theReadmeNamesTheFinalCheckAmongTheNumericalFailures() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let readme = try String(contentsOf: root.appendingPathComponent("README.md"), encoding: .utf8)
        let row = try #require(readme.split(separator: "\n").first { $0.hasPrefix("| `BranchAndBound` |") })
        #expect(row.contains("final check"))
    }
}

@Suite struct ReviewDEF04Step9ConfirmationTests {
    /// What `IncumbentViolationTests` pinned, on a point the check admits: the violation of the
    /// answer is measured on the problem as given (the row, 8e-8) and not on the tightened copy
    /// (its bound, 4e-8). And the edge: 1.2e-7 over the row is refused.
    @Test func theToleranceIsTheRulesOnTheProblemAsGiven() async throws {
        let lp = Step9Models.singletonRow
        let inside = try await BranchAndBound(engine: FixedAnswerEngine(x: [1.5 + 4e-8], objective: -(1.5 + 4e-8))).solve(lp)
        #expect(inside.status == .optimal && inside.finalChecks == 1, "\(inside.status)")
        #expect(inside.violation?.bounds == 0)
        #expect(inside.violation.map { abs($0.rows - 8e-8) < 1e-14 } == true)
        // 6e-8 over the bound of the copy is within its tolerance; the row as given is missed by 1.2e-7.
        let outside = try await BranchAndBound(engine: FixedAnswerEngine(x: [1.5 + 6e-8], objective: -(1.5 + 6e-8))).solve(lp)
        #expect(outside.status == FinalCheckTests.failure && outside.finalChecks == 1, "\(outside.status)")
        #expect(outside.defenses.map(\.kind) == [.finalCheckFailed])
    }

    /// The check reads the problem as given and not the copy the search works on: the sum of ten
    /// columns with the bound 1 is at most 10 by the bounds, so the presolve frees that row; a
    /// point 5e-8 over each bound is 5e-7 over the row as given. (Mutant: `on: lp` in `finished`;
    /// the row's own tests let it through.)
    @Test func aRowThePresolveFreedIsCheckedAsGiven() async throws {
        let lp = denseMIP(
            c: [Double](repeating: -1, count: 10), rows: [[Double](repeating: 1, count: 10)], rl: [-inf], ru: [10],
            xu: [Double](repeating: 1, count: 10), integer: [])
        let copy = Presolve.run(lp, tolerances: .default, mode: .boundsOnly).reduced
        let x = [Double](repeating: 1 + 5e-8, count: 10)
        #expect(IncumbentRule.admits(x, on: copy, feasibility: 1e-7), "the premise")
        let answer = try await BranchAndBound(engine: FixedAnswerEngine(x: x, objective: lp.internalObjective(at: x))).solve(lp)
        #expect(answer.status == FinalCheckTests.failure && answer.primal == nil, "\(answer.status)")
    }

    /// The tolerance is the engine's, not the default: a simplex at ten times the tolerances
    /// returns a point more than 1e-7 and less than 1e-6 out, and it is an answer.
    @Test func theToleranceIsTheEngines() async throws {
        let lp = NodePropagationTests.problem(
            c: [0, -2.1, -4], xl: [0, 0, 0], xu: [0.3333332, 3, 1], integers: [1, 2],
            rows: [([(0, 3.0), (1, -1.0)], 0, 0), ([(0, 1.0), (2, 1.0)], -inf, 1.3333332)])
        let answer = try await BranchAndBound(
            engine: Simplex(.dual, tolerances: Tolerances().scaled(by: 10)), deterministic: true).solve(lp)
        #expect(answer.status == .optimal && answer.defenses.isEmpty, "\(answer.status)")
        let x = try #require(answer.primal)
        #expect(!IncumbentRule.admits(x, on: lp, feasibility: 1e-7), "the premise: \(x)")
    }

    /// What the check is for, with a real engine and nothing planted: the root run of the dual
    /// simplex ends on this LP 8.4e-5 past a side of 1.59, 53 times what the exact checker of
    /// §13.4 accepts, with an objective 4e-4 off. It was returned as `.optimal`. An answer that
    /// is right (as `Simplex(.dual)` alone gives it) passes this test as well.
    @Test func aWrongPointOfARealEngineIsNotReturned() async throws {
        let lp = NodePropagationTests.problem(
            c: [-0.872, 0.871, 1.067], xl: [0, 0, 0], xu: [0.01755616, 867.0274000000001, 0.05223595], integers: [],
            rows: [
                ([(0, -212.86), (2, 0.0001002)], -0.38219282081060946, inf),
                ([(1, -645.69)], -127641.45019456801, -127641.45019456801),
                ([(0, -0.046818), (2, 81.75800000000001)], 1.5886396399261866, 1.5886396399261866),
                ([(1, 0.021757), (2, -0.24584000000000003)], -inf, 7.6043443565178945),
                ([(0, -0.002147), (1, 4859.3)], 960597.3438160577, inf),
                ([(0, 717.1800000000001)], -inf, 1.4129145254354143),
                ([(0, -0.028115), (1, 0.0059295)], 0.9314387922502694, inf),
            ])
        let answer = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
        #expect(answer.finalChecks == 1)
        if let x = answer.primal {
            #expect(missByTheChecker(x, lp) <= 1, "\(missByTheChecker(x, lp))")
        } else {
            #expect(answer.status == FinalCheckTests.failure, "\(answer.status)")
        }
    }

    /// The objective's limit through a whole solve, both sides of zero and of 1.
    @Test func theReportedObjectiveIsComparedAtOnePartInABillion() async throws {
        for (cost, off, passes) in [(1.0, 1e-9, true), (1.0, 2e-9, false), (1.0, -1e-9, true), (1.0, -2e-9, false),
                                    (1e-3, 9e-10, true), (1e-3, 1.1e-9, false), (1e6, 1e-3, true), (1e6, 2e-3, false)] {
            let lp = denseMIP(c: [cost], rows: [[2]], rl: [-inf], ru: [3], xu: [10], integer: [], sense: .maximize)
            let answer = try await BranchAndBound(
                engine: FixedAnswerEngine(x: [1.5], objective: -(1.5 * cost + off))).solve(lp)
            #expect((answer.status == .optimal) == passes, "cost \(cost), off \(off): \(answer.status)")
        }
    }

    /// Maximization with an objective constant, both simplex methods and both presolves:
    /// one check, no event, and the objective reported is the point's.
    @Test func aMaximizationWithAConstantPassesUnderBothPresolves() async throws {
        for k in 0..<20 {
            let base = InstanceGenerator.randomMILP(
                rows: 4, columns: 9, seed: UInt64(77_000 + k), integerFraction: k % 2 == 0 ? 0.6 : 1, upper: 2,
                integralData: k % 3 != 0)
            let lp = CompiledLP(
                a: base.a, c: base.c, c0: -12_345.678, sense: .maximize, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru,
                integerColumns: base.integerColumns)
            for presolve in [MILPPresolve.boundsOnly, .reduce] {
                for engine in [Simplex(.primal), Simplex(.dual)] {
                    let answer = try await BranchAndBound(engine: engine, presolve: presolve).solve(lp)
                    #expect(answer.status == .optimal && answer.finalChecks == 1 && answer.defenses.isEmpty, "\(k) \(answer.status)")
                    let x = try #require(answer.primal)
                    #expect(answer.objectiveValue.map { abs($0 - FinalCheck.objective(of: lp, at: x)) <= 1e-10 * abs($0) } == true)
                    #expect((answer.objectiveValue ?? 0) > 12_345)
                }
            }
        }
    }

    /// A search stopped by its node limit with an incumbent is checked too, and what a caller
    /// sees of a refused point: the failure in the record and in the last event, no point,
    /// objective, gap or violation, one event of the defense and one warning; the bound and the
    /// history stay.
    @Test func aStoppedSearchIsCheckedAndARefusedPointIsNotShown() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 12, columns: 30, seed: 41, upper: 3)
        let search = BranchAndBound(engine: Simplex(.dual), nodeLimit: 1, deterministic: true)
        let clean = try await search.solve(lp)
        #expect(clean.status == .feasible(stoppedBy: .nodeLimit) && clean.finalChecks == 1, "\(clean.status)")
        #expect(clean.primal != nil && clean.gap != nil && clean.defenses.isEmpty)

        let tap = EventTap()
        var context = SolveContext()
        context.progress = tap.callback
        let refused = try await FinalCheck.finalCheckFault.withValue(true) { try await search.solve(lp, context: context) }
        #expect(refused.status == FinalCheckTests.failure)
        #expect(refused.primal == nil && refused.objectiveValue == nil && refused.gap == nil && refused.violation == nil)
        #expect(refused.bound == clean.bound && refused.incumbents == clean.incumbents)
        #expect(refused.defenses.map(\.kind) == [.finalCheckFailed])
        #expect(refused.warnings.filter { $0.contains(DefenseEvent.Kind.finalCheckFailed.description) }.count == 1)
        var last: SolveStatus? = nil
        for event in await tap.finish() { if case .finished(let status, _) = event { last = status } }
        #expect(last == FinalCheckTests.failure)
    }

    /// No point, no check: infeasible and unbounded. An unbounded model shown with a point has
    /// that point checked, without an objective.
    @Test func onlyAnAnswerWithAPointIsChecked() async throws {
        let empty = try await BranchAndBound().solve(
            denseMIP(c: [1, 1], rows: [[1, 1]], rl: [3], ru: [inf], xu: [1, 1], integer: [0, 1]))
        #expect(empty.status == .infeasible && empty.finalChecks == 0)
        let ray = try await BranchAndBound().solve(denseMIP(c: [-1, 0], rows: [[1, -1]], rl: [-inf], ru: [2], integer: []))
        #expect(ray.status == .unbounded && ray.primal == nil && ray.finalChecks == 0, "\(ray.status)")
        let shown = try await BranchAndBound().solve(UnboundedRelaxationTests.knapsackWithAFreeColumn(columns: 6))
        #expect(shown.status == .unbounded && shown.primal != nil && shown.finalChecks == 1, "\(shown.status)")
        #expect(shown.defenses.isEmpty)
    }
}
