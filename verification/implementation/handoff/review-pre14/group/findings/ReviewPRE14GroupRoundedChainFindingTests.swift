// Closing review of group PRE-14 (2026-12-14), finding 1. A bare failing test: red on
// purpose, nothing is repaired.
//
// The chain after a rounded multiple ("not closed" in the handoff note of the repair, item 3
// of the brief's known list: "no model was built"). This is the model.
//
//     row 0:   x +            y  ≤ 1.5
//     row 1:   x + (1 + 2⁻⁵²)·y  ≤ 1              (a rounded multiple of row 0: λ = 1, one residual of 2 units)
//     row 2:  2x +           2y  ≥ 2 + 2⁻¹⁹       (an exact multiple of row 0: λ = 2)
//     row 3:   x −            y  ≤ 1.9e10         (keeps the two columns from being duplicates, and is not
//                                                  redundant in the box: rule P8 stays out)
//     x, y free (and the same in the box [−1e10, 1e10]); cost 0
//
// The point x = 2³² + 1 + 2⁻²⁰, y = −2³² satisfies every row and bound exactly, and every
// number of the check is a double: row 0 is 1 + 2⁻²⁰, row 1 is 1, row 2 is 2 + 2⁻¹⁹, row 3
// is 2³³ + 1 + 2⁻²⁰ rounded, 8.6e9, below 1.9e10.
//
// Row 1 is merged into row 0 as a rounded multiple: its end 1 becomes row 0's upper end, not
// moved out, with the rounding number 0, although row 1 says x + y ≤ 1 − 2⁻⁵²·y and no more
// (2⁻⁵²·|y| is 2.2e-6 in the box and has no bound without it). Row 2 then meets that end
// with its lower end 1 + 2⁻²⁰: a gap of 9.5e-7 against 1e-7, `carried` is 0 (row 2 is exact,
// and the E of the first merge is "counted in this rule's verdict on the pair and nowhere
// else"), and the rule says infeasible. Rows 1 and 2 alone are left (E is infinite, or
// 2.2e-6 beyond the removal tolerance): the single pair is guarded, the chain is not.

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE14GroupRoundedChainFindingTests {
    static let point = [0x1p32 + 1 + 0x1p-20, -0x1p32]

    static func model(box: Double) -> CompiledLP {
        let inf = Double.infinity
        return denseLP(
            rows: [[1, 1], [1, (1.0).nextUp], [2, 2], [1, -1]], rl: [-inf, -inf, 2 + 0x1p-19, -inf], ru: [1.5, 1, inf, 1.9e10],
            c: [0, 0], xl: [-box, -box], xu: [box, box])
    }

    /// The premise, green: the point is in the model, exactly.
    static func thePointSatisfiesEveryRow(_ lp: CompiledLP) -> Bool {
        let (x, y) = (point[0], point[1])
        let violation = lp.maxViolation(at: point)
        return x + y == 1 + 0x1p-20 && x + (1.0).nextUp * y == 1 && 2 * x + 2 * y == 2 + 0x1p-19
            && violation.rows == 0 && violation.bounds == 0
    }

    @Test(arguments: [Double.infinity, 1e10])
    func theDefaultRulesDoNotCallAModelWithAPointInfeasible(box: Double) {
        let lp = Self.model(box: box)
        #expect(Self.thePointSatisfiesEveryRow(lp))
        let pre = Presolve.run(lp)
        if case .infeasible(let reason) = pre.outcome { Issue.record("box \(box): the presolve says infeasible: \(reason)") }
    }

    @Test(arguments: [Double.infinity, 1e10])
    func theRuleAloneDoesNotGiveAVerdictAcrossARoundedMultiple(box: Double) {
        let lp = Self.model(box: box)
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateRows]))
        let verdict = workspace.duplicateRows()
        #expect(verdict == nil, "box \(box): \(verdict ?? "")")
    }
}
