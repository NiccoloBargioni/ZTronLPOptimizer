// Review of the whole group MPR-02, the first question of its brief: does the cancellation in
// rule P6's cost update, which the review of step MPR-02.4 found behind a wrong `.reduce`
// answer, give a wrong optimum on a plain linear program in the default path? It does. This
// file holds that finding as a bare failing test; nothing here is repaired.
// Target: ZTronLPSimplexTests.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

/// CRITICAL (the default path of a linear program, a wrong optimum without a warning).
///
/// The model: `min big·z + c1·x1 + c2·x2`, `z + x1 + x2 = 1`, `x1 + x2 ≤ 1`, z free, x1 and
/// x2 in [0, 1], `c2 < c1`. Its optimum is `c2` at (0, 0, 1): z = 1 − x1 − x2 costs `big`
/// times what the two leave, so they fill the row, and x2 is the cheaper one.
///
/// Rule P6 (free column singletons, `PresolveRules+FreeColumnSingletons.swift`, the cost
/// update `c_k ← fl(c_k − q·a_ik)` with `q = fl(c_z / a_iz) = big`) removes z and writes
/// `fl(c1 − big)` and `fl(c2 − big)`. Where `c1 − c2` is below the unit in the last place of
/// `big` (1/64 at 1e14, 1.2e-4 at 1e12, 1.9e-6 at 1e10) the two become one double: the
/// presolved problem has a tie where the model has none, the presolve ends `.solved` with
/// x1 = 1, and `Simplex` answers `.optimal` at (0, 1, 0) with the objective `c1`, no warning.
/// Nothing catches it: the answer is checked on the presolved problem, and on the model the
/// reduced costs come out 0 in doubles (y = [1e14, −99999999999999.7] at 1e14), far inside the
/// relative dual rule (1e-7·(|c_j| + Σ|a_ij·y_i|) ≈ 2e7).
///
/// Measured (debug, 2026-12-22), default `Simplex(.dual)` and `Simplex(.primal)` alike, and
/// `InteriorPoint()` too (not linked into this target):
///
/// | big  | c2       | default answers | `presolve: false` | off by |
/// |------|----------|-----------------|-------------------|--------|
/// | 1e14 | 0.29     | 0.30            | 0.29              | 1e-2   |
/// | 1e13 | 0.2995   | 0.30            | 0.2995            | 5e-4   |
/// | 1e12 | 0.29995  | 0.30            | 0.29995           | 5e-5   |
/// | 1e11 | 0.29999  | 0.30            | 0.29999           | 1e-5   |
/// | 1e10 | 0.299999 | 0.30            | 0.299999          | 1e-6   |
///
/// With the costs apart by more than that unit (0.30 and 0.29 at 1e12, 1e10, 1e8) the default
/// path is right. HiGHS 1.16.1 answers `c2` on the linear programs at 1e14, 1e13, 1e12 and
/// 1e10, presolve on and off (its presolve reduces to empty too; its reduced cost of x2 shows
/// the same cancelled number, −0.006875 at 1e14, and its tie goes the right way). Its
/// mixed-integer presolve makes this very mistake at 1e14 and at 1e10 (primal bound 0.296875
/// with x1 = 1, objective 0.3), so the `.reduce` finding of step 4 is the reference solver's
/// behaviour; the linear one is not.
///
/// Smallest repair, for the owner to choose: let P6 refuse a column whose update loses the
/// cost it is added to (`|q·a_ik|·ulp > some share of |c_k|`, the measured error, on any
/// entry of the row), or check the expanded answer's objective order on the model.
@Suite("Review MPR-02 (group): a wrong LP optimum in the default path")
struct ReviewMPR02LPFindingTests {
    static let inf = Double.infinity

    static func twin(big: Double, c1: Double = 0.30, c2: Double) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, [(0, 0, 1), (0, 1, 1), (0, 2, 1), (1, 1, 1), (1, 2, 1)]),
            c: [big, c1, c2], xl: [-inf, 0, 0], xu: [inf, 1, 1], rl: [1, -inf], ru: [1, 1])
    }

    static let cases: [(big: Double, c2: Double)] = [
        (1e14, 0.29), (1e13, 0.2995), (1e12, 0.29995), (1e11, 0.29999), (1e10, 0.299999),
    ]

    /// Fails on all five scales with both strategies (10 issues): the default solve answers
    /// 0.30 where the optimum, and the same strategy without its presolve, is `c2`.
    @Test func theDefaultSolveAnswersTheOptimumOfAFreeSingletonWithALargeCost() async throws {
        for (big, c2) in Self.cases {
            let lp = Self.twin(big: big, c2: c2)
            // The optimum by hand: (0, 0, 1) holds both rows exactly and costs c2.
            #expect(lp.maxViolation(at: [0, 0, 1]).rows == 0 && lp.objective(at: [0, 0, 1]) == c2)
            for (name, withPresolve, without) in [
                ("Simplex(.dual)", Simplex(.dual), Simplex(.dual, presolve: false)),
                ("Simplex(.primal)", Simplex(.primal), Simplex(.primal, presolve: false)),
            ] {
                let reference = try await without.solve(lp)
                #expect(
                    reference.status == .optimal && abs((reference.objectiveValue ?? .nan) - c2) <= 1e-9,
                    "\(name) without presolve, big \(big): \(reference.status), \(String(describing: reference.objectiveValue))")
                let answer = try await withPresolve.solve(lp)
                #expect(answer.status == .optimal, "\(name), big \(big): \(answer.status)")
                let objective = answer.objectiveValue ?? .nan
                #expect(
                    abs(objective - c2) <= 1e-9,
                    "\(name), big \(big): the default solve answers \(answer.status) \(objective) at \(String(describing: answer.primal)) with the warnings \(answer.warnings); the optimum is \(c2) at (0, 0, 1), off by \(objective - c2)")
            }
        }
    }
}
