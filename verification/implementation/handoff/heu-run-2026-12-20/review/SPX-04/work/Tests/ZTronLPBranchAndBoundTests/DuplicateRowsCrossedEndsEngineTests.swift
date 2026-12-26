// The models of rule P7's crossed ends (`DuplicateRowsCrossedEndsTests` in the Core tests)
// through all seven solves: both simplex methods and the interior point, each with and
// without presolve, and the branch and bound. They pin the answers the engines give with
// the default rules, so that the rule joining them (step PRE-14.6) changes none.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

enum DuplicateRowsCrossedEndsModels {
    struct Model: Sendable, CustomStringConvertible {
        var name: String
        var rows: [[Double]]
        var rl: [Double]
        var ru: [Double]
        var c: [Double]
        var xl: [Double]
        var xu: [Double]
        /// What HiGHS 1.16.1 answers without its presolve, and with it.
        var answer: String
        var description: String { name }
    }

    static let inf = Double.infinity

    static let gapUnderAFarEnd = Model(
        name: "-1e6 <= x+y <= 0, x+y >= 0.09", rows: [[1, 1], [1, 1]], rl: [-1e6, 0.09], ru: [0, inf], c: [1, 1],
        xl: [-1, -1], xu: [1, 1], answer: "infeasible")
    static let ratio1000 = Model(
        name: "x+y <= 0, 1000x+1000y >= 9e-5", rows: [[1, 1], [1000, 1000]], rl: [-inf, 9e-5], ru: [0, inf], c: [1, 1],
        xl: [-1, -1], xu: [1, 1], answer: "optimal")
    static let ratio1000Swapped = Model(
        name: "1000x+1000y >= 9e-5, x+y <= 0", rows: [[1000, 1000], [1, 1]], rl: [9e-5, -inf], ru: [inf, 0], c: [1, 1],
        xl: [-1, -1], xu: [1, 1], answer: "optimal")
    static let equalScaleBeyond = Model(
        name: "x+y <= 0, x+y >= 1.5e-7", rows: [[1, 1], [1, 1]], rl: [-inf, 1.5e-7], ru: [0, inf], c: [1, 1],
        xl: [-1, -1], xu: [1, 1], answer: "infeasible")
    static let equalScaleWithin = Model(
        name: "x+y <= 0, x+y >= 5e-8", rows: [[1, 1], [1, 1]], rl: [-inf, 5e-8], ru: [0, inf], c: [1, 1],
        xl: [-1, -1], xu: [1, 1], answer: "optimal")
    static let chain = Model(
        name: "the chain of the review of PRE-14.5", rows: [[1e6, 1e6], [1, 1 - 5e-11], [2e6, 2e6]],
        rl: [-1, -inf, 1.000002], ru: [1, 5e-7, inf], c: [0, 0], xl: [-1, 0], xu: [1, 1], answer: "optimal")
    static let softEnd = Model(
        name: "an end from a near multiple read by another rule", rows: [[1e6, 1e6], [1, 1 - 5e-11]],
        rl: [-inf, -inf], ru: [10, 5e-7], c: [0, 0], xl: [5.0003e-7 - 0.9, 0.9], xu: [1, 1], answer: "optimal")

    /// Two equalities a gap of 9e-8 apart: rule P7 moves the second row's end onto the
    /// first's. HiGHS with its presolve answers x = 1, y = 0.
    static let movedEnd = Model(
        name: "x+y = 1, x+y = 1+9e-8", rows: [[1, 1], [1, 1]], rl: [1, 1 + 9e-8], ru: [1, 1 + 9e-8], c: [1, 1],
        xl: [0, 0], xu: [inf, inf], answer: "optimal")

    static let all = [gapUnderAFarEnd, ratio1000, ratio1000Swapped, equalScaleBeyond, equalScaleWithin, chain, softEnd, movedEnd]

    /// The model, or the model with an integer column and a continuous one in a row of
    /// their own (`z + w ≥ 1.5`, z integer in [0, 3]), for the branch and bound.
    static func lp(_ model: Model, integer: Bool) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in model.rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        let (m, n) = (model.rows.count, model.xl.count)
        guard integer else {
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: model.c, xl: model.xl, xu: model.xu,
                rl: model.rl, ru: model.ru)
        }
        entries.append((m, n, 1))
        entries.append((m, n + 1, 1))
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m + 1, cols: n + 2, entries), c: model.c + [1, 1], xl: model.xl + [0, 0],
            xu: model.xu + [3, inf], rl: model.rl + [1.5], ru: model.ru + [inf], integerColumns: [Int32(n)])
    }

    /// The six solves of the linear model, by name, as the word of their status.
    static func linearAnswers(_ model: Model) async throws -> [(solve: String, status: String, point: [Double]?)] {
        let lp = Self.lp(model, integer: false)
        var answers: [(solve: String, status: String, point: [Double]?)] = []
        for (name, method) in [("dual", Simplex.Method.dual), ("primal", Simplex.Method.primal)] {
            let on = try await Simplex(method).solve(lp)
            answers.append((name, "\(on.status)", on.primal))
            let off = try await Simplex(method, presolve: false).solve(lp)
            answers.append((name + ", no presolve", "\(off.status)", off.primal))
        }
        let interior = try await InteriorPoint().solve(lp)
        answers.append(("interior point", "\(interior.status)", interior.primal))
        let interiorOff = try await InteriorPoint(presolve: false).solve(lp)
        answers.append(("interior point, no presolve", "\(interiorOff.status)", interiorOff.primal))
        return answers
    }
}

@Suite struct DuplicateRowsCrossedEndsEngineTests {
    typealias Models = DuplicateRowsCrossedEndsModels

    /// Both simplex methods and the interior point, with and without presolve, give the
    /// answer HiGHS gives without its presolve.
    @Test(arguments: Models.all)
    func theSixLinearSolvesGiveOneAnswer(model: Models.Model) async throws {
        for answer in try await Models.linearAnswers(model) {
            #expect(answer.status == model.answer, "\(answer.solve): \(answer.status)")
        }
    }

    /// An optimal point is within the tolerance of every row (1e-6 allowed here). The pair
    /// with the larger row first is not among them: `DuplicateRowsCrossedEndsEngineFindingTests`.
    @Test(arguments: Models.all.filter { $0.answer == "optimal" && $0.name != Models.ratio1000Swapped.name })
    func anOptimalPointIsWithinTheToleranceOfEveryRow(model: Models.Model) async throws {
        let lp = Models.lp(model, integer: false)
        for answer in try await Models.linearAnswers(model) {
            guard let point = answer.point else { continue }
            #expect(lp.maxViolation(at: point).rows <= 1e-6, "\(answer.solve): \(point)")
        }
    }

    /// `x + y = 1` with `x + y = 1 + 9e-8`: every solve's point is within the feasibility
    /// tolerance of both rows. (With rule P7 among the default rules and the amount of a
    /// move written into the end's rounding number, the three solves with presolve came
    /// back at x + y = 1 − 9e-8, the second row missed by 1.8e-7:
    /// `DuplicateRowsMovedEndTests` in the Core tests.)
    @Test func aMovedEndComesBackWithinTheToleranceOfBothRows() async throws {
        let lp = Models.lp(Models.movedEnd, integer: false)
        for answer in try await Models.linearAnswers(Models.movedEnd) {
            #expect(answer.status == "optimal", "\(answer.solve): \(answer.status)")
            guard let point = answer.point else { continue }
            #expect(lp.maxViolation(at: point).rows <= 1e-7, "\(answer.solve): \(point)")
        }
    }

    /// The branch and bound on the model with an integer column beside it.
    @Test(arguments: Models.all.filter { $0.name != Models.chain.name })
    func theBranchAndBoundGivesTheSameAnswer(model: Models.Model) async throws {
        let search = try await BranchAndBound().solve(Models.lp(model, integer: true))
        #expect("\(search.status)" == model.answer, "\(search.status)")
    }
}

/// Found on 2026-12-14 while the models above were measured, kept as a bare failing test:
/// red on purpose, nothing here is repaired. With the default rules (rule P7 was not among
/// them then; it is since PRE-14.6, and the test is red as before) the branch and bound
/// ends the chain model with a numerical failure ("a node LP
/// solution is integral within the integrality tolerance, but its integral point violates
/// the problem as given"), where the six linear solves answer "optimal" and so does HiGHS.
///
/// The second test: `1000x + 1000y ≥ 9e-5` with `x + y ≤ 0`. The three solves with presolve
/// answer "optimal" at x + y = 0, where the first row is broken by 9e-5; the three without
/// answer at x + y = 9e-8. Rule P7 has no part in it (as repaired it leaves this pair
/// alone, and the test was red before the rule joined the default rules in PRE-14.6): it
/// is the consequence written down on 2026-12-14
/// for a row with one column read against a bound in the column's units, "another row of
/// the column loses at most |a| times the gap", here 1000 times 9e-8. HiGHS's presolve calls
/// this model infeasible, and HiGHS without its presolve answers at x + y = 9e-8.
@Suite struct DuplicateRowsCrossedEndsEngineFindingTests {
    @Test func withPresolveThePairWithTheLargerRowFirstComesBackWithinItsRows() async throws {
        let model = DuplicateRowsCrossedEndsModels.ratio1000Swapped
        let lp = DuplicateRowsCrossedEndsModels.lp(model, integer: false)
        for answer in try await DuplicateRowsCrossedEndsModels.linearAnswers(model) {
            guard let point = answer.point else { continue }
            #expect(lp.maxViolation(at: point).rows <= 1e-6, "\(answer.solve): \(point)")
        }
    }

    @Test func theBranchAndBoundAnswersTheChainModel() async throws {
        let model = DuplicateRowsCrossedEndsModels.chain
        let search = try await BranchAndBound().solve(DuplicateRowsCrossedEndsModels.lp(model, integer: true))
        #expect("\(search.status)" == model.answer, "\(search.status)")
    }
}
