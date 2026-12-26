// Findings and notes met while step PRE-16.6 (rule P8 among the default rules) was rehearsed
// in a scratch copy, 2026-12-14, written by the session. The finding suite failed on
// purpose until the repair of the same day (the owner's word: "we make the same pick" as
// HiGHS; `ZTronLPCoreTests.CrossedBoundsRuleTests` has the rule) and is green since; the
// note suite was green before the step and is what the step, applied without the repair,
// would have turned red.

import Testing
import ZTronLPCore
import ZTronLPSimplex

private func rowsThatContradict(columns n: Int, _ big: Double, _ delta: Double) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for j in 0..<n { entries.append((0, j, 1)); entries.append((1, j, 1)) }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: 2, cols: n, entries), c: [Double](repeating: 1, count: n),
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: Double.infinity, count: n),
        rl: [big, big + delta], ru: [big, big + delta])
}

/// `z = B` and `z = B + δ` on one column z ≥ 0 has no point. As the finding was met, the
/// presolve read the two singleton rows as bounds that cross by rounding and fixed z at the
/// midpoint (v0.1's rule, `PRE166NoteTests` of the core tests); the simplex answered
/// "optimal" with a point that missed each row by δ/2. Since the repair the presolve
/// answers "infeasible". Older than group PRE-16 and independent of it; met because rule
/// P8 makes this model of `x + y = B`, `x + y = B + δ`, which the engines answer
/// "infeasible" today. The stance of `InfeasibleModelTests` (findings A3-01, B3-01) is that
/// such a model is never called optimal.
@Suite struct PRE166SimplexFindingTests {
    @Test(arguments: [Simplex.Method.dual, .primal])
    func twoRowsThatContradictOnOneColumnAreNotCalledOptimal(_ method: Simplex.Method) async throws {
        for (big, delta) in [(1e8, 1.0), (1e6, 1e-2)] {
            let analysis = try await Simplex(method).solve(rowsThatContradict(columns: 1, big, delta))
            #expect(!analysis.status.hasSolution, "z = \(big), z = \(big) + \(delta): \(analysis.status)")
        }
    }
}

/// What the simplex answers today on the two-column models, kept green: "infeasible", by both
/// methods, with presolve on and off. With rule P8 among the default rules (step PRE-16.6 as
/// rehearsed) the answer with presolve becomes "optimal": this test is then red.
@Suite struct PRE166SimplexNoteTests {
    @Test(arguments: [Simplex.Method.dual, .primal])
    func twoRowsThatContradictOnTwoColumnsAreCalledInfeasible(_ method: Simplex.Method) async throws {
        for (big, delta) in [(1e8, 1.0), (1e6, 1e-2)] {
            for presolve in [true, false] {
                let analysis = try await Simplex(method, presolve: presolve).solve(rowsThatContradict(columns: 2, big, delta))
                #expect(analysis.status == .infeasible, "x + y = \(big), x + y = \(big) + \(delta), presolve \(presolve): \(analysis.status)")
            }
        }
    }
}
