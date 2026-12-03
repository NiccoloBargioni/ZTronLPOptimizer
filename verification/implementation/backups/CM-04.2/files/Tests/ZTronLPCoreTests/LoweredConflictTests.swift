// A one-variable constraint that contradicts the variable's bounds, or an earlier one-variable
// constraint, describes an infeasible model, not an invalid one: it stays a row and the solve
// reports the infeasibility (findings A1-04, B1-08).

import Testing
import ZTronLPCore

@Suite("Lowering: conflicting one-variable constraints")
struct LoweredConflictTests {
    private func isInfeasible(_ outcome: Presolve.Outcome) -> Bool {
        if case .infeasible = outcome { return true }
        return false
    }

    @Test func aConstraintThatContradictsTheDomainStaysARow() throws {
        // A1-04: x ≥ 0 by its domain, x ≤ −1 by a constraint.
        let model = LPModel<XY>().minimizing(XY.x + XY.y).subjectTo {
            (XY.x <= -1).named("neg")
            XY.x + XY.y >= 0
        }
        // The same bound written with a negative coefficient: −2x ≥ 2.
        let flipped = LPModel<XY>().minimizing(XY.x).subjectTo { -2 * XY.x >= 2 }
        withKnownIssue("A1-04: a one-variable constraint below the domain makes compile throw") {
            let compiled = try model.compile()
            let lp = compiled.lp
            #expect(lp.xl == [0, 0] && lp.xu == [inf, inf])
            #expect(lp.m == 2 && lp.rl == [0, -inf] && lp.ru == [inf, -1])
            #expect(lp.a[1, 0] == 1 && lp.a[1, 1] == 0)
            #expect(compiled.rowNamed == ["neg": 1] && compiled.lowered.isEmpty)
            #expect(isInfeasible(Presolve.run(lp).outcome))

            let other = try flipped.compile().lp
            #expect(other.xl == [0] && other.xu == [inf])
            #expect(other.m == 1 && other.a[0, 0] == -2 && other.rl == [2] && other.ru == [inf])
            #expect(isInfeasible(Presolve.run(other).outcome))
        }
    }

    @Test func theLaterOfTwoContradictoryConstraintsStaysARow() throws {
        // B1-08: x ≥ 3 and x ≤ 2, in both orders.
        let lowerFirst = LPModel<XY>().minimizing(XY.x).subjectTo {
            XY.x >= 3
            (XY.x <= 2).named("cap")
        }
        let upperFirst = LPModel<XY>().minimizing(XY.x).subjectTo {
            XY.x <= 2
            XY.x >= 3
        }
        withKnownIssue("B1-08: two contradictory one-variable constraints make compile throw") {
            let compiled = try lowerFirst.compile()
            #expect(compiled.lp.xl == [3] && compiled.lp.xu == [inf])
            #expect(compiled.lp.m == 1 && compiled.lp.rl == [-inf] && compiled.lp.ru == [2])
            #expect(compiled.rowNamed == ["cap": 0] && compiled.lowered.isEmpty)
            #expect(isInfeasible(Presolve.run(compiled.lp).outcome))

            let reverse = try upperFirst.compile().lp
            #expect(reverse.xl == [0] && reverse.xu == [2])
            #expect(reverse.m == 1 && reverse.rl == [3] && reverse.ru == [inf])
            #expect(isInfeasible(Presolve.run(reverse).outcome))
        }
    }

    @Test func aConstraintThatFixesAnIntegerAtAFractionStaysARow() throws {
        // B1-08: 2·i = 3 with i integer.
        let model = LPModel<Mixed>().minimizing(Mixed.count(0)).subjectTo { 2 * Mixed.count(0) == 3 }
        withKnownIssue("B1-08: an integer fixed at a fraction by a constraint makes compile throw") {
            let lp = try model.compile().lp
            #expect(lp.integerColumns == [0] && lp.xl == [0] && lp.xu == [inf])
            #expect(lp.m == 1 && lp.a[0, 0] == 2 && lp.rl == [3] && lp.ru == [3])
            #expect(isInfeasible(Presolve.run(lp, mode: .boundsOnly).outcome))
            #expect(isInfeasible(Presolve.run(lp).outcome))
        }
    }

    @Test func aCrossingAtRoundingLevelIsLeftToTheEngineTolerance() throws {
        // A1-04: x ≥ 1 + 1e-12 and x ≤ 1 cross by far less than the feasibility tolerance.
        let model = LPModel<XY>().minimizing(XY.x + XY.y).subjectTo {
            XY.x >= 1 + 1e-12
            XY.x <= 1
            XY.x + XY.y >= 0
        }
        withKnownIssue("A1-04: bounds crossed by rounding noise make compile throw") {
            let lp = try model.compile().lp
            #expect(lp.xl == [1 + 1e-12, 0] && lp.xu == [inf, inf])
            #expect(lp.m == 2 && lp.rl == [0, -inf] && lp.ru == [inf, 1])
            // Presolve treats the crossing as a fixed column and solves the rest.
            let pre = Presolve.run(lp)
            #expect(pre.outcome == .solved)
            let x = pre.expandPrimal([])
            #expect(x.count == 2 && Swift.abs(x[0] - 1) <= 1e-9 && x[1] == 0)
        }
    }

    @Test func consistentConstraintsAndDeclaredBoundsBehaveAsBefore() throws {
        // Touching constraints are lowered to a fixed bound: no row.
        let touching = try LPModel<XY>().minimizing(XY.x).subjectTo {
            (XY.x >= 3).named("floor")
            (XY.x <= 3).named("cap")
        }.compile()
        #expect(touching.lp.m == 0 && touching.lp.xl == [3] && touching.lp.xu == [3])
        #expect(touching.rowNamed.isEmpty && touching.lowered.count == 2)
        // Bounds declared crossed are a model error, with or without a one-variable constraint.
        let declared = invalidModelDiagnostic {
            try LPModel<XY>().minimizing(XY.x).bounding(.x, Bounds(lower: 3, upper: 1))
                .subjectTo(XY.x <= 10).compile()
        }
        #expect(declared?.kind == .inconsistentVariableBounds(variable: "x", lower: 3, upper: 1))
    }
}
