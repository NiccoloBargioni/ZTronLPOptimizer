import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

// Twin of `RowAgainstABoundEngineTests.everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude`
// (the session, 2026-12-24; specification v0.2 §13.17 item 86 (f)). That test asks every one of
// the seven solves for "optimal" at z = 1e12 to the bit. Until the engine's repair of 2026-12-24
// the three solves without presolve said "infeasible" on it; since then they say "optimal" at
// 999999999999.9994, five units in the last place below the bound: the pass on the moved sides
// ends on the vertex of the sides as moved, and the row `0.7·z ≥ 7e11` was moved by four units in
// the last place of 7e11. The older test is left as written and stays red for those three.
// What it holds that still must is here: every solve answers "optimal", at a point within the
// last places of the bound that the model's own numbers are known to.

@Suite struct RowAgainstABoundEngineTwinTests {
    @Test func everyEngineSolvesTheLargeModelThatIsFeasibleInIntentToItsLastPlaces() async throws {
        let item = RowAgainstABoundModels.Case.atLeast(0.7, 7e11, upper: 1e12)
        let answers = try await RowAgainstABoundModels.answers(item)
        #expect(answers.count == 7)
        var exact = 0
        for answer in answers {
            #expect(answer.status == .optimal, "\(answer.engine): \(answer.status)")
            let z = answer.primal?.first ?? .nan
            // Eight units in the last place of 1e12: twice what the side was moved by, over 0.7.
            #expect(abs(z - 1e12) <= 8 * 1e12.ulp, "\(answer.engine): z = \(z)")
            #expect(z <= 1e12, "\(answer.engine): z = \(z) is above its bound")
            // The row as given, in the arithmetic of doubles, is missed by no more than it was moved
            // by, four units in the last place of its side, and one for the rounding of the product.
            #expect(7e11 - 0.7 * z <= 5 * 7e11.ulp, "\(answer.engine): the row is missed by \(7e11 - 0.7 * z)")
            if z == 1e12 { exact += 1 }
        }
        // Measured on 2026-12-24: four of the seven are at the bound itself. The count is here so
        // that a change of it is seen; more is better.
        #expect(exact >= 4, "\(exact) of 7 at the bound itself")
    }
}
