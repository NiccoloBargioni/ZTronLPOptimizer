// What the simplex answers on the models run on HiGHS 1.16.1 for the rule on bounds that
// cross (2026-12-14; `ZTronLPCoreTests.CrossedBoundsRuleTests` has the rule and
// `verification/implementation/handoff/redgreen-crossed-bounds/README.md` the table), with
// and without presolve. Measured by the session after the rule was built. The note suite is
// green: it pins the answers as they are. The finding suite fails on purpose: answers of
// the engine without presolve that HiGHS does not give, the same before the rule was built
// (`handoff/redgreen-crossed-bounds/probe-old-rule.log`). Nothing of it is repaired.

import Testing
import ZTronLPCore
import ZTronLPSimplex

/// Rows `coefficient·z = bound` on one column z ≥ 0, cost 1.
private func rows(_ rows: [(Double, Double)]) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: 1, rows.enumerated().map { ($0.offset, 0, $0.element.0) }),
        c: [1], xl: [0], xu: [Double.infinity], rl: rows.map(\.1), ru: rows.map(\.1))
}

/// `coefficient·z ≥ asked` with 0 ≤ z ≤ upper, beside a second column w ≥ 0 and `z + w ≥ 0`.
private func against(_ coefficient: Double, _ asked: Double, upper: Double) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, coefficient), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
        xl: [0, 0], xu: [upper, Double.infinity], rl: [asked, 0], ru: [Double.infinity, Double.infinity])
}

@Suite struct CrossedBoundsEngineNoteTests {
    /// The model, whether the simplex has a solution with presolve and without it, and what
    /// HiGHS answers (with its presolve, without it). Both methods answer alike.
    static let measured: [(name: String, lp: CompiledLP, withPresolve: Bool, without: Bool, highs: String)] = [
        ("z = 1e8, z = 1e8 + 1", rows([(1, 1e8), (1, 1e8 + 1)]), false, false, "infeasible, infeasible"),
        ("z = 1, z = 1 + 5e-8", rows([(1, 1), (1, 1 + 5e-8)]), true, true, "optimal, optimal"),
        ("z = 1, z = 1 + 1.5e-7", rows([(1, 1), (1, 1.00000015)]), false, false, "infeasible, infeasible"),
        ("0.001·z = 1, 0.001·z = 1 + 2e-7", rows([(0.001, 1), (0.001, 1.0000002)]), false, false, "infeasible, infeasible"),
        ("3·z = 3, 7·z = 7 + 7e-8", rows([(3, 3), (7, 7.00000007)]), true, true, "optimal, optimal"),
        ("1e6·z ≥ 1e6 + 0.05, z ≤ 1", against(1e6, 1e6 + 0.05, upper: 1), true, true, "optimal, optimal"),
        ("0.7·z ≥ 7e8, z ≤ 1e9", against(0.7, 7e8, upper: 1e9), true, true, "optimal, optimal"),
        ("z ≥ 1 + 5e-8, z ≤ 1", against(1, 1 + 5e-8, upper: 1), true, true, "optimal, optimal"),
        ("z ≥ 1 + 1.5e-7, z ≤ 1", against(1, 1.00000015, upper: 1), false, false, "infeasible, infeasible"),
        // Where the two runs of the simplex differ from one another or from HiGHS: the
        // answers as they are. `CrossedBoundsEngineFindingTests` holds the ones HiGHS does
        // not give.
        ("1e6·z = 1e6, 1e6·z = 1e6 + 0.05", rows([(1e6, 1e6), (1e6, 1e6 + 0.05)]), true, true, "infeasible, infeasible"),
        ("0.001·z = 1, 0.001·z = 1 + 5e-8", rows([(0.001, 1), (0.001, 1.00000005)]), true, false, "optimal, optimal"),
        ("0.1·z = 1e8, 0.7·z = 7e8", rows([(0.1, 1e8), (0.7, 7e8)]), true, false, "optimal, optimal"),
        ("z = 1e12, z = 1e12 + one unit", rows([(1, 1e12), (1, 1e12 + 0.0001220703125)]), true, false, "infeasible, infeasible"),
        ("0.1·z = 1e11, 0.7·z = 7e11", rows([(0.1, 1e11), (0.7, 7e11)]), true, false, "optimal, infeasible"),
        ("0.7·z = 7e11, 0.1·z = 1e11", rows([(0.7, 7e11), (0.1, 1e11)]), true, false, "infeasible, infeasible"),
    ]

    @Test(arguments: [Simplex.Method.dual, .primal])
    func theAnswersOnTheModelsRunOnHiGHS(_ method: Simplex.Method) async throws {
        for model in Self.measured {
            let with = try await Simplex(method, presolve: true).solve(model.lp)
            let without = try await Simplex(method, presolve: false).solve(model.lp)
            #expect(with.status.hasSolution == model.withPresolve, "\(model.name), with presolve: \(with.status) (HiGHS: \(model.highs))")
            #expect(without.status.hasSolution == model.without, "\(model.name), without presolve: \(without.status) (HiGHS: \(model.highs))")
        }
    }

    /// The three models the rule was built for: until 2026-12-14 the simplex answered
    /// "optimal" on them with presolve and "infeasible" without it. Now both say
    /// "infeasible", as HiGHS does.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func withAndWithoutPresolveTheAnswerIsNowTheSame(_ method: Simplex.Method) async throws {
        for lp in [rows([(1, 1e8), (1, 1e8 + 1)]), rows([(1, 1), (1, 1.00000015)]), against(1, 1.00000015, upper: 1)] {
            for presolve in [true, false] {
                let analysis = try await Simplex(method, presolve: presolve).solve(lp)
                #expect(analysis.status == .infeasible, "presolve \(presolve): \(analysis.status)")
            }
        }
    }
}

/// Answers of the simplex that HiGHS 1.16.1 does not give, as tests that fail on purpose
/// (found 2026-12-14 by the session, by running the models of the rule on bounds that cross
/// through the engines; the same answers before that rule was built).
@Suite struct CrossedBoundsEngineFindingTests {
    /// `1e6·z = 1e6` and `1e6·z = 1e6 + 0.05` have no point: any z misses one of the rows by
    /// at least 0.025. HiGHS: "infeasible", with and without its presolve. The presolve
    /// here says "infeasible" too (`CrossedBoundsRuleTests.rowsAreJudgedInTheirOwnUnits`);
    /// the simplex then solves again without presolve, and without presolve it answers
    /// "optimal".
    @Test(arguments: [Simplex.Method.dual, .primal])
    func twoRowsWithALargeCoefficientThatContradictAreNotCalledOptimal(_ method: Simplex.Method) async throws {
        let lp = rows([(1e6, 1e6), (1e6, 1e6 + 0.05)])
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(!analysis.status.hasSolution, "presolve \(presolve): \(analysis.status)")
        }
    }

    /// `0.1·z = 1e8` and `0.7·z = 7e8` hold at z = 1e9 in intent; in doubles the two
    /// quotients differ by one unit in the last place, and at z = 1e9 the second row is
    /// missed by 4.4e-8. `0.001·z = 1` and `0.001·z = 1 + 5e-8` are missed by 5e-8 at
    /// z = 1000. HiGHS: "optimal" on both, with and without its presolve. With presolve the
    /// simplex answers "optimal"; without it, "infeasible".
    @Test(arguments: [Simplex.Method.dual, .primal])
    func withoutPresolveARowMissedByLessThanTheToleranceIsNotCalledInfeasible(_ method: Simplex.Method) async throws {
        for (name, lp) in [
            ("0.1·z = 1e8, 0.7·z = 7e8", rows([(0.1, 1e8), (0.7, 7e8)])),
            ("0.001·z = 1, 0.001·z = 1 + 5e-8", rows([(0.001, 1), (0.001, 1.00000005)])),
        ] {
            let analysis = try await Simplex(method, presolve: false).solve(lp)
            #expect(analysis.status.hasSolution, "\(name): \(analysis.status)")
        }
    }
}
