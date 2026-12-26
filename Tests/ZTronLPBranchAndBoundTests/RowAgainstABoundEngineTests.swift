// A row with one column against a bound of its column, through every engine's default
// solve and through the solves without presolve: seven answers a model. Written for the
// reading of HiGHS for a column that is not fixed (the owner's word of 2026-12-14 on
// findings F1 and F2 of the closing review of group PRE-16; the rule and its tests:
// `PresolveWorkspace.singletonRows()`, `RowAgainstABoundTests` in ZTronLPCoreTests).
// Target: ZTronLPBranchAndBoundTests, the one that sees every engine.
//
// What HiGHS 1.16.1 answers on the same models is said beside each
// (verification/implementation/handoff/redgreen-crossed-bounds/highs/between/).

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

enum RowAgainstABoundModels {
    static let inf = Double.infinity

    /// `coefficient·z` within [rl, ru], z within [xl, xu] with cost 1, w ≥ 0 with cost 1,
    /// `z + w ≥ 0`; with `integer`, also an integer column i in [0, 3] with cost 1 and
    /// `i + w ≥ 1.5`, so that the branch and bound has something to branch on.
    static func model(_ coefficient: Double, rl: Double, ru: Double, xl: Double, xu: Double, integer: Bool = false) -> CompiledLP {
        if integer {
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: 3, cols: 3, [(0, 0, coefficient), (1, 0, 1), (1, 1, 1), (2, 1, 1), (2, 2, 1)]),
                c: [1, 1, 1], xl: [xl, 0, 0], xu: [xu, inf, 3], rl: [rl, 0, 1.5], ru: [ru, inf, inf], integerColumns: [2])
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, coefficient), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [xl, 0], xu: [xu, inf], rl: [rl, 0], ru: [ru, inf])
    }

    /// One model: the row `coefficient·z` within [rl, ru], the column within [xl, xu].
    struct Case: Sendable, CustomStringConvertible {
        var coefficient: Double
        var rl: Double
        var ru: Double
        var xl: Double
        var xu: Double
        /// The value the row asks for, and how far beyond the column's bound it is.
        var asked: Double { (rl.isFinite ? rl : ru) / coefficient }
        var gap: Double { rl.isFinite ? asked - xu : xl - asked }
        var description: String { "\(coefficient)·z in [\(rl), \(ru)], z in [\(xl), \(xu)]" }

        /// A row that asks for at least `asked` of a column in [0, upper].
        static func atLeast(_ coefficient: Double, _ rl: Double, upper: Double = 1) -> Case {
            Case(coefficient: coefficient, rl: rl, ru: inf, xl: 0, xu: upper)
        }
        /// A row that asks for at most `ru` of a column in [1, 2].
        static func atMost(_ coefficient: Double, _ ru: Double) -> Case {
            Case(coefficient: coefficient, rl: -inf, ru: ru, xl: 1, xu: 2)
        }
    }

    struct Answer: Sendable {
        var engine: String
        var status: SolveStatus
        var primal: [Double]?
        var usesPresolve: Bool
    }

    /// The seven answers: both simplex methods and the interior point, each with and
    /// without presolve, and the branch and bound on the model with the integer column.
    static func answers(_ item: Case) async throws -> [Answer] {
        try await answers(
            lp: model(item.coefficient, rl: item.rl, ru: item.ru, xl: item.xl, xu: item.xu),
            mixed: model(item.coefficient, rl: item.rl, ru: item.ru, xl: item.xl, xu: item.xu, integer: true))
    }

    static func answers(_ item: Neighbour) async throws -> [Answer] {
        try await answers(lp: item.lp(), mixed: item.lp(integer: true))
    }

    /// A model in which the column of the row against a bound also stands in another row.
    /// The row asks x1, in [0, 1], for 1 + eps.
    struct Neighbour: Sendable, CustomStringConvertible {
        var description: String
        var rows: [[Double]]
        var rl: [Double]
        var ru: [Double]
        var c: [Double]
        var xl: [Double]
        var xu: [Double]

        /// The model; with `integer`, also an integer column i in [0, 3] and a column
        /// w ≥ 0, cost 1 each, with `i + w ≥ 1.5`.
        func lp(integer: Bool = false) -> CompiledLP {
            var entries: [(row: Int, col: Int, value: Double)] = []
            for (i, row) in rows.enumerated() {
                for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
            }
            let (m, n) = (rows.count, xl.count)
            guard integer else {
                return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
            }
            entries.append((m, n, 1))
            entries.append((m, n + 1, 1))
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: m + 1, cols: n + 2, entries), c: c + [1, 1], xl: xl + [0, 0],
                xu: xu + [3, inf], rl: rl + [1.5], ru: ru + [inf], integerColumns: [Int32(n)])
        }

        static let r = 1e6

        /// `min x0 + 2r·x1`, `x0 + r·x1 = r`, `x1 ≥ 1 + eps`, x0 in [0, r]; r = 1e6. With x1
        /// at 1 + eps the equation asks x0 for −r·eps.
        static func samePass(_ eps: Double) -> Neighbour {
            Neighbour(
                description: "x0 + r·x1 = r, x1 ≥ 1 + \(eps)", rows: [[1, r], [0, 1]], rl: [r, 1 + eps], ru: [r, inf],
                c: [1, 2 * r], xl: [0, 0], xu: [r, 1])
        }

        /// The same with the row arriving one pass later: `x1 + x2 ≥ 6 + eps`, `x2 = 5`.
        static func laterPass(_ eps: Double) -> Neighbour {
            Neighbour(
                description: "x0 + r·x1 = r, x1 + x2 ≥ 6 + \(eps), x2 = 5", rows: [[1, r, 0], [0, 1, 1], [0, 0, 1]],
                rl: [r, 6 + eps, 5], ru: [r, inf, 5], c: [1, 2 * r, 0], xl: [0, 0, 0], xu: [r, 1, 10])
        }

        /// A third column in the equation, which can follow: `min x0 + 2r·x1 + x3/2`,
        /// `x0 + r·x1 + x3 = r + 1`, `x1 + x2 ≥ 6 + eps`, `x2 = 5`, x3 in [0, 1].
        static func thirdColumn(_ eps: Double) -> Neighbour {
            Neighbour(
                description: "x0 + r·x1 + x3 = r + 1, x1 + x2 ≥ 6 + \(eps), x2 = 5",
                rows: [[1, r, 0, 1], [0, 1, 1, 0], [0, 0, 1, 0]], rl: [r + 1, 6 + eps, 5], ru: [r + 1, inf, 5],
                c: [1, 2 * r, 0, 0.5], xl: [0, 0, 0, 0], xu: [r + 1, 1, 10, 1])
        }

        /// The model of the review of step PRE-16.2: `min x0 + x1 + x3`, `x0 + x1 ≥ 1`,
        /// `3·x0 + 3·x1 ≤ 20`, `x1 + 1e-4·x2 = 1`, `x1 − x3 ≥ 1 + eps`, x0 in [0, 1],
        /// x2 in [0, 1e4], x3 ≥ 0.
        static func merge(_ eps: Double) -> Neighbour {
            Neighbour(
                description: "x1 + 1e-4·x2 = 1, x1 − x3 ≥ 1 + \(eps)",
                rows: [[1, 1, 0, 0], [3, 3, 0, 0], [0, 1, 1e-4, 0], [0, 1, 0, -1]], rl: [1, -inf, 1, 1 + eps],
                ru: [inf, 20, 1, inf], c: [1, 1, 0, 1], xl: [0, 0, 0, 0], xu: [1, 1, 1e4, inf])
        }
    }

    static func answers(lp: CompiledLP, mixed: CompiledLP) async throws -> [Answer] {
        var all: [Answer] = []
        for method in [Simplex.Method.dual, .primal] {
            let with = try await Simplex(method).solve(lp)
            let without = try await Simplex(method, presolve: false).solve(lp)
            all.append(Answer(engine: "simplex \(method)", status: with.status, primal: with.primal, usesPresolve: true))
            all.append(Answer(engine: "simplex \(method), no presolve", status: without.status, primal: without.primal, usesPresolve: false))
        }
        let interior = try await InteriorPoint().solve(lp)
        let interiorWithout = try await InteriorPoint(presolve: false).solve(lp)
        let search = try await BranchAndBound().solve(mixed)
        all.append(Answer(engine: "interior point", status: interior.status, primal: interior.primal, usesPresolve: true))
        all.append(Answer(engine: "interior point, no presolve", status: interiorWithout.status, primal: interiorWithout.primal, usesPresolve: false))
        all.append(Answer(engine: "branch and bound", status: search.status, primal: search.primal, usesPresolve: true))
        return all
    }
}

@Suite struct RowAgainstABoundEngineTests {
    static let inf = Double.infinity

    /// The bound is missed by less than the tolerance, in the column's units: every one of
    /// the seven solves answers "optimal". The solves that go through the presolve return
    /// the row's value: the row holds and the bound is missed by the gap.
    ///
    /// The first three are the models of findings F1 and F2. Until this reading the
    /// interior point and the branch and bound answered "infeasible" on all five. HiGHS:
    /// "optimal" on the first three. On the last two, the mirror images (a row that asks
    /// for less than the lower bound), its presolve reads one value too and its simplex
    /// then answers "infeasible" at z = 1; here the seven agree.
    static let within: [RowAgainstABoundModels.Case] = [
        .atLeast(1000, 1000.000001),
        .atLeast(2, 2.00000015),
        .atLeast(1e6, 1e6 + 0.05),
        .atMost(1000, 999.999999),
        .atMost(1e6, 1e6 - 0.05),
    ]

    @Test(arguments: within)
    func everyEngineAnswersOptimalWhereTheGapIsWithinTheTolerance(_ item: RowAgainstABoundModels.Case) async throws {
        #expect(item.gap > 0 && item.gap <= 1e-7)
        for answer in try await RowAgainstABoundModels.answers(item) {
            #expect(answer.status == .optimal, "\(answer.engine): \(answer.status)")
            guard answer.usesPresolve, let z = answer.primal?.first else { continue }
            #expect(z == item.asked, "\(answer.engine): z = \(z), the row asks for \(item.asked)")
        }
    }

    /// The gap is beyond the tolerance, in the column's units, while the row would be missed
    /// by less than the tolerance of its own units with the column at its bound (small
    /// coefficients; the last has the coefficient 1): every one of the seven solves answers
    /// "infeasible", the solves without presolve too. HiGHS: "infeasible" with its presolve
    /// on all five; without it, "optimal" on the fourth (z = 1) and "infeasible" on the
    /// others. (From 2026-12-14 until this reading the presolve read the first four as one
    /// value, and the three solves through the whole presolve answered "optimal" where the
    /// solves without it and the branch and bound answered "infeasible".)
    static let beyond: [RowAgainstABoundModels.Case] = [
        .atLeast(0.001, 0.001 + 0.001 * 1.2e-7),
        .atLeast(0.5, 0.5 + 0.5 * 1.2e-7),
        .atLeast(0.001, 0.001 + 0.001 * 1e-6),
        .atMost(0.001, 0.001 - 0.001 * 1.2e-7),
        .atLeast(1, 1 + 2e-7),
    ]

    @Test(arguments: beyond)
    func everyEngineAnswersInfeasibleWhereTheGapIsBeyondTheTolerance(_ item: RowAgainstABoundModels.Case) async throws {
        #expect(item.gap > 1e-7)
        for answer in try await RowAgainstABoundModels.answers(item) {
            #expect(answer.status == .infeasible, "\(answer.engine): \(answer.status)")
        }
    }

    /// Feasible in intent at 1e12: `0.7·z ≥ 7e11` with z ≤ 1e12 asks for one unit in the last
    /// place more than the bound. Every one of the seven solves answers "optimal" at
    /// z = 1e12. HiGHS: "infeasible" with its presolve, "unknown" without.
    @Test func everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude() async throws {
        #expect(7e11 / 0.7 > 1e12)
        for answer in try await RowAgainstABoundModels.answers(.atLeast(0.7, 7e11, upper: 1e12)) {
            #expect(answer.status == .optimal && answer.primal?.first == 1e12, "\(answer.engine): \(answer.status), \(answer.primal ?? [])")
        }
    }

    /// The column of the row also stands in an equation with a large coefficient, which
    /// cannot follow the row's value: with x1 at 1 + eps, within the tolerance of its bound,
    /// `x0 + r·x1 = r` asks x0 for −r·eps, below its bound 0 by more than the tolerance.
    /// HiGHS 1.16.1 answers "infeasible" on these models, with and without its presolve;
    /// with its reading so does every one of the seven solves here. (With the column kept
    /// at its bound, as built earlier on 2026-12-14, the three solves through the whole
    /// presolve answered "optimal" and the other four "infeasible".)
    static let cannotFollow: [RowAgainstABoundModels.Neighbour] = [
        .samePass(1e-8), .samePass(5e-8), .laterPass(1e-8), .laterPass(5e-8),
    ]

    @Test(arguments: cannotFollow)
    func everyEngineAnswersInfeasibleWhereAnEquationCannotFollowTheRowsValue(_ item: RowAgainstABoundModels.Neighbour) async throws {
        for answer in try await RowAgainstABoundModels.answers(item) {
            #expect(answer.status == .infeasible, "\(answer.engine): \(answer.status)")
        }
    }
}

/// Findings, as tests that fail on the code as it stands. Nothing is repaired.
@Suite struct RowAgainstABoundEngineFindingTests {
    /// A column that is fixed in the model, and a row that asks for another value: the
    /// seven solves do not give one answer. The rule for a fixed column is not the one
    /// changed on 2026-12-14 (the row has no column left and is read in its own units), and
    /// the answers were the same before that change. The two mechanisms are the ones held
    /// in `CrossedBoundsEngineFindingTests` for two rows on one column: the simplex accepts
    /// a row missed by more than the tolerance where the miss is small beside the row's
    /// terms, and the engine without presolve refuses a row missed by less.
    ///
    /// `1000·z ≥ 1000.000001` with z = 1 (the row missed by 1e-6). Measured: the presolve
    /// "infeasible"; both simplex methods "optimal" at z = 1, with presolve (after a second
    /// run) and without; the interior point "infeasible" with presolve and "optimal"
    /// without; the branch and bound "infeasible". HiGHS: "infeasible".
    ///
    /// `0.001·z ≥ 0.00100000012` with z = 1 (the row missed by 1.2e-10). Measured: the
    /// presolve one value; both simplex methods and the interior point "optimal" with
    /// presolve and "infeasible" without; the branch and bound "infeasible". HiGHS:
    /// "optimal" with its presolve.
    static let fixed: [RowAgainstABoundModels.Case] = [
        RowAgainstABoundModels.Case(coefficient: 1000, rl: 1000.000001, ru: .infinity, xl: 1, xu: 1),
        RowAgainstABoundModels.Case(coefficient: 0.001, rl: 0.001 + 0.001 * 1.2e-7, ru: .infinity, xl: 1, xu: 1),
    ]

    @Test(arguments: fixed)
    func onAFixedColumnTheEnginesGiveOneAnswer(_ item: RowAgainstABoundModels.Case) async throws {
        let answers = try await RowAgainstABoundModels.answers(item)
        let first = answers[0].status.hasSolution
        for answer in answers.dropFirst() {
            #expect(answer.status.hasSolution == first, "\(answers[0].engine): \(answers[0].status); \(answer.engine): \(answer.status)")
        }
    }

    /// The column of the row also stands in another row, which can follow the row's value
    /// (eps = 5e-8): the seven solves do not give one answer. The three solves through the
    /// whole presolve answer "optimal" and the three without presolve "infeasible". The
    /// branch and bound answered "infeasible" when this was written; it answers with a
    /// solution on both models now (seen 2026-12-22; on `merge(5e-8)` since PRE-22.5:
    /// "optimal", 2.50000005, with a violation of 5e-8). The reading of HiGHS for a column
    /// that is not fixed changed only the point (x1 = 1 before, 1 + eps since).
    ///
    /// The model with a third column in the equation: HiGHS 1.16.1 answers "optimal", with
    /// and without its presolve (x1 = 1 + eps, x3 = 0.95). The model of the review of step
    /// PRE-16.2: HiGHS answers "infeasible" with its presolve and "optimal" without.
    static let canFollow: [RowAgainstABoundModels.Neighbour] = [.thirdColumn(5e-8), .merge(5e-8)]

    @Test(arguments: canFollow)
    func whereTheColumnStandsInAnotherRowTheEnginesGiveOneAnswer(_ item: RowAgainstABoundModels.Neighbour) async throws {
        let answers = try await RowAgainstABoundModels.answers(item)
        let first = answers[0].status.hasSolution
        for answer in answers.dropFirst() {
            #expect(answer.status.hasSolution == first, "\(answers[0].engine): \(answers[0].status); \(answer.engine): \(answer.status)")
        }
    }
}
