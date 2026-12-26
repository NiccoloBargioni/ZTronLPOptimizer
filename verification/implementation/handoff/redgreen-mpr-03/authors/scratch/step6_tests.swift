
// MARK: - MPR-03.6: the primal postsolve

extension PresolveMILPTests {
    /// The presolve of mode `.reduceMILP` under `rules`.
    static func reduceMILP(_ lp: CompiledLP, rules: Rules) -> Presolve {
        Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
    }

    /// Whether `x` violates no bound and no row of `lp`, by nothing at all.
    static func holdsExactly(_ lp: CompiledLP, at x: [Double]) -> Bool {
        let violation = lp.maxViolation(at: x)
        return violation.bounds == 0 && violation.rows == 0
    }

    /// A model with a point it holds at, for `doubletonsExpandToSatisfyTheirRow`: 4 to 7
    /// columns, 3 to 5 rows, whole coefficients. Row 0 is an equation over columns 0 and 1
    /// (two continuous columns, a continuous and an integer one, or two integer columns
    /// with the entry ±1 for column 0); row 1 is, in half of the models, a second equation
    /// over columns 1 and 2 (a chain); the other rows have 2 to 4 entries and bounds the
    /// point is inside or on. The point has whole values on the integer columns and
    /// quarters on the others; every box holds it, some sides are infinite.
    static func doubletonRoundTripModel(seed: UInt64) -> (lp: CompiledLP, point: [Double]) {
        var generator = SeededGenerator(seed: seed)
        let n = Int.random(in: 4...7, using: &generator)
        let m = Int.random(in: 3...5, using: &generator)
        let kind = Int.random(in: 0..<4, using: &generator)
        var integer: [Int32] = kind == 2 ? [1] : (kind == 3 ? [0, 1] : [])
        for j in 2..<n where Int.random(in: 0..<3, using: &generator) == 0 { integer.append(Int32(j)) }
        func whole(_ range: ClosedRange<Int>) -> Double { Double(Int.random(in: range, using: &generator)) }
        func signed(_ range: ClosedRange<Int>) -> Double { whole(range) * (Bool.random(using: &generator) ? 1 : -1) }
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        rows[0][0] = kind == 3 ? signed(1...1) : signed(1...9)
        rows[0][1] = signed(1...9)
        var equations: Set<Int> = [0]
        let chain = Bool.random(using: &generator)
        if chain {
            rows[1][1] = signed(1...9)
            rows[1][2] = integer.contains(2) ? signed(1...1) : signed(1...9)
            equations.insert(1)
        }
        for r in (chain ? 2 : 1)..<m {
            for _ in 0..<Int.random(in: 2...4, using: &generator) {
                rows[r][Int.random(in: 0..<n, using: &generator)] = signed(1...9)
            }
            if Int.random(in: 0..<6, using: &generator) == 0 { equations.insert(r) }
        }
        var point: [Double] = []
        for j in 0..<n {
            point.append(integer.contains(Int32(j)) ? whole(-8...8) : whole(-32...32) / 4)
        }
        var rl: [Double] = []
        var ru: [Double] = []
        for r in 0..<m {
            let activity = zip(rows[r], point).reduce(0) { $0 + $1.0 * $1.1 }
            if equations.contains(r) {
                rl.append(activity)
                ru.append(activity)
            } else {
                ru.append(activity + whole(0...5))
                rl.append(Bool.random(using: &generator) ? -inf : activity - whole(0...5))
            }
        }
        var xl: [Double] = []
        var xu: [Double] = []
        for j in 0..<n {
            let free = !integer.contains(Int32(j)) && Int.random(in: 0..<4, using: &generator) == 0
            xl.append(free && Bool.random(using: &generator) ? -inf : (point[j] - whole(1...20)).rounded(.down))
            xu.append(free && xl[j] > -inf ? inf : (point[j] + whole(1...20)).rounded(.up))
        }
        let c = (0..<n).map { _ in signed(0...5) }
        let lp = denseLP(
            rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, c0: signed(0...5),
            sense: Bool.random(using: &generator) ? .minimize : .maximize, integer: integer.sorted())
        return (lp, point)
    }

    /// The row of the specification, on 100 hand-seeded models (seeds 1 to 100) under the
    /// doubleton rule alone: the rule fires on each; the model's point, reduced
    /// (`reducePrimal` drops the removed columns), is a point of the reduced problem; and
    /// expanded again it is the point, the model's rows and bounds hold to an absolute
    /// 1e-9 (`maxViolation`), and the objective of the reduced point in the reduced
    /// problem is the objective of the expanded point in the model to an absolute 1e-9.
    @Test func doubletonsExpandToSatisfyTheirRow() {
        var fired = 0
        var worstViolation = 0.0
        var worstObjective = 0.0
        var worstPoint = 0.0
        var worstReduced = 0.0
        for seed in 1...100 {
            let (lp, point) = Self.doubletonRoundTripModel(seed: UInt64(seed))
            #expect(Self.holdsExactly(lp, at: point), "seed \(seed): the model's own point")
            let pre = Self.reduceMILP(lp, rules: [.doubletonEquations])
            #expect(pre.outcome == .reduced, "seed \(seed): \(pre.outcome)")
            let count = pre.statistics.fired(.doubletonEquations)
            #expect(count >= 1, "seed \(seed): the rule did not fire")
            #expect(pre.reduced.n == lp.n - count && pre.reduced.m == lp.m - count, "seed \(seed)")
            fired += count
            let reduced = pre.reducePrimal(point)
            #expect(reduced == pre.columnOrigin.map { point[Int($0)] }, "seed \(seed)")
            let inReduced = pre.reduced.maxViolation(at: reduced)
            worstReduced = max(worstReduced, inReduced.bounds, inReduced.rows)
            #expect(inReduced.bounds <= 1e-9 && inReduced.rows <= 1e-9, "seed \(seed): \(inReduced)")
            let back = pre.expandPrimal(reduced)
            let violation = lp.maxViolation(at: back)
            worstViolation = max(worstViolation, violation.bounds, violation.rows)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): \(violation), \(back)")
            let objective = abs(lp.objective(at: back) - pre.reduced.objective(at: reduced))
            worstObjective = max(worstObjective, objective)
            #expect(objective <= 1e-9, "seed \(seed): \(lp.objective(at: back)) and \(pre.reduced.objective(at: reduced))")
            for j in 0..<lp.n {
                worstPoint = max(worstPoint, abs(back[j] - point[j]))
                #expect(abs(back[j] - point[j]) <= 1e-9, "seed \(seed), column \(j): \(back[j]), \(point[j])")
            }
        }
        print(
            "MPR-03.6 doubletonsExpandToSatisfyTheirRow: \(fired) doubletons on 100 models; largest violation "
                + "\(worstViolation) (reduced point in the reduced problem \(worstReduced)), objective difference "
                + "\(worstObjective), distance from the point \(worstPoint)")
        #expect(fired >= 100)
    }

    /// The value by hand. A continuous column takes `(b − a_k·x_k) / a_j` with the row's own
    /// numbers, not `p − q·x_k` with the rounded ones; two integer columns take the whole
    /// `p̂ − q̂·x_k`; a chain is undone last step first; a ray moves the removed column by
    /// `−q` times its partner's direction; `reducePrimal` drops the removed column.
    @Test func aDoubletonIsUndoneByItsEquation() {
        func presolved(_ lp: CompiledLP) -> Presolve {
            var ws = Self.doubletonWorkspace(lp)
            #expect(ws.doubletonEquations() == nil)
            return ws.assemble()
        }
        // `D5_example`: x0 = 4 − 2·x1.
        let hand = presolved(Self.substitutionModel())
        #expect(hand.expandPrimal([1.5, 0]) == [1, 1.5, 0])
        #expect(hand.expandPrimal([2, 3]) == [0, 2, 3])
        #expect(hand.reducePrimal([1, 1.5, 0]) == [1.5, 0])
        #expect(hand.expandPrimalRay([1, 0]) == [-2, 1, 0])
        #expect(hand.expandPrimalRay([0, 1]) == [0, 0, 1])

        // 3·x0 + 5·x1 = 2 at x1 = 1/4: (2 − 5/4) / 3 is 0.25 exactly; with p = fl(2/3) and
        // q = fl(5/3) the same point comes out as 0.24999999999999994.
        let thirds = presolved(Self.pairModel(3, 5, 2))
        #expect((2.0 / 3).addingProduct(-(5.0 / 3), 0.25) != 0.25)
        #expect(thirds.expandPrimal([0.25]) == [0.25, 0.25])

        // Two integer columns with a ratio that is whole within the tolerance:
        // x0 + 2.0000000004·x1 = 4 was substituted as x0 = 4 − 2·x1, and is undone so.
        let integral = presolved(Self.pairModel(1, 2.0000000004, 4, integer: [0, 1]))
        let whole = integral.expandPrimal([1])
        #expect(whole == [2, 1], "\(whole)")
        let miss = Self.pairModel(1, 2.0000000004, 4, integer: [0, 1]).maxViolation(at: whole).rows
        #expect(miss > 0 && miss <= 1e-7, "\(miss)")

        // The chain x0 = 4 − x1, x1 = 6 − x2: x1 first, then x0 from it.
        let chain = presolved(
            denseLP(
                rows: [[1, 1, 0, 0], [0, 1, 1, 0], [1, 0, 1, 1]], rl: [4, 6, -inf], ru: [4, 6, 10], c: [1, 2, 3, 0],
                xl: [0, 0, 0, 0], xu: [10, 10, 10, 10]))
        #expect(chain.expandPrimal([3, 1]) == [1, 3, 3, 1])
        #expect(chain.expandPrimalRay([1, 0]) == [1, -1, 1, 0])
        #expect(chain.reducePrimal([1, 3, 3, 1]) == [3, 1])
    }

    /// A column that P6 or P5 takes from a row a doubleton equation has rewritten is undone
    /// from the row as it was then, not from the compiled row.
    ///
    ///     row 0:  x0 + 2·x1           = 4      x0 = 4 − 2·x1 leaves
    ///     row 1:  x0        + x2 + f  = 10     →  −2·x1 + x2 + f = 6
    ///     row 2:        x1  + x2      ≤ 8
    ///
    /// Then f leaves with row 1, as a free column singleton (f = 6 + 2·x1 − x2) or as a
    /// slack (the row becomes a range). The compiled row 1 has no entry of x1.
    @Test func aColumnTakenFromARewrittenRowIsUndoneFromTheRowAsItWas() {
        func model(_ lower: Double, _ upper: Double, cost: Double, x2Upper: Double) -> CompiledLP {
            denseLP(
                rows: [[1, 2, 0, 0], [1, 0, 1, 1], [0, 1, 1, 0]], rl: [4, 10, -inf], ru: [4, 10, 8], c: [0, 0, 0, cost],
                xl: [0, 0, 0, lower], xu: [2, 5, x2Upper, upper])
        }
        // P6, a free column, and one whose bounds its row implies: f in [4.5, 100], and
        // over x1 in [1, 2], x2 in [0, 3] the rewritten row gives f in [5, 10]. (The
        // compiled row without x0 would give 6 − x2 in [3, 6], which 4.5 is not below.)
        for (lower, upper) in [(-inf, inf), (4.5, 100.0)] {
            let lp = model(lower, upper, cost: 1, x2Upper: 3)
            var ws = Self.doubletonWorkspace(lp)
            #expect(ws.doubletonEquations() == nil)
            ws.freeColumnSingletons()
            #expect(ws.statistics.fired(.doubletonEquations) == 1 && ws.statistics.fired(.freeColumnSingletons) == 1)
            #expect(ws.impliedFreePromisesHold(), "f in [\(lower), \(upper)]")
            let pre = ws.assemble()
            #expect(pre.columnOrigin == [1, 2])
            let back = pre.expandPrimal([1.5, 2])
            #expect(back == [1, 1.5, 2, 7], "\(back)")
            #expect(Self.holdsExactly(lp, at: back))
        }
        // P5: the slack s in [0, 5] of the equation, taken after the doubleton and before.
        for slackFirst in [false, true] {
            let lp = model(0, 5, cost: 0, x2Upper: 10)
            var ws = Self.doubletonWorkspace(lp)
            if slackFirst { #expect(ws.slackColumns() == nil) }
            #expect(ws.doubletonEquations() == nil)
            if !slackFirst { #expect(ws.slackColumns() == nil) }
            #expect(ws.statistics.fired(.doubletonEquations) == 1 && ws.statistics.fired(.slackColumns) == 1)
            // The row as a range of what is left: 1 ≤ −2·x1 + x2 ≤ 6.
            #expect(Self.activeEntries(ws, row: 1) == [[2, 1], [1, -2]] && ws.rl[1] == 1 && ws.ru[1] == 6)
            let pre = ws.assemble()
            let back = pre.expandPrimal([1.5, 5])
            #expect(back == [1, 1.5, 5, 4], "slack first \(slackFirst): \(back)")
            #expect(Self.holdsExactly(lp, at: back), "slack first \(slackFirst)")
        }
    }

    /// The reduced problem has the model's optimum (D5), by enumeration on 100 small
    /// pure-integer models (3 to 5 columns in [0, 3], an equation ±x0 + a·x1 = b and 1 to
    /// 3 other rows, feasible by a planted point; half of them maximize): under the
    /// doubleton rule alone and beside the rules of v0.1, the optimum of the reduced
    /// problem is the model's, and its optimal point, expanded, is a whole point of the
    /// model with that objective.
    @Test func theReducedProblemHasTheModelsOptimumOnSmallIntegerModels() {
        var firedAlone = 0
        var firedBeside = 0
        var solved = 0
        for seed in 1...100 {
            var generator = SeededGenerator(seed: 0x0D0B_0006 &+ UInt64(seed))
            let n = Int.random(in: 3...5, using: &generator)
            let m = Int.random(in: 2...4, using: &generator)
            func whole(_ range: ClosedRange<Int>) -> Double { Double(Int.random(in: range, using: &generator)) }
            func signed(_ range: ClosedRange<Int>) -> Double { whole(range) * (Bool.random(using: &generator) ? 1 : -1) }
            var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
            rows[0][0] = signed(1...1)
            rows[0][1] = signed(1...3)
            for r in 1..<m {
                for _ in 0..<Int.random(in: 2...3, using: &generator) {
                    rows[r][Int.random(in: 0..<n, using: &generator)] = signed(1...3)
                }
            }
            let point = (0..<n).map { _ in whole(0...3) }
            var rl: [Double] = []
            var ru: [Double] = []
            for r in 0..<m {
                let activity = zip(rows[r], point).reduce(0) { $0 + $1.0 * $1.1 }
                ru.append(r == 0 ? activity : activity + whole(0...2))
                rl.append(r == 0 ? activity : (Bool.random(using: &generator) ? -inf : activity - whole(0...2)))
            }
            let lp = denseLP(
                rows: rows, rl: rl, ru: ru, c: (0..<n).map { _ in signed(0...4) },
                xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 3, count: n), c0: signed(0...3),
                sense: seed % 2 == 0 ? .minimize : .maximize, integer: (0..<n).map { Int32($0) })
            guard let before = IntegerEnumeration.optimum(of: lp) else {
                Issue.record("seed \(seed): the model has its planted point and no optimum")
                continue
            }
            for (index, rules) in [Rules.doubletonEquations, Rules.v01.union(.doubletonEquations)].enumerated() {
                let pre = Self.reduceMILP(lp, rules: rules)
                if case .infeasible(let reason) = pre.outcome {
                    Issue.record("seed \(seed), rules \(index): infeasible, \(reason)")
                    continue
                }
                let count = pre.statistics.fired(.doubletonEquations)
                if index == 0 {
                    firedAlone += count
                    #expect(count >= 1, "seed \(seed): the rule did not fire")
                } else {
                    firedBeside += count
                }
                var after: (objective: Double, point: [Double])?
                if pre.reduced.n == 0 {
                    solved += 1
                    after = (pre.reduced.objective(at: []), [])
                } else {
                    after = IntegerEnumeration.optimum(of: pre.reduced)
                }
                guard let after else {
                    Issue.record("seed \(seed), rules \(index): the reduced problem has no point")
                    continue
                }
                #expect(abs(after.objective - before.objective) <= 1e-9, "seed \(seed), rules \(index): \(after.objective), \(before.objective)")
                let back = pre.expandPrimal(after.point)
                #expect(Self.holdsExactly(lp, at: back), "seed \(seed), rules \(index): \(back)")
                #expect(back == back.map { $0.rounded() }, "seed \(seed), rules \(index): \(back)")
                #expect(abs(lp.objective(at: back) - before.objective) <= 1e-9, "seed \(seed), rules \(index): \(back)")
            }
        }
        print(
            "MPR-03.6 optimum by enumeration: \(firedAlone) doubletons under the rule alone, \(firedBeside) beside"
                + " the rules of v0.1; \(solved) runs left no column")
        #expect(firedAlone >= 100 && firedBeside > 0)
    }

    /// The rule in the pass. A whole run of mode `.reduceMILP` under `Rules.milp` takes the
    /// doubleton of `D5_example` with its second row at 3 in place of 10 (at 10 that row
    /// cannot bind, P2 removes it, and x0 is then a column singleton that P6 takes with the
    /// equation), and gives the model's optimum back, (0, 2, 0) with the objective 7. Its
    /// place is after P6: an equation of a free column singleton and one
    /// other column is P6's (the doubleton rule would have taken the same column had it
    /// come first). And the modes that are not `.reduceMILP` do under `Rules.milp` what
    /// they do under `Rules.all`, bit for bit.
    @Test func theDoubletonRuleRunsInThePassAfterP6() {
        let lp = denseLP(
            rows: [[1, 2, 0], [1, 1, 1], [0, 1, -1]], rl: [4, -inf, -3], ru: [4, 3, inf], c: [3, 1, 2],
            xl: [0, 0, 0], xu: [2, 5, inf], c0: 5)
        let pre = Self.reduceMILP(lp, rules: .milp)
        #expect(pre.statistics.fired(.doubletonEquations) == 1, "\(pre.statistics)")
        #expect(!pre.columnOrigin.contains(0) && !pre.rowOrigin.contains(0))
        // What is left has x1 at 2 and x2 at 0 as its best point, whatever the other rules
        // removed of it.
        var best: [Double] = []
        for origin in pre.columnOrigin { best.append(origin == 1 ? 2 : 0) }
        let back = pre.expandPrimal(best)
        #expect(back == [0, 2, 0], "\(back)")
        #expect(lp.objective(at: back) == 7 && pre.reduced.objective(at: best) == 7)
        #expect(pre.hasDualPostsolve == false)

        // f + 2·x1 = 4 with f free and in no other row: P6 takes f and the row.
        let free = denseLP(
            rows: [[1, 2, 0], [0, 1, 1]], rl: [4, -inf], ru: [4, 8], c: [1, 1, 1], xl: [-inf, 0, 0], xu: [inf, 5, 5])
        let order = Self.reduceMILP(free, rules: [.freeColumnSingletons, .doubletonEquations])
        #expect(order.statistics.fired(.freeColumnSingletons) == 1 && order.statistics.fired(.doubletonEquations) == 0)
        // The control: without P6 the doubleton rule takes the same column.
        let alone = Self.reduceMILP(free, rules: [.doubletonEquations])
        #expect(alone.statistics.fired(.doubletonEquations) == 1 && !alone.columnOrigin.contains(0))

        // A linear program, and the search's default root presolve: as before.
        for mode in [Presolve.Mode.full, .boundsOnly] {
            for model in [lp, free, Self.pairModel(3, 5, 2, others0: 2, others1: 3)] {
                let named = Presolve.run(model, mode: mode, options: .init(rules: .milp))
                let plain = Presolve.run(model, mode: mode, options: .init(rules: .all))
                #expect(Self.sameBits(named, plain), "\(mode)")
                #expect(named.statistics.fired(.doubletonEquations) == 0)
            }
        }
    }
}
