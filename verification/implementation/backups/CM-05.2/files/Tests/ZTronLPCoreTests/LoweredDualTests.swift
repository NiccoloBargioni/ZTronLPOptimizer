// Duals of one-variable constraints that were lowered to bounds (findings A1-05, B1-07): when
// several of them imply the same active bound, the bound's multiplier is reported once.

import Testing
import ZTronLPCore

@Suite("Duals of lowered constraints")
struct LoweredDualTests {
    @Test func tiedConstraintsReportTheMultiplierOnce() throws {
        // A1-05: min x + y,  a: x ≥ 2,  b: 2x ≥ 4,  c: x + y ≥ 1.
        // Optimum (2, 0); row c is slack (dual 0); reduced costs (1, 1).
        let compiled = try LPModel<XY>().minimizing(XY.x + XY.y).subjectTo {
            (XY.x >= 2).named("a")
            (2 * XY.x >= 4).named("b")
            (XY.x + XY.y >= 1).named("c")
        }.compile()
        #expect(compiled.lp.xl == [2, 0] && compiled.lp.m == 1)
        let solution = Solution(
            analysis: SolveRecord(status: .optimal, objectiveValue: 2, primal: [2, 0], dual: [0], reducedCosts: [1, 1]),
            compiled: compiled)
        let ya = try #require(solution.dual(ofConstraintNamed: "a"))
        let yb = try #require(solution.dual(ofConstraintNamed: "b"))
        let yc = try #require(solution.dual(ofConstraintNamed: "c"))
        #expect(yc == 0)
        withKnownIssue("A1-05, B1-07: every tied lowered constraint claims the whole reduced cost") {
            // Stationarity in x, which lies strictly inside its domain [0, ∞): 1·y_a + 2·y_b + y_c = c_x.
            #expect(1 * ya + 2 * yb + yc == 1)
            #expect(ya == 1 && yb == 0)                 // the first by name takes it
        }
    }

    @Test func theOwnerIsTheFirstByNameOnEitherSide() throws {
        // Three constraints that all imply x ≥ 2, declared out of name order; min x, d = 1.
        let lower = try LPModel<XY>().minimizing(XY.x).subjectTo {
            (XY.x >= 2).named("zeta")
            (4 * XY.x >= 8).named("alpha")
            (0.5 * XY.x >= 1).named("mid")
        }.compile()
        #expect(lower.lp.xl == [2] && lower.lp.m == 0)
        let atLower = Solution(
            analysis: SolveRecord(status: .optimal, objectiveValue: 2, primal: [2], dual: [], reducedCosts: [1]),
            compiled: lower)
        let zeta = try #require(atLower.dual(ofConstraintNamed: "zeta"))
        let alpha = try #require(atLower.dual(ofConstraintNamed: "alpha"))
        let mid = try #require(atLower.dual(ofConstraintNamed: "mid"))

        // max x with x ≤ 3 written twice, once with a negative coefficient. The reported
        // reduced cost of x is 1 (model's own sense).
        let upper = try LPModel<XY>().maximizing(XY.x).subjectTo {
            (XY.x <= 3).named("u1")
            (-2 * XY.x >= -6).named("u2")
        }.compile()
        #expect(upper.lp.xu == [3] && upper.lp.m == 0)
        let atUpper = Solution(
            analysis: SolveRecord(status: .optimal, objectiveValue: 3, primal: [3], dual: [], reducedCosts: [1]),
            compiled: upper)
        let u1 = try #require(atUpper.dual(ofConstraintNamed: "u1"))
        let u2 = try #require(atUpper.dual(ofConstraintNamed: "u2"))

        withKnownIssue("A1-05, B1-07: tied lowered constraints, three-way and on the upper side") {
            #expect(zeta + 4 * alpha + 0.5 * mid == 1)
            #expect(alpha == 0.25 && zeta == 0 && mid == 0)
            #expect(u1 - 2 * u2 == 1)
            #expect(u1 == 1 && u2 == 0)
        }
    }

    @Test func constraintsThatAreNotTiedAreUnaffected() throws {
        // a: x ≥ 2 is the bound; b: 2x ≥ 3 (x ≥ 1.5) is not.
        let compiled = try LPModel<XY>().minimizing(XY.x).subjectTo {
            (XY.x >= 2).named("a")
            (2 * XY.x >= 3).named("b")
        }.compile()
        #expect(compiled.lp.xl == [2])
        let solution = Solution(
            analysis: SolveRecord(status: .optimal, objectiveValue: 2, primal: [2], dual: [], reducedCosts: [1]),
            compiled: compiled)
        #expect(solution.dual(ofConstraintNamed: "a") == 1)
        #expect(solution.dual(ofConstraintNamed: "b") == 0)
    }
}
