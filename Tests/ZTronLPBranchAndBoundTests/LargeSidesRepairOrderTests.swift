// Two measurements of 2026-12-24 on the repair of rule M1 behind large sides (specification v0.2
// §13.17 item 92), as tests that stay: which ends of a continuous column an engine is given must
// not depend on the order of the columns, and an end that is handed on moved out must not be
// where the search stops when another row holds the column more exactly.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct LargeSidesRepairOrderTests {
    /// Seed 1305 of the family of the large-sides review (`LargeSidesRepairSearchTests`), as its
    /// generator has it and with its columns in two other orders. In `3000·x4 − 0.0001·x2 =
    /// −12000.0004` the column x2 has one value left, 4, and the optimum is 4.25 at (0, 1, 4, 1.5,
    /// −4). Rule M1 visits the entries of a row in the order of the columns. On a build that handed
    /// the end of x2 on only where the column of 3000 could still move, the two other orders, in
    /// which that column has its one value first, answered 4.0733 at x2 = 3.98667, where the row is
    /// missed by 1.3e-6: an engine reads the row in its own scale whether or not the column of 3000
    /// can move.
    @Test(arguments: [[0, 1, 2, 3, 4], [0, 1, 4, 3, 2], [4, 0, 1, 2, 3]])
    func seed1305IsAnsweredInEveryOrderOfItsColumns(_ order: [Int]) async throws {
        let inf = Double.infinity
        let c = [1.0, 0, -0.5, -2.5, -2.5]
        let xl = [0.0, 0, 0, 1, -3.9999999999999996]
        let xu = [6.0, 3, 4, 3, -3.9989999999999997]
        let rows: [[Double]] = [
            [0, 0.5, 0.5, -4, 0], [4, 0.3, 0, -0.3, -2], [0, 0, -0.0001, 0, 3000], [1, -3, 1, 7, 0], [0, 0.3, -0.5, 4, 0],
        ]
        let lp = denseMIP(
            c: order.map { c[$0] }, rows: rows.map { row in order.map { row[$0] } }, rl: [-inf, -inf, -12000.0004, -inf, 4.3],
            ru: [-3.5, 21.1, -12000.0004, 15, 4.3], xl: order.map { xl[$0] }, xu: order.map { xu[$0] },
            integer: order.enumerated().filter { $0.element < 2 }.map { $0.offset })
        for method in [Simplex.Method.dual, .primal] {
            let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
            let value = answer.objectiveValue ?? .nan
            #expect(answer.status == .optimal && abs(value - 4.25) <= 1e-6, "\(order), \(method): \(answer.status) \(value)")
            #expect(answer.warnings.isEmpty, "\(order), \(method): \(answer.warnings)")
        }
    }

    /// Seed 20 032 of the PRE-22 review's mixed models. With x0, x1, x2 at their one value, row 0
    /// (−287896·x0 − 20417·x2 + 0.653·x3 = −863688.88) and row 3 (−499695·x1 − 2025·x3 =
    /// −1000876.75) both hold x3 at 0.734390989. Row 0 gives the end to 1.6e-9 and does not show it
    /// to an engine; row 3 gives it to 1e-12. With the end of row 0 handed on, moved out, the search
    /// without rules P2 to P4 stopped on it: row 3 missed by 3.0e-6, more than the rule for
    /// incumbents allows there (2.3e-6), and the answer "feasible" with two warnings for "optimal".
    /// The end is taken back where row 3 is read (`takeBackEnds`).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anEndThatAnotherRowHoldsMoreExactlyIsNotWhereTheSearchStops(_ method: Simplex.Method) async throws {
        let (lp, _) = PRE21ReviewModels.model(seed: 20_032, mixed: true, minimumCoefficient: 0.0)
        let m2: Presolve.Options.Rules = [.redundantRows, .forcingRows, .dominatedColumns]
        let tolerance = Simplex(method).searchTolerances.primalFeasibility
        let held = (1_000_876.7525584057 - 2 * 499_694.7614948606) / 2025.11957644646
        for rules in [Presolve.Options.Rules.all, Presolve.Options.Rules.all.subtracting(m2)] {
            let pre = Presolve.run(lp, tolerances: Simplex(method).searchTolerances, mode: .boundsOnly, options: .init(rules: rules))
            let beyond = pre.reduced.xu[3] - held
            #expect(beyond >= 0, "nothing is cut off: \(pre.reduced.xu[3])")
            #expect(beyond <= tolerance / 2025 || beyond > 1e-3, "an end \(beyond) beyond where row 3 has x3")
            let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true, presolveRules: rules).solve(lp)
            let miss = answer.violation.map { Swift.max($0.rows, $0.bounds) } ?? .infinity
            #expect(answer.status == .optimal && miss <= tolerance, "\(answer.status), miss \(miss), \(answer.warnings)")
            #expect(abs((answer.objectiveValue ?? .nan) + 0.187107491653) <= 1e-8, "\(answer.objectiveValue ?? .nan)")
        }
    }
}

/// A finding that the repair of rule M1 behind large sides left open (2026-12-24, specification
/// v0.2 §13.17 item 92). A bare failing test: it stays red until the finding is repaired.
@Suite struct LargeSidesRepairSearchFindingTests {
    /// Low. Seed 20 206 of the PRE-22 review's mixed models. Row 3 (0.00133·x2 − 144.28·x4 +
    /// 0.00213·x5 = 172028.56) gives x2 its upper end with x4 and x5 at their one value, known to
    /// 4e-7, and does not show it to an engine; the end is handed on moved out, P2 frees the row,
    /// and the engine stops x2 on the end. Row 0 has x2 behind 353 and a column that is free below
    /// behind 0.007: 4e-7 of x2 is 0.02 of that column and 0.0118 of the objective. The default
    /// search answers 3997.8528; the search without rules P2 to P4 has 3997.8646 and HiGHS 1.16.1
    /// with its presolve 3997.86477 (without it 3996.74713: the model is of that kind). The point
    /// is within every tolerance (row 3 by 5.5e-10); what is asked here is the model's own value to
    /// 1e-6 of it, which the search had before the repair.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theDefaultSearchHasTheValueOfSeed20206(_ method: Simplex.Method) async throws {
        let (lp, _) = PRE21ReviewModels.model(seed: 20_206, mixed: true, minimumCoefficient: 0.0)
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        let value = answer.objectiveValue ?? .nan
        #expect(answer.status == .optimal && abs(value - 3997.8647) <= 1e-6 * 3997.8647, "\(answer.status) \(value)")
    }

    /// Medium (the session's grade), found on 2026-12-24 in the whole search target after the
    /// repair went into the checkout. Model 66 of the DEF-04 review's family lpbig: a pure LP, five
    /// of its seven rows equations, sides of 7.8e7 whose terms cancel
    /// (`PresolveGrowthRepairFindingSearchTests.aRowThatACancelledSideIsLeftOfIsNotProofThatThereIsNoPoint`,
    /// which pins the objective and is red again since this repair). Before the repair rule M1
    /// wrote the ends of x0, x1 and x4 as it computed them, a box 0.0085 wide around x0, and the
    /// root LP ended inside it: −170347.32496, at a point that misses no row by more than 3.0e-6
    /// and that the rule for incumbents admits. Since the repair those ends of x0 and x1 do not
    /// reach the engine (the bounds-only presolve leaves the model's bounds; whether they are held
    /// or taken back was not traced), and the engine, which holds a row within its tolerance
    /// relative to the size of the row's terms, stops x0 0.166 further out: −170350.11407, at a
    /// point that misses row 0 by 1.5e-3 and that only the checker's rule admits. The search says
    /// `.optimal` with no defense and no warning; the LP solve alone answers the same point and
    /// warns of the row. HiGHS 1.16.1 calls the model infeasible, with its presolve and without.
    /// What is asked here: the point of the default search is one that the rule for incumbents
    /// admits, as before the repair.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theDefaultSearchKeepsModel66WithinTheRuleForIncumbents(_ method: Simplex.Method) async throws {
        let rows: [[Double]] = [ [0.0087851, 0.197, -39906, 0, 0], [83.902, 0, 0, 0, 0], [0.065751, 83.47899999999998, -521.02, 0.066696, -0.024889], [1.6166, -880.29, 4216.599999999999, 0, -0.11022000000000001], [0, 0, 39643, 0, 0], [0, 0, 0.0071549, -187.83, 2.6548], [0.011867, -3689.2, 0.0003795, -0.6725300000000001, -764.3], ]
        let sides: [Double] = [ -77744538.6397201, 3752120.550028789, -999119.745524688, 8179608.868271468, 77232694.7793, 310.10555814999, -651391.2381125323, ]
        let upper: [Double] = [ -77744538.6397201, Double.infinity, -999119.745524688, 8179608.868271468, 77232694.7793, Double.infinity, -651391.2381125323, ]
        let costs: [Double] = [-3.018, 3.62, 1.758, 4.192, -4.522]
        let xu: [Double] = [94001.28, 153.75707, 1948.2051000000001, 0.5479988, 150.33033]
        let entries = rows.enumerated().flatMap { i, row in
            row.enumerated().filter { $0.element != 0 }.map { (row: i, col: $0.offset, value: $0.element) }
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: costs.count, entries), c: costs, c0: 0, sense: .minimize,
            xl: [Double](repeating: 0, count: costs.count), xu: xu, rl: sides, ru: upper, integerColumns: [])
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        let point = try #require(answer.primal)
        #expect(
            IncumbentRule.admits(point, on: lp, feasibility: 1e-7),
            "\(answer.status) \(String(describing: answer.objectiveValue))")
    }
}
