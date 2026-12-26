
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
