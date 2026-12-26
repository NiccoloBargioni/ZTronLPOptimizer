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

// MARK: - MPR-04.2: the second formula

extension PresolveTests {
    /// Row MPR-04.2, and the four cases of Y3. On the hand model with both ends of x1
    /// made by the bounds of x0 in [0, 2] (x1 in [1, 2] after the step), for q > 0 and for
    /// q < 0, and with a cost of x1 that makes its reduced cost in the reduced problem
    /// positive and one that makes it negative: the dual of the removed equation is the
    /// second formula with the cost and the column of x1,
    /// `(c_1 − a_11·y_1 − a_21·y_2) / a_01`; the reduced cost of x1 is 0 to 1e-9; that of
    /// x0 is `−d'_k / q` to 1e-9 and has the sign of the bound of x0 that supplied the end:
    /// below 0 on its upper bound, which gives the lower end for q > 0 and the upper end
    /// for q < 0, and above 0 on its lower bound.
    @Test func aTransferredBoundPutsTheDualOnTheRemovedColumn() {
        var cases = 0
        // (a01, b, the two costs of x1): x0 = 4 − 2·x1, and x0 = −2 + 2·x1.
        for (a01, b, costs) in [(2.0, 4.0, [1.0, 10.0]), (-2.0, -2.0, [1.0, -10.0])] {
            for c1 in costs {
                let lp = Self.doubletonModel(a01: a01, b: b, c: [3, c1, 2])
                let (pre, steps) = Self.doubletonAlone(lp)
                let taken = Self.doubletonSteps(steps)
                #expect(taken.count == 1 && pre.columnOrigin == [1, 2] && pre.rowOrigin == [1, 2], "a01 \(a01): \(steps)")
                if let step = taken.first {
                    #expect(step.removed == 0 && step.kept == 1 && step.record.lowerFromRemoved && step.record.upperFromRemoved)
                }
                #expect(pre.reduced.xl.first == 1 && pre.reduced.xu.first == 2, "\(pre.reduced.xl) \(pre.reduced.xu)")
                for reducedY in [[0.0, 0.0], [-1, 0.5]] {
                    let label = "a01 \(a01), c1 \(c1), reduced duals \(reducedY)"
                    let reduced = pre.reduced.reducedCosts(forDuals: reducedY)
                    let y = pre.expandDual(reducedY)
                    #expect(y.count == 3, "\(label): \(y)")
                    guard y.count == 3, reduced.count == 4 else { continue }
                    let d = lp.reducedCosts(forDuals: y)
                    cases += 1
                    #expect(abs(reduced[0]) > 1, "\(label): the reduced cost of x1 in the reduced problem is \(reduced[0])")
                    #expect(y[1] == reducedY[0] && y[2] == reducedY[1], "\(label): \(y)")
                    let second = (c1 - reducedY[0] - reducedY[1]) / a01
                    #expect(abs(y[0] - second) <= 1e-12, "\(label): the second formula gives \(second), not \(y[0])")
                    #expect(abs(d[1]) <= 1e-9, "\(label): d_k = \(d[1])")
                    #expect(abs(d[0] + reduced[0] / a01) <= 1e-9, "\(label): d_j = \(d[0]), −d'_k/q = \(-reduced[0] / a01)")
                    // The end d'_k leans on, and the bound of x0 that supplied it.
                    let lowerEnd = reduced[0] > 0
                    let upperBoundOfRemoved = lowerEnd == (a01 > 0)
                    #expect(upperBoundOfRemoved ? d[0] < 0 : d[0] > 0, "\(label): d_j = \(d[0]) on the \(upperBoundOfRemoved ? "upper" : "lower") bound of x0")
                    #expect(abs(d[2] - reduced[1]) <= 1e-12, "\(label): x2 has \(d[2]), in the reduced problem \(reduced[1])")
                }
            }
        }
        #expect(cases == 8)
    }

    /// One end transferred and one the kept column's own: x0 in [0, 20] gives x1 the upper
    /// end 2 (from the lower bound of x0) and no lower end above its own 0. A reduced
    /// cost that leans on the upper end moves the dual to the second formula; one that
    /// leans on the lower end leaves the first formula, with x0's reduced cost 0 and x1's
    /// the reduced problem's (the split of section Y4, needed both ways).
    @Test func onlyAnEndThatWasTransferredMovesTheDual() {
        for c1 in [1.0, 10.0] {
            let lp = Self.doubletonModel(box0: (0, 20), c: [3, c1, 2])
            let (pre, steps) = Self.doubletonAlone(lp)
            let taken = Self.doubletonSteps(steps)
            #expect(taken.count == 1, "\(steps)")
            if let step = taken.first {
                #expect(!step.record.lowerFromRemoved && step.record.upperFromRemoved, "\(step.record)")
            }
            #expect(pre.reduced.xl.first == 0 && pre.reduced.xu.first == 2, "\(pre.reduced.xl) \(pre.reduced.xu)")
            let reduced = pre.reduced.reducedCosts(forDuals: [0, 0])
            let y = pre.expandDual([0, 0])
            guard y.count == 3, reduced.count == 4 else {
                Issue.record("c1 \(c1): \(y)")
                continue
            }
            let d = lp.reducedCosts(forDuals: y)
            if c1 == 1 {
                // d'_k = −5 leans on the upper end, x0's: y_0 = c_1 / a_01, d_j = 5/2 > 0.
                #expect(reduced[0] == -5 && y == [0.5, 0, 0], "\(reduced) \(y)")
                #expect(d[1] == 0 && d[0] == 2.5, "\(d)")
            } else {
                // d'_k = 4 leans on the lower end, x1's own: y_0 = c_0 / a_00, d_j = 0.
                #expect(reduced[0] == 4 && y == [3, 0, 0], "\(reduced) \(y)")
                #expect(d[0] == 0 && d[1] == 4, "\(d)")
            }
        }
    }

    /// The fixed case, with a cost that leans on the transferred end (`exF 1` in the Lean
    /// file): `x0 + x1 = 4`, x0 and x1 in [0, 2], min x1, and a second row `x1 + x2 ≤ 100`
    /// so that x0 is the column that leaves. x1 is in [2, 2] after the step, the lower end
    /// from the upper bound of x0 and the upper end its own. The reduced cost 1 leans on
    /// the lower end: the second formula, y_0 = 1, and x0 has −1 on its upper bound. The
    /// pair is optimal. (With the first formula x1 would have the reduced cost 1 away
    /// from its lower bound 0.)
    @Test func theFixedCaseWithACostThatLeansOnTheTransferredEnd() {
        let (lp, pre) = Self.fixedCase(cost: 1)
        let x = pre.expandPrimal([2, 0])
        let y = pre.expandDual([0])
        #expect(x == [2, 2, 0] && y == [1, 0], "\(x) \(y)")
        guard y.count == 2 else { return }
        #expect(lp.reducedCosts(forDuals: y)[..<3] == [-1, 0, 0], "\(lp.reducedCosts(forDuals: y))")
        #expect(optimalityViolation(lp, x: x, y: y) <= 1e-9, "violation \(optimalityViolation(lp, x: x, y: y))")
    }

    /// The fixed case with the cost the other way (`exF (−1)`): the reduced cost −1 leans
    /// on the upper end, x1's own bound, and the first formula stays, y_0 = 0. The pair is
    /// optimal. A confirmation: the first formula of MPR-04.1 gave this already.
    @Test func theFixedCaseWithACostThatLeansOnTheOwnEnd() {
        let (lp, pre) = Self.fixedCase(cost: -1)
        let x = pre.expandPrimal([2, 0])
        let y = pre.expandDual([0])
        #expect(x == [2, 2, 0] && y == [0, 0], "\(x) \(y)")
        guard y.count == 2 else { return }
        #expect(lp.reducedCosts(forDuals: y)[..<3] == [0, -1, 0], "\(lp.reducedCosts(forDuals: y))")
        #expect(optimalityViolation(lp, x: x, y: y) <= 1e-9, "violation \(optimalityViolation(lp, x: x, y: y))")
    }

    /// `x0 + x1 = 4` with x0 and x1 in [0, 2] and the cost `cost` on x1 (`exF` in the Lean
    /// file), a row `x1 + x2 ≤ 100` beside it, and its presolve by the rule alone: x0
    /// leaves, x1 in [2, 2] and x2 in [0, 10] stay with the second row.
    static func fixedCase(cost: Double, box1: (Double, Double) = (0, 2)) -> (lp: CompiledLP, pre: Presolve) {
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 1, 1]], rl: [4, -inf], ru: [4, 100], c: [0, cost, 0], xl: [0, box1.0, 0],
            xu: [2, box1.1, 10])
        let (pre, steps) = doubletonAlone(lp)
        let taken = doubletonSteps(steps)
        #expect(taken.count == 1 && taken.first?.removed == 0 && taken.first?.kept == 1, "\(steps)")
        #expect(pre.columnOrigin == [1, 2] && pre.rowOrigin == [1], "\(pre.columnOrigin) \(pre.rowOrigin)")
        return (lp, pre)
    }

    /// A dual ray through a transferred bound. With `x1 − x2 ≥ 3` as the last row the hand
    /// model has no point: x1 ≤ 2 after the step, from the lower bound of x0. The ray
    /// (0, 1) proves that for the reduced problem, with the upper bound 2 of x1. In the
    /// problem as given x1 has the upper bound 5, and the ray has to lean on the bound of
    /// x0 that made the 2: the second formula without the costs, y_0 = −1/2. The ray then
    /// passes the check of the problem as given. (`Simplex.solve` does not hand a ray back
    /// through a rule beyond v0.1; the function maps it all the same.)
    @Test func aRayThroughATransferredBoundCertifies() {
        let lp = Self.doubletonModel(rl2: 3)
        let (pre, _) = Self.doubletonAlone(lp)
        #expect(pre.reduced.farkasCheck([0, 1]).certifies, "the ray does not prove the reduced problem infeasible")
        let ray = pre.expandDual([0, 1], objective: false)
        #expect(ray == [-0.5, 0, 1], "\(ray)")
        guard ray.count == 3 else { return }
        #expect(lp.farkasCheck(ray).certifies, "the expanded ray \(ray) does not prove the problem as given infeasible")
    }
}

// MARK: - MPR-04.3: the basis

extension PresolveTests {
    /// Whether the engines can factor `basis`: m basic columns that the dense LU of the
    /// simplex engines (`DenseLUBasis`) finds no deficient pivot in.
    static func doubletonBasisFactors(_ basis: Basis, of lp: CompiledLP) -> Bool {
        guard basis.basic.count == lp.m else { return false }
        if lp.m == 0 { return true }
        var factorization = DenseLUBasis()
        do {
            try factorization.refactor(basic: basis.basic, lp: lp)
            return true
        } catch {
            return false
        }
    }

    /// What `basis` lacks to be an optimal basis of `lp` (minimization form) with the point
    /// `x` and the duals `y`, to `tolerance`; nothing for one that is. Asked: m basic
    /// columns that factor; every nonbasic column and logical on the bound its status
    /// names; every basic one inside its bounds with the reduced cost 0; the reduced cost
    /// of a nonbasic one of the sign of its bound (a logical's is its row's dual).
    static func doubletonBasisDefects(
        _ lp: CompiledLP, _ basis: Basis, x: [Double], y: [Double], tolerance: Double = 1e-9, dualSide: Bool = true
    ) -> [String] {
        let n = lp.n
        let m = lp.m
        guard basis.status.count == n + m, x.count == n, y.count == m else { return ["the shapes do not fit"] }
        var defects: [String] = []
        let basics = basis.status.filter { $0 == .basic }.count
        if basics != m { defects.append("\(basics) basic columns for \(m) rows") }
        if !doubletonBasisFactors(basis, of: lp) { defects.append("the basis does not factor") }
        let d = lp.reducedCosts(forDuals: y)
        let activity = lp.rowActivity(x)
        for index in 0..<(n + m) {
            let name = index < n ? "x\(index)" : "row \(index - n)"
            let value = index < n ? x[index] : activity[index - n]
            let lower = index < n ? lp.xl[index] : lp.rl[index - n]
            let upper = index < n ? lp.xu[index] : lp.ru[index - n]
            let cost = dualSide ? d[index] : 0
            switch basis.status[index] {
            case .basic:
                if value < lower - tolerance || value > upper + tolerance {
                    defects.append("\(name) basic at \(value) outside [\(lower), \(upper)]")
                }
                if abs(cost) > tolerance { defects.append("\(name) basic with the reduced cost \(cost)") }
            case .atLower:
                if !(abs(value - lower) <= tolerance) { defects.append("\(name) atLower at \(value), lower bound \(lower)") }
                if cost < -tolerance { defects.append("\(name) atLower with the reduced cost \(cost)") }
            case .atUpper:
                if !(abs(value - upper) <= tolerance) { defects.append("\(name) atUpper at \(value), upper bound \(upper)") }
                if cost > tolerance { defects.append("\(name) atUpper with the reduced cost \(cost)") }
            case .fixed:
                if lower != upper || !(abs(value - lower) <= tolerance) {
                    defects.append("\(name) fixed at \(value) in [\(lower), \(upper)]")
                }
            case .free:
                if lower != -inf || upper != inf || value != 0 || abs(cost) > tolerance {
                    defects.append("\(name) free at \(value) in [\(lower), \(upper)] with the reduced cost \(cost)")
                }
            }
        }
        return defects
    }

    /// The four forms of `expandBasis` on one reduced basis: statuses alone, with the
    /// point, with the duals, with both.
    static func fourForms(_ pre: Presolve, _ basis: Basis, duals: [Double], primal: [Double]) -> [Basis] {
        [
            pre.expandBasis(basis), pre.expandBasis(basis, primal: primal), pre.expandBasis(basis, duals: duals),
            pre.expandBasis(basis, duals: duals, primal: primal),
        ]
    }

    /// The step records the box of the kept column on both sides of it: on the hand model
    /// x1 had [0, 5] and has [1, 2]; in the fixed case [0, 2] and [2, 2]. The basis reads
    /// the first pair for the status of a kept column on a bound of its own, and the
    /// second for whether a status can name the end.
    @Test func theStepRecordsTheBoxOfTheKeptColumnOnBothSides() {
        let hand = Self.doubletonSteps(Self.doubletonAlone(Self.doubletonModel()).steps)
        #expect(hand.count == 1)
        if let record = hand.first?.record {
            #expect(record.keptLower == 0 && record.keptUpper == 5, "\(record)")
            #expect(record.keptLowerAfter == 1 && record.keptUpperAfter == 2, "\(record)")
        }
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 1, 1]], rl: [4, -inf], ru: [4, 100], c: [0, 1, 0], xl: [0, 0, 0], xu: [2, 2, 10])
        let fixed = Self.doubletonSteps(Self.doubletonAlone(lp).steps)
        #expect(fixed.count == 1)
        if let record = fixed.first?.record {
            #expect(record.keptLower == 0 && record.keptUpper == 2, "\(record)")
            #expect(record.keptLowerAfter == 2 && record.keptUpperAfter == 2, "\(record)")
            #expect(record.lowerFromRemoved && !record.upperFromRemoved, "\(record)")
        }
    }

    /// The hand model of row MPR-04.3 (`Y8_example` in the Lean file). The reduced problem
    /// `min −5·x1 + 2·x2 + 17`, `−x1 + x2 ≤ 6`, `x1 − x2 ≥ −3`, x1 in [1, 2], x2 ≥ 0 has
    /// the optimal basis x1 on its upper bound, x2 on its lower one, both logicals basic,
    /// the duals 0. The upper end 2 of x1 is the lower bound 0 of x0: x1 comes back
    /// basic, x0 on its lower bound with the reduced cost 5/2, the equation's logical
    /// `.fixed` with the dual 1/2. That basis is optimal, in all four forms: the status
    /// names the end, so the duals are not asked (`Y7_duals_only_matter_when_fixed`).
    @Test func theHandModelsExpandedBasisIsOptimal() {
        let lp = Self.doubletonModel()
        let (pre, _) = Self.doubletonAlone(lp)
        guard pre.reduced.n == 2 && pre.reduced.m == 2 else {
            Issue.record("the reduced problem has \(pre.reduced.n) columns and \(pre.reduced.m) rows")
            return
        }
        let reducedBasis = Basis(status: [.atUpper, .atLower, .basic, .basic], basic: [2, 3])
        #expect(Self.doubletonBasisDefects(pre.reduced, reducedBasis, x: [2, 0], y: [0, 0]).isEmpty, "the reduced basis is not optimal")
        let x = pre.expandPrimal([2, 0])
        let y = pre.expandDual([0, 0])
        #expect(x == [0, 2, 0] && y == [0.5, 0, 0], "\(x) \(y)")
        for (form, basis) in Self.fourForms(pre, reducedBasis, duals: [0, 0], primal: [2, 0]).enumerated() {
            #expect(basis.status == [.atLower, .basic, .atLower, .fixed, .basic, .basic], "form \(form): \(basis.status)")
            let defects = Self.doubletonBasisDefects(lp, basis, x: x, y: y)
            #expect(defects.isEmpty, "form \(form): \(defects)")
        }
    }

    /// A transferred end with and without duals (`exT` in the Lean file): `x0 + x1 = 4`,
    /// x0 in [0, 2], x1 in [0, 5], so x1 is in [2, 4] after the step, both ends from x0.
    /// With the cost +x1 the reduced optimum has x1 on its lower end: x1 comes back basic
    /// and x0 on its upper bound, which made that end. With −x1, x1 is on its upper end
    /// and x0 on its lower bound. The same statuses without duals; optimal with them.
    @Test func aTransferredEndMakesTheKeptColumnBasicWithAndWithoutDuals() {
        for (cost, end, value) in [(1.0, BasisStatus.atLower, 2.0), (-1.0, .atUpper, 4.0)] {
            let (lp, pre) = Self.fixedCase(cost: cost, box1: (0, 5))
            guard pre.reduced.n == 2 && pre.reduced.m == 1 else { continue }
            #expect(pre.reduced.xl.first == 2 && pre.reduced.xu.first == 4, "\(pre.reduced.xl) \(pre.reduced.xu)")
            let reducedBasis = Basis(status: [end, .atLower, .basic], basic: [2])
            #expect(Self.doubletonBasisDefects(pre.reduced, reducedBasis, x: [value, 0], y: [0]).isEmpty, "cost \(cost): the reduced basis is not optimal")
            let x = pre.expandPrimal([value, 0])
            let y = pre.expandDual([0])
            #expect(x == [4 - value, value, 0] && y == [cost, 0], "cost \(cost): \(x) \(y)")
            let ofRemoved: BasisStatus = cost > 0 ? .atUpper : .atLower
            for (form, basis) in Self.fourForms(pre, reducedBasis, duals: [0], primal: [value, 0]).enumerated() {
                #expect(basis.status == [ofRemoved, .basic, .atLower, .fixed, .basic], "cost \(cost), form \(form): \(basis.status)")
                let defects = Self.doubletonBasisDefects(lp, basis, x: x, y: y)
                #expect(defects.isEmpty, "cost \(cost), form \(form): \(defects)")
            }
        }
    }

    /// The fixed case (`exF` in the Lean file; point 2 of what the proofs change): x1 is
    /// in [2, 2] after the step, the lower end from the upper bound of x0, the upper end
    /// its own bound. No status names the end; with duals the sign of the reduced cost of
    /// x1 does, whatever the reduced basis calls the column (`.fixed`, `.atLower`,
    /// `.atUpper`):
    ///
    /// - cost +x1 (the lower end, x0's): x1 basic, x0 `.atUpper`;
    /// - cost −x1 (the upper end, its own): x0 basic, x1 `.atUpper`, by its bounds [0, 2]
    ///   before the step, and not the `.fixed` of the reduced basis.
    ///
    /// Each is an optimal basis with the duals `expandDual` gives. Without duals the own
    /// end is taken, for both costs: a basis of the point that is not optimal for +x1 (x1
    /// on its upper bound with the reduced cost 1 of x0 basic: `Y7_fixed_case_undecided`),
    /// so no zero iterations are promised there.
    @Test func theFixedCaseTakesTheEndByTheSignOfTheReducedCost() {
        for cost in [1.0, -1.0] {
            let (lp, pre) = Self.fixedCase(cost: cost)
            guard pre.reduced.n == 2 && pre.reduced.m == 1 else { continue }
            let x = pre.expandPrimal([2, 0])
            let y = pre.expandDual([0])
            let own: [BasisStatus] = [.basic, .atUpper, .atLower, .fixed, .basic]
            let transferred: [BasisStatus] = [.atUpper, .basic, .atLower, .fixed, .basic]
            for ofKept in [BasisStatus.fixed, .atLower, .atUpper] {
                let label = "cost \(cost), x1 \(ofKept) in the reduced basis"
                let reducedBasis = Basis(status: [ofKept, .atLower, .basic], basic: [2])
                let forms = Self.fourForms(pre, reducedBasis, duals: [0], primal: [2, 0])
                // With duals: forms 2 and 3.
                for form in [2, 3] {
                    #expect(forms[form].status == (cost > 0 ? transferred : own), "\(label), form \(form): \(forms[form].status)")
                    let defects = Self.doubletonBasisDefects(lp, forms[form], x: x, y: y)
                    #expect(defects.isEmpty, "\(label), form \(form): \(defects)")
                }
                // Without duals: forms 0 and 1, the own end; a basis of the point.
                for form in [0, 1] {
                    #expect(forms[form].status == own, "\(label), form \(form): \(forms[form].status)")
                    let defects = Self.doubletonBasisDefects(lp, forms[form], x: x, y: y, dualSide: false)
                    #expect(defects.isEmpty, "\(label), form \(form): \(defects)")
                }
            }
        }
    }

    /// A kept column that is basic, free or on a bound of its own leaves the removed
    /// column basic and keeps its status. A confirmation: the placeholder of MPR-03 had
    /// the removed column basic in every case.
    @Test func aKeptColumnOffTheTransferredEndsLeavesTheRemovedColumnBasic() {
        // Both ends of x1 its own: x0 in [−20, 20].
        let (pre, _) = Self.doubletonAlone(Self.doubletonModel(box0: (-20, 20)))
        guard pre.reduced.n == 2 && pre.reduced.m == 2 else { return }
        for ofKept in [BasisStatus.basic, .atLower, .atUpper, .free] {
            let reducedBasis = Basis(
                status: [ofKept, .atLower, .basic, ofKept == .basic ? .atLower : .basic],
                basic: ofKept == .basic ? [0, 2] : [2, 3])
            for (form, basis) in Self.fourForms(pre, reducedBasis, duals: [0, 0], primal: [0, 0]).enumerated() {
                #expect(basis.status.count == 6 && basis.status.filter { $0 == .basic }.count == 3, "\(ofKept), form \(form): \(basis.status)")
                #expect(basis.status.prefix(4) == [.basic, ofKept, .atLower, .fixed], "\(ofKept), form \(form): \(basis.status)")
            }
        }
    }

    /// Point 4 of what the proofs change, first half: a row without bounds does not reach
    /// the reduced problem under rules that hold P2 (`.redundantRows`), so the doubleton
    /// postsolve does not meet its logical. A confirmation.
    @Test func aRowWithoutBoundsLeavesBeforeTheDoubletonPostsolveCouldMeetIt() {
        let lp = denseLP(
            rows: [[1, 2, 0], [1, 1, 1], [1, 0, 1]], rl: [4, -inf, -inf], ru: [4, 10, inf], c: [3, 1, 2],
            xl: [0, 0, 0], xu: [2, 5, 9])
        for rules in [Presolve.Options.Rules.milp, [.redundantRows, .doubletonEquations]] {
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
            #expect(!pre.rowOrigin.contains(2), "\(pre.rowOrigin)")
            #expect(pre.statistics.fired(.redundantRows) >= 1, "\(pre.statistics)")
        }
    }

    /// Point 4, second half: what is written where such a row does reach the rule (rules
    /// without P2). The logical of a row without bounds that is nonbasic `.free` keeps
    /// that status, and its dual 0 stays right; but the status is not the point's: with
    /// the removed column in the row, its activity in the problem as given is `a_rj·p`
    /// more than in the reduced problem (`Y5_free_row_refuted`), here 4 where the reduced
    /// row has 0. A hint for the engine, as the doc comment of `expandBasis(_:)` says. A
    /// confirmation: the step leaves that logical alone, as the placeholder did.
    @Test func aRowWithoutBoundsThatReachesTheRuleKeepsItsLogicalAsAHint() {
        let lp = denseLP(
            rows: [[1, 2, 0], [1, 1, 1], [0, 1, -1]], rl: [4, -inf, -3], ru: [4, inf, inf], c: [3, 1, 2],
            xl: [-20, 0, 0], xu: [20, 5, inf])
        let (pre, _) = Self.doubletonAlone(lp)
        guard pre.reduced.n == 2 && pre.reduced.m == 2 else { return }
        let reducedBasis = Basis(status: [.basic, .basic, .free, .atLower], basic: [0, 1])
        let reducedX = [1.5, 1.5]
        #expect(pre.reduced.rowActivity(reducedX)[0] == 0)
        let x = pre.expandPrimal(reducedX)
        #expect(lp.rowActivity(x)[1] == 4, "\(lp.rowActivity(x))")
        for (form, basis) in Self.fourForms(pre, reducedBasis, duals: [0, 0], primal: reducedX).enumerated() {
            #expect(basis.status == [.basic, .basic, .basic, .fixed, .free, .atLower], "form \(form): \(basis.status)")
        }
        #expect(pre.expandDual([0, 0])[1] == 0)
    }

    /// The presolve of `lp` in mode `.reduceMILP` under `rules`, as `Presolve.run` makes
    /// it, with its steps; `nil` where the passes call the problem infeasible.
    static func doubletonRun(
        _ lp: CompiledLP, rules: Presolve.Options.Rules
    ) -> (pre: Presolve, steps: [Presolve.Step])? {
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: rules))
        guard ws.runPasses(stop: { false }) == nil else { return nil }
        if !ws.impliedFreePromisesHold() {
            ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: rules))
            ws.takesImpliedFree = false
            guard ws.runPasses(stop: { false }) == nil else { return nil }
        }
        return (ws.assemble(), ws.steps)
    }

    /// Row MPR-04.3: on the 100 planted doubleton instances of MPR-03.7, under the rule
    /// alone and under the rules of v0.1 with it (rows that become singleton rows by a
    /// substitution then leave after it), with the reduced pair that the planted pair
    /// gives and the basis of its statuses:
    ///
    /// - the postsolved pair is dual feasible and complementary to 1e-9;
    /// - the expanded basis has one basic column more for every row that came back, and
    ///   the two columns of every doubleton step have the reduced costs their statuses
    ///   ask for (0 for a basic one, the sign of the bound for a nonbasic one) and, where
    ///   nonbasic, the value of the bound;
    /// - the all-logical basis of the reduced problem expands, in the four forms, to m
    ///   basic columns that factor.
    ///
    /// Counted and printed: the steps by the branch their two statuses show after the
    /// whole expansion, the steps with a kept column whose box is one value, and the
    /// largest |d_j| where the removed column is basic and |d_k| where the kept one is
    /// (the row's 1e-9).
    @Test func doubletonsPostsolveTheBasis() {
        var stepsSeen = 0
        var branches: [String: Int] = [:]
        var oneValue = 0
        var worstRemoved = 0.0
        var worstKept = 0.0
        var worstInfeasibility = 0.0
        var worstComplementarity = 0.0
        var bases = 0
        var offTheEnd = 0
        var narrowBoxes = 0
        var worstOffTheEnd = 0.0
        for seed in UInt64(0)..<100 {
            let planted = PresolveMILPTests.plantedDoubletons(seed).planted
            let lp = planted.lp
            let sets: [(String, Presolve.Options.Rules)] = [
                ("the rule alone", [.doubletonEquations]), ("v0.1 and the rule", Presolve.Options.Rules.v01.union(.doubletonEquations)),
            ]
            for (name, rules) in sets {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps) = Self.doubletonRun(lp, rules: rules) else {
                    Issue.record("\(label): a feasible problem was declared infeasible")
                    continue
                }
                let taken = Self.doubletonSteps(steps)
                stepsSeen += taken.count
                let reducedX = pre.reducePrimal(planted.primal)
                var reducedY = pre.rowOrigin.map { planted.dual[Int($0)] }
                for k in 0..<pre.reduced.m {
                    let onARelaxedSide = (reducedY[k] > 0 && pre.reduced.rl[k] == -inf) || (reducedY[k] < 0 && pre.reduced.ru[k] == inf)
                    if onARelaxedSide { reducedY[k] = 0 }
                }
                let x = pre.expandPrimal(reducedX)
                let y = pre.expandDual(reducedY)
                let d = lp.reducedCosts(forDuals: y)
                let tolerance = 1e-9
                let activity = lp.rowActivity(x)
                var infeasibility = 0.0
                var complementarity = 0.0
                for j in 0..<lp.n {
                    if d[j] > tolerance {
                        if lp.xl[j] == -inf { infeasibility = max(infeasibility, d[j]) }
                        complementarity = max(complementarity, abs(x[j] - lp.xl[j]))
                    }
                    if d[j] < -tolerance {
                        if lp.xu[j] == inf { infeasibility = max(infeasibility, -d[j]) }
                        complementarity = max(complementarity, abs(lp.xu[j] - x[j]))
                    }
                }
                for i in 0..<lp.m {
                    if y[i] > tolerance {
                        if lp.rl[i] == -inf { infeasibility = max(infeasibility, y[i]) }
                        complementarity = max(complementarity, abs(activity[i] - lp.rl[i]))
                    }
                    if y[i] < -tolerance {
                        if lp.ru[i] == inf { infeasibility = max(infeasibility, -y[i]) }
                        complementarity = max(complementarity, abs(lp.ru[i] - activity[i]))
                    }
                }
                worstInfeasibility = max(worstInfeasibility, infeasibility)
                worstComplementarity = max(worstComplementarity, complementarity)
                #expect(infeasibility <= 1e-9, "\(label): dual infeasibility \(infeasibility)")
                #expect(complementarity <= 1e-9, "\(label): complementarity violation \(complementarity)")

                // The statuses of the reduced point, and the basis they expand to.
                var ofPoint = [BasisStatus](repeating: .basic, count: pre.reduced.n + pre.reduced.m)
                // A transferred end is computed from the removed column's bound and can be
                // ulps away from the planted value (MPR-03 does not widen continuous ends), so
                // "at a bound" is read to 1e-9 relative here: an exact comparison names such a
                // column basic though its reduced cost is not 0 (34 issues in the first green
                // run of this step, on 17 of the 100 seeds).
                let reducedD = pre.reduced.reducedCosts(forDuals: reducedY)
                for k in 0..<pre.reduced.n {
                    let low = pre.reduced.xl[k]
                    let high = pre.reduced.xu[k]
                    let atLow = low.isFinite && abs(reducedX[k] - low) <= 1e-9 * max(1, abs(low))
                    let atHigh = high.isFinite && abs(reducedX[k] - high) <= 1e-9 * max(1, abs(high))
                    if low == high {
                        ofPoint[k] = .fixed
                    } else if atLow && atHigh {
                        // A box a few ulps wide (in exact arithmetic the fixed case): the
                        // place does not say the end, the sign of the reduced cost does.
                        ofPoint[k] = reducedD[k] < 0 ? .atUpper : .atLower
                        narrowBoxes += 1
                    } else if atLow {
                        ofPoint[k] = .atLower
                    } else if atHigh {
                        ofPoint[k] = .atUpper
                    }
                    for (near, end) in [(atLow, low), (atHigh, high)] where near && reducedX[k] != end && low != high {
                        offTheEnd += 1
                        worstOffTheEnd = max(worstOffTheEnd, abs(reducedX[k] - end) / max(1, abs(end)))
                    }
                }
                let basic = ofPoint.indices.filter { ofPoint[$0] == .basic }.map { Int32($0) }
                let expanded = pre.expandBasis(Basis(status: ofPoint, basic: basic), duals: reducedY, primal: reducedX)
                let basics = expanded.status.filter { $0 == .basic }.count
                #expect(
                    basics == basic.count + lp.m - pre.reduced.m,
                    "\(label): \(basics) basic from \(basic.count), \(lp.m - pre.reduced.m) rows back")
                for step in taken {
                    let ofRemoved = expanded.status[step.removed]
                    let ofKept = expanded.status[step.kept]
                    #expect(expanded.status[lp.n + step.row] == .fixed, "\(label), row \(step.row): \(expanded.status[lp.n + step.row])")
                    if step.record.keptLowerAfter == step.record.keptUpperAfter { oneValue += 1 }
                    if ofRemoved == .basic {
                        branches[ofKept == .basic ? "x_j basic, x_k basic" : "x_j basic, x_k \(ofKept)", default: 0] += 1
                        worstRemoved = max(worstRemoved, abs(d[step.removed]))
                    } else {
                        branches["x_j \(ofRemoved), x_k \(ofKept)", default: 0] += 1
                        if ofKept == .basic { worstKept = max(worstKept, abs(d[step.kept])) }
                    }
                    for column in [step.removed, step.kept] {
                        let scale = max(1, abs(x[column]))
                        switch expanded.status[column] {
                        case .basic:
                            #expect(abs(d[column]) <= 1e-9, "\(label), column \(column): basic with the reduced cost \(d[column])")
                        case .atLower:
                            #expect(d[column] >= -1e-9, "\(label), column \(column): atLower with the reduced cost \(d[column])")
                            #expect(abs(x[column] - lp.xl[column]) <= 1e-9 * scale, "\(label), column \(column): atLower at \(x[column]), bound \(lp.xl[column])")
                        case .atUpper:
                            #expect(d[column] <= 1e-9, "\(label), column \(column): atUpper with the reduced cost \(d[column])")
                            #expect(abs(x[column] - lp.xu[column]) <= 1e-9 * scale, "\(label), column \(column): atUpper at \(x[column]), bound \(lp.xu[column])")
                        case .fixed:
                            #expect(lp.xl[column] == lp.xu[column], "\(label), column \(column): fixed in [\(lp.xl[column]), \(lp.xu[column])]")
                        case .free:
                            #expect(abs(d[column]) <= 1e-9, "\(label), column \(column): free with the reduced cost \(d[column])")
                        }
                    }
                }

                // The all-logical basis of the reduced problem, in the four forms.
                let logicals = Basis.allLogical(for: pre.reduced)
                for (form, basis) in Self.fourForms(pre, logicals, duals: reducedY, primal: reducedX).enumerated() {
                    bases += 1
                    let count = basis.status.filter { $0 == .basic }.count
                    #expect(count == lp.m && Set(basis.basic).count == lp.m, "\(label), form \(form): \(count) basic of \(lp.m)")
                    #expect(Self.doubletonBasisFactors(basis, of: lp), "\(label), form \(form): the basis does not factor")
                }
            }
        }
        print(
            "MPR-04.3 doubletonsPostsolveTheBasis: \(stepsSeen) doubleton steps on the 100 instances (two rule sets); by the "
                + "two statuses after the expansion: \(branches.sorted { $0.key < $1.key }); kept column in a box of one value: "
                + "\(oneValue); largest |d_j| of a basic removed column \(worstRemoved), largest |d_k| of a kept column made "
                + "basic \(worstKept); worst dual infeasibility \(worstInfeasibility), worst complementarity "
                + "\(worstComplementarity); \(bases) all-logical bases expanded; reduced values at an end of their box but "
                + "not on it to the last bit: \(offTheEnd), the farthest by \(worstOffTheEnd) relative; boxes with two ends "
                + "nearer than 1e-9 relative: \(narrowBoxes)")
        #expect(stepsSeen >= 400 && bases == 800, "\(stepsSeen) steps, \(bases) bases")
    }
}
