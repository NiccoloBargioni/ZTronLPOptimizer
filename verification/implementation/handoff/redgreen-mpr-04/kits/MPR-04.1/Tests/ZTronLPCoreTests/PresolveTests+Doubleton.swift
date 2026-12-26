// MPR-04: the postsolve of the duals and of the basis for the doubleton equations
// (specification v0.2 §7.8). The tests continue the suite `PresolveTests` in a file of
// their own, as MPR-03 continued `PresolveMILPTests`. The statements are those of
// `verification/lean/DoubletonDuals.lean` (sections Y1 to Y9, cited by number). No engine is
// involved: the reduced duals and bases are given by hand or come from a planted pair.

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` and the steps are internal
import ZTronLPNumerics                // `DenseLUBasis`: is an expanded basis one the engines can factor
import ZTronLPTestSupport

// MARK: - MPR-04.1: the first formula

extension PresolveTests {
    /// The hand model of MPR-03 (`D5_example`, `Y8_example` in the Lean files), with its
    /// equation, its boxes, its costs and the bound of its last row open:
    ///
    ///     min c0·x0 + c1·x1 + c2·x2 + 5
    ///     row 0:  x0 + a01·x1       = b
    ///     row 1:  x0 +     x1 + x2 ≤ 10
    ///     row 2:           x1 − x2 ≥ rl2
    ///     x0 in box0, x1 in box1, x2 ≥ 0
    ///
    /// The rule removes x0 (one entry in another row; x1 has two) and keeps x1.
    static func doubletonModel(
        a01: Double = 2, b: Double = 4, box0: (Double, Double) = (0, 2), box1: (Double, Double) = (0, 5),
        rl2: Double = -3, c: [Double] = [3, 1, 2]
    ) -> CompiledLP {
        denseLP(
            rows: [[1, a01, 0], [1, 1, 1], [0, 1, -1]], rl: [b, -inf, rl2], ru: [b, 10, inf], c: c,
            xl: [box0.0, box1.0, 0], xu: [box0.1, box1.1, inf], c0: 5)
    }

    /// The presolve that one pass of the doubleton rule alone makes of `lp`, and its steps
    /// (the rule runs in mode `.reduceMILP`; that mode owes no duals, and its functions
    /// build them all the same: Y9).
    static func doubletonAlone(_ lp: CompiledLP) -> (pre: Presolve, steps: [Presolve.Step]) {
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
        #expect(ws.doubletonEquations() == nil)
        return (ws.assemble(), ws.steps)
    }

    /// The records of the doubleton steps among `steps`, in their order.
    static func doubletonSteps(
        _ steps: [Presolve.Step]
    ) -> [(row: Int, removed: Int, kept: Int, record: Presolve.DoubletonRecord)] {
        var found: [(row: Int, removed: Int, kept: Int, record: Presolve.DoubletonRecord)] = []
        for step in steps {
            if case .doubleton(let row, let removed, let kept, let record) = step {
                found.append((row, removed, kept, record))
            }
        }
        return found
    }

    /// Row MPR-04.1. On the hand model with both ends of x1 its own (x0 in [−20, 20] gives
    /// x1 ends outside [0, 5]), for q > 0 and for q < 0 and for five vectors of reduced
    /// duals: the dual of the removed equation is the first formula with the cost and the
    /// column of x0, `(c_0 − a_10·y_1) / a_00`; the reduced cost of x0 is 0 to 1e-9 and
    /// that of x1 is its reduced cost in the reduced problem (Y2); the other duals and
    /// the reduced cost of x2 are the reduced problem's.
    @Test func theDoubletonDualZeroesTheRemovedColumn() {
        for (a01, b) in [(2.0, 4.0), (-2.0, -2.0)] {
            let lp = Self.doubletonModel(a01: a01, b: b, box0: (-20, 20))
            let (pre, steps) = Self.doubletonAlone(lp)
            let taken = Self.doubletonSteps(steps)
            #expect(taken.count == 1 && pre.columnOrigin == [1, 2] && pre.rowOrigin == [1, 2], "a01 \(a01): \(steps)")
            if let step = taken.first {
                #expect(step.row == 0 && step.removed == 0 && step.kept == 1)
                #expect(!step.record.lowerFromRemoved && !step.record.upperFromRemoved, "a01 \(a01): \(step.record)")
            }
            for reducedY in [[1.0, 2.0], [-0.5, 0.25], [0, 0], [-3, 0], [0.1, 7]] {
                let label = "a01 \(a01), reduced duals \(reducedY)"
                let y = pre.expandDual(reducedY)
                #expect(y.count == 3, "\(label): \(y)")
                guard y.count == 3 else { continue }
                let d = lp.reducedCosts(forDuals: y)
                let reduced = pre.reduced.reducedCosts(forDuals: reducedY)
                #expect(y[1] == reducedY[0] && y[2] == reducedY[1], "\(label): \(y)")
                #expect(y[0] == (3 - reducedY[0]) / 1, "\(label): the first formula gives \((3 - reducedY[0]) / 1), not \(y[0])")
                #expect(abs(d[0]) <= 1e-9, "\(label): d_j = \(d[0])")
                #expect(abs(d[1] - reduced[0]) <= 1e-9, "\(label): d_k = \(d[1]), in the reduced problem \(reduced[0])")
                #expect(abs(d[2] - reduced[1]) <= 1e-12, "\(label): x2 has \(d[2]), in the reduced problem \(reduced[1])")
            }
        }
    }

    /// A row that leaves after the substitution reads the reduced cost of the kept column
    /// as the problem had it then, which the costs and the column of the problem as given
    /// give only with the first formula's dual on the removed equation, kept right while
    /// the later rows are undone (`Presolve.PendingDoubletons`):
    ///
    ///     min x0 − 2·x1 + x2
    ///     row 0:  x0 +   x1      = 4
    ///     row 1:  x0 + 3·x1      ≤ 10
    ///     row 2:         x1 + x2 ≥ 1
    ///     x0 in [−20, 20], x1 in [0, 10], x2 in [0, 10]
    ///
    /// x0 = 4 − x1 leaves `min −3·x1 + x2 + 4` with row 1 as `2·x1 ≤ 6`, a singleton row
    /// that leaves next and makes x1 ≤ 3. The reduced optimum is (3, 0) with the dual 0 on
    /// row 2. In the problem as given the optimum is (1, 3, 0) with the duals
    /// (2.5, −1.5, 0): row 1 takes the reduced cost −3 of x1 over its entry 2 of then, and
    /// the equation's dual follows it, (1 + 1.5) / 1. With the equation's dual written only
    /// when its own step is undone, row 1 would read −2 and the pair would not be optimal.
    @Test func aRowRemovedAfterTheSubstitutionReadsTheReducedCostOfThen() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 3, 0], [0, 1, 1]], rl: [4, -inf, 1], ru: [4, 10, inf], c: [1, -2, 1],
            xl: [-20, 0, 0], xu: [20, 10, 10])
        let rules = Presolve.Options.Rules.v01.union(.doubletonEquations)
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
        #expect(pre.statistics.fired(.doubletonEquations) == 1 && pre.statistics.fired(.singletonRows) == 1, "\(pre.statistics)")
        #expect(pre.columnOrigin == [1, 2] && pre.rowOrigin == [2], "\(pre.columnOrigin) \(pre.rowOrigin)")
        guard pre.reduced.n == 2 && pre.reduced.m == 1 else { return }
        #expect(pre.reduced.c == [-3, 1] && pre.reduced.xu == [3, 10], "\(pre.reduced.c) \(pre.reduced.xu)")
        let x = pre.expandPrimal([3, 0])
        let y = pre.expandDual([0])
        #expect(x == [1, 3, 0], "\(x)")
        #expect(y.count == 3 && abs(y[0] - 2.5) <= 1e-12 && abs(y[1] + 1.5) <= 1e-12 && y[2] == 0, "\(y)")
        let d = lp.reducedCosts(forDuals: y)
        #expect(abs(d[0]) <= 1e-9 && abs(d[1]) <= 1e-9 && abs(d[2] - 1) <= 1e-9, "\(d)")
        #expect(optimalityViolation(lp, x: x, y: y) <= 1e-9, "violation \(optimalityViolation(lp, x: x, y: y)) with \(y)")
    }

    /// The cost of the first formula is the cost the removed column had when the rule
    /// fired. `min 3·x0 + x1 + x2` with `x0 + x1 = 4` and `x0 + x2 = 5`, x0 in [0, 10],
    /// x1 in [−50, 50], x2 in [0, 3] (every end of a kept column its own): row 0 removes x1
    /// (no other entry), which leaves x0 with the cost 3 − 1 = 2; row 1 then removes x0
    /// (the lower index of two columns without another entry), and `14 − x2` is left. The
    /// duals are (1, 2), the second with the cost 2: with the cost 3 of the problem as
    /// given the reduced cost of x0 would be −1, not 0.
    @Test func aDoubletonAfterADoubletonTakesTheCostItHadThen() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 0, 1]], rl: [4, 5], ru: [4, 5], c: [3, 1, 1], xl: [0, -50, 0], xu: [10, 50, 3])
        let (pre, steps) = Self.doubletonAlone(lp)
        let taken = Self.doubletonSteps(steps)
        #expect(taken.count == 2 && pre.columnOrigin == [2] && pre.reduced.m == 0, "\(steps)")
        guard taken.count == 2 else { return }
        #expect(taken[0].removed == 1 && taken[0].kept == 0 && taken[1].removed == 0 && taken[1].kept == 2)
        #expect(taken[1].record.cost == 2 && pre.reduced.c == [-1], "\(taken[1].record.cost) \(pre.reduced.c)")
        #expect(taken.allSatisfy { !$0.record.lowerFromRemoved && !$0.record.upperFromRemoved })
        let y = pre.expandDual([])
        #expect(y == [1, 2], "\(y)")
        guard y.count == 2 else { return }
        let d = lp.reducedCosts(forDuals: y)
        #expect(d[0] == 0 && d[1] == 0 && d[2] == -1, "\(d)")
    }
}
