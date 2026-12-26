// A point is a vector of finite doubles. Written by the session on 2026-12-13, before the
// repair of finding F1 of the step review of PRE-11.3 (the owner: "Yes, repair the overflow
// case, then PRE-12"), as defect tests: red on the code before the repair
// (verification/implementation/handoff/redgreen-pre11/overflow/red.log), unchanged by it.
//
// Presolve's postsolve computes the value of a column it removed by a division by the
// column's entry (rule P5, a slack; rule P6, a free column singleton). Beside a tiny entry
// the quotient is not a double: in `x + 1e-300·t = 1e9` the value of t at x = 0 is 1e309.
// The engines returned that point, and an objective computed at it, with the status
// "optimal". The reviewer's tests of the same finding are
// `ReviewPRE11GroupSimplexFindingTests.anOptimalAnswerThroughAFreeSingletonHasAFinitePoint`
// and, for the presolve alone, `PresolveReviewFindingTests.aFreeSingletonValueThatOverflowsIsNotReturnedAsAPoint`.

import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

enum PresolvePointFiniteModels {
    static let inf = Double.infinity

    static func oneRow(c: [Double], xl: [Double], xu: [Double]) -> CompiledLP {
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1e-300)])
        return CompiledLP(a: a, c: c, xl: xl, xu: xu, rl: [1e9], ru: [1e9])
    }

    /// Three models on the row `x + 1e-300·t = 1e9`. In each the second column is removed by
    /// the default presolve and gets its value back as (1e9 − x)/1e-300.
    ///
    /// - "a free singleton with a cost": `min x + 1e-300·t`, x ≥ 0, t free. The objective is
    ///   1e9 at every feasible point; x = 1e9, t = 0 is one.
    /// - "a free column without cost": `min x`, x in [0, 1], t free. Every feasible point has
    ///   t ≥ (1e9 − 1)/1e-300, which is beyond every double: the problem has no feasible
    ///   point in doubles.
    /// - "a slack": `min x`, x ≥ 0, s ≥ 0 without cost. x = 0 needs s = 1e309; x = 1e9, s = 0
    ///   is feasible with the objective 1e9, and the optimum in exact arithmetic is 0.
    static let all: [(name: String, lp: CompiledLP)] = [
        ("a free singleton with a cost", oneRow(c: [1, 1e-300], xl: [0, -inf], xu: [inf, inf])),
        ("a free column without cost", oneRow(c: [1, 0], xl: [0, -inf], xu: [1, inf])),
        ("a slack", oneRow(c: [1, 0], xl: [0, 0], xu: [inf, inf])),
    ]
}

@Suite struct PresolvePointFiniteEngineTests {
    /// What should hold: whatever the status, a point the simplex returns has only finite
    /// coordinates, and so has an objective it returns.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func noAnswerCarriesAPointThatIsNotFinite(_ method: Simplex.Method) async throws {
        for (name, lp) in PresolvePointFiniteModels.all {
            let answer = try await Simplex(method).solve(lp)
            if let point = answer.primal {
                #expect(point.allSatisfy { $0.isFinite }, "\(name): \(answer.status) with the point \(point)")
            }
            if let objective = answer.objectiveValue {
                #expect(objective.isFinite, "\(name): \(answer.status) with the objective \(objective)")
            }
        }
    }

    /// What should hold: with the default presolve the status is the one of the run without
    /// presolve, wherever the run with presolve would return a point that is not finite.
    /// (Before the repair: "optimal" with presolve on each of the three models.)
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theAnswerIsTheOneOfTheRunWithoutPresolve(_ method: Simplex.Method) async throws {
        for (name, lp) in PresolvePointFiniteModels.all {
            let with = try await Simplex(method).solve(lp)
            let without = try await Simplex(method, presolve: false).solve(lp)
            #expect(with.status == without.status, "\(name): \(with.status) with presolve, \(without.status) without")
        }
    }
}
