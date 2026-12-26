// Twin of `CrossedBoundsEngineNoteTests.theAnswersOnTheModelsRunOnHiGHS` (written by the session
// on 2026-12-24). That test holds the answers of the simplex as they were measured on
// 2026-12-14 and is left as it was written; it is red on four models since the engine repair of
// 2026-12-24 (`SimplexEngine+RowSides.swift`, `verification/lean/SideRounding.lean`,
// specification v0.2 §13.17 item 86): an "infeasible" whose proof does not hold beyond the last
// places of the rows is decided once more on the sides moved out by that much, so the solve
// without presolve has an answer on them now, as the solve with presolve had before.
//
// What HiGHS 1.16.1 answers on the four (with its presolve, without it) is in the list of that
// test: optimal both ways on `0.1·z = 1e8, 0.7·z = 7e8`; infeasible both ways on
// `z = 1e12, z = 1e12 + one unit` and on `0.7·z = 7e11, 0.1·z = 1e11`; optimal, infeasible on
// `0.1·z = 1e11, 0.7·z = 7e11`. Where the package and HiGHS differ is told to the owner in
// item 86 (h); this test only holds today's answers, so that a change that moves them is seen.

import Testing
import ZTronLPCore
import ZTronLPSimplex

@Suite struct CrossedBoundsEngineNoteTwinTests {
    /// The models whose answer without presolve moved on 2026-12-24, from none to one.
    static let moved: Set<String> = [
        "0.1·z = 1e8, 0.7·z = 7e8", "z = 1e12, z = 1e12 + one unit", "0.1·z = 1e11, 0.7·z = 7e11",
        "0.7·z = 7e11, 0.1·z = 1e11",
    ]

    @Test(arguments: [Simplex.Method.dual, .primal])
    func theAnswersOfTodayOnTheModelsRunOnHiGHS(_ method: Simplex.Method) async throws {
        var seen = 0
        for model in CrossedBoundsEngineNoteTests.measured {
            let with = try await Simplex(method, presolve: true).solve(model.lp)
            let without = try await Simplex(method, presolve: false).solve(model.lp)
            let moved = Self.moved.contains(model.name)
            if moved { seen += 1 }
            #expect(with.status.hasSolution == model.withPresolve, "\(model.name), with presolve: \(with.status) (HiGHS: \(model.highs))")
            #expect(
                without.status.hasSolution == (moved ? true : model.without),
                "\(model.name), without presolve: \(without.status) (HiGHS: \(model.highs))")
            // With and without presolve the four give one answer now.
            if moved { #expect(with.status.hasSolution == without.status.hasSolution, "\(model.name)") }
        }
        #expect(seen == Self.moved.count, "\(seen) of the \(Self.moved.count) models were found by name")
    }
}
