// Review of PRE-14.3: tests that pass on the code as it stands. The first kills the mutant
// `nan-goes-to-removed.diff`; the others are confirmations of cases the step's test does not
// run. Compiles inside Tests/ZTronLPCoreTests.

import Testing
@testable import ZTronLPCore

@Suite("PRE-14.3 review gaps")
struct PRE143GapTests {
    private static let options = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.duplicateRows))

    private static func run(_ lp: CompiledLP) -> (pre: Presolve, steps: [Presolve.Step])? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace.steps)
    }

    /// Gap: the author's decision "a NaN compares false both ways and stays on the kept
    /// row" is in two doc comments and no test. Pair 0 of the step's test (`x + y ≥ 1`,
    /// `2x + 2y ≥ 6`, the lower end from row 1): a NaN dual stays on row 0, row 1 gets 0.
    @Test func aNaNDualStaysOnTheKeptRow() {
        #expect(!Presolve.duplicateDualGoesToRemoved(.nan, lowerFromRemoved: true, upperFromRemoved: true))
        let lp = denseLP(
            rows: [[1, 1], [2, 2]], rl: [1, 6], ru: [inf, inf], c: [1, 2], xl: [0, 0], xu: [10, 10])
        guard let (pre, _) = Self.run(lp) else {
            Issue.record("declared infeasible")
            return
        }
        let y = pre.expandDual([.nan])
        #expect(y[0].isNaN && y[1] == 0, "\(y)")
        let ray = pre.expandDual([.nan], objective: false)
        #expect(ray[0].isNaN && ray[1] == 0, "ray \(ray)")
    }

    /// Confirmation: three copies, both later rows supplying the lower end. `x + y ≥ 1`,
    /// `2x + 2y ≥ 4`, `3x + 3y ≥ 9`; merged x + y ≥ 3; optimum (3, 0) with dual 1 for
    /// min x + 2y. The last merge takes the dual: (0, 0, 1/3).
    @Test func threeCopiesTheLastSupplierTakesTheDual() {
        let lp = denseLP(
            rows: [[1, 1], [2, 2], [3, 3]], rl: [1, 4, 9], ru: [inf, inf, inf], c: [1, 2], xl: [0, 0],
            xu: [10, 10])
        guard let (pre, steps) = Self.run(lp) else {
            Issue.record("declared infeasible")
            return
        }
        #expect(pre.rowOrigin == [0] && pre.reduced.rl == [3], "\(pre.rowOrigin) \(pre.reduced.rl)")
        print("PRE-14.3 review, three copies: steps \(steps)")
        let y = pre.expandDual([1])
        #expect(y == [0, 0, 1.0 / 3.0], "\(y)")
        #expect(optimalityViolation(lp, x: pre.expandPrimal([3, 0]), y: y) < 1e-15)
    }

    /// Confirmation: three copies, the second supplying the lower end and the third the
    /// upper one; the dual (y > 0) passes the third merge and lands on row 1.
    /// `x + y ≥ 1`, `2x + 2y ≥ 4`, `3x + 3y ≤ 24`; merged [2, 8]; optimum (2, 0), dual 1.
    @Test func threeCopiesTheDualPassesAMergeOnTheOtherEnd() {
        let lp = denseLP(
            rows: [[1, 1], [2, 2], [3, 3]], rl: [1, 4, -inf], ru: [inf, inf, 24], c: [1, 2], xl: [0, 0],
            xu: [10, 10])
        guard let (pre, steps) = Self.run(lp) else {
            Issue.record("declared infeasible")
            return
        }
        #expect(pre.rowOrigin == [0] && pre.reduced.rl == [2] && pre.reduced.ru == [8])
        print("PRE-14.3 review, two ends: steps \(steps)")
        let y = pre.expandDual([1])
        #expect(y == [0, 0.5, 0], "\(y)")
        let yUp = pre.expandDual([-1])
        #expect(yUp == [0, 0, -1.0 / 3.0], "\(yUp)")
    }

    /// Confirmation: −0.0 leans on nothing; an infinite dual stays infinite with the sign
    /// of y/λ for λ < 0 (pair 1 of the step's test).
    @Test func signedZeroAndInfinity() {
        let lp = denseLP(
            rows: [[1, 1], [-2, -2]], rl: [1, -inf], ru: [inf, -6], c: [1, 2], xl: [0, 0], xu: [10, 10])
        guard let (pre, _) = Self.run(lp) else {
            Issue.record("declared infeasible")
            return
        }
        let z = pre.expandDual([-0.0])
        #expect(z == [0, 0], "\(z)")
        let i = pre.expandDual([inf])
        #expect(i == [0, -inf], "\(i)")
    }
}
