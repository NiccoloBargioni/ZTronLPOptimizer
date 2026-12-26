// Ends that a row gives a continuous column in mode `.reduceMILP` (M1 and the singleton
// rows): no further in than the row's numbers give them exactly, the repair of
// `aChainOfFreeColumnSingletonsKeepsTheOptimum` (`DoubletonRepairFindingTests`). Here: that
// nothing healthy moves, and the defect in its other forms.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite struct OutwardEndsTests {
    typealias Rules = Presolve.Options.Rules

    static func workspace(_ lp: CompiledLP, _ mode: Presolve.Mode, rules: Rules = [.boundTightening]) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules))
    }

    /// The end M1 writes is not inside the exact one, whatever the signs, and at most a few
    /// units in the last place of the row's terms outside it. The exact end is judged by exact
    /// sums of doubles: `a·x + rest` against the side.
    @Test func anEndIsNeverInsideTheExactOne() throws {
        var g = SeededGenerator(seed: 2312)
        var inside = 0, moved = 0, written = 0
        for _ in 0..<4_000 {
            let w = (0..<3).map { _ in (g.chance(0.5) ? 1 : -1) * pow2(g.integer(in: -6...6)) * g.uniform(in: 1...2) }
            let lower = (0..<3).map { _ in g.uniform(in: -10...10) }
            let upper = lower.map { $0 + g.uniform(in: 0...10) }
            let sides = [g.uniform(in: -100...100), g.uniform(in: -100...100)].sorted()
            // Column 0 has no bound of its own, so both ends are written.
            let lp = denseLP(
                rows: [w], rl: [sides[0]], ru: [sides[1]], c: [0, 0, 0], xl: [-inf, lower[1], lower[2]],
                xu: [inf, upper[1], upper[2]])
            var plain = Self.workspace(lp, .boundsOnly), outward = Self.workspace(lp, .reduceMILP)
            #expect(plain.tighten(row: 0, column: 0) == 2 && outward.tighten(row: 0, column: 0) == 2)
            for isLower in [true, false] {
                let x = isLower ? outward.xl[0] : outward.xu[0], before = isLower ? plain.xl[0] : plain.xu[0]
                // The upper side of the row bounds x from above for a > 0.
                let fromUpperSide = (w[0] > 0) != isLower
                func sum(at x: Double) -> ImpliedFreeChainTests.ExactParts {
                    var exact = ImpliedFreeChainTests.ExactParts()
                    exact.add(product: w[0], x)
                    for k in 1...2 { exact.add(product: w[k], (w[k] > 0) == fromUpperSide ? lower[k] : upper[k]) }
                    exact.add(-(fromUpperSide ? sides[1] : sides[0]))
                    return exact
                }
                // Outside or on it: a·x + rest ≥ ru, or ≤ rl.
                #expect((fromUpperSide ? 1 : -1) * sum(at: x).sign >= 0)
                if (fromUpperSide ? 1 : -1) * sum(at: before).sign < 0 { inside += 1 }
                if x != before { moved += 1 }
                written += 1
                #expect(isLower ? x <= before : x >= before)
                // No further out than a few units in the last place of the row's terms.
                let terms = (1...2).reduce(abs(fromUpperSide ? sides[1] : sides[0])) {
                    $0 + abs(w[$1] * ((w[$1] > 0) == fromUpperSide ? lower[$1] : upper[$1]))
                }
                #expect(abs(x - before) <= 4 * terms.ulp / abs(w[0]) + 4 * before.ulp)
            }
        }
        print("outward ends: \(written) written, \(inside) plain ones inside the exact end, \(moved) moved")
        #expect(inside > 0 && moved < written)
    }

    /// The healthy case: numbers that the two operations do not round (integers and halves,
    /// entries that are powers of two) give the ends they gave before, bit for bit.
    @Test func exactNumbersGiveTheEndsTheyGaveBefore() {
        var g = SeededGenerator(seed: 2313)
        for _ in 0..<2_000 {
            let w = (0..<3).map { _ in (g.chance(0.5) ? 1 : -1) * pow2(g.integer(in: -3...3)) }
            let lower = (0..<3).map { _ in Double(g.integer(in: -20...20)) / 2 }
            let upper = lower.map { $0 + Double(g.integer(in: 0...20)) }
            let sides = [Double(g.integer(in: -99...99)), Double(g.integer(in: -99...99))].sorted()
            let lp = denseLP(
                rows: [w], rl: [sides[0]], ru: [sides[1]], c: [0, 0, 0], xl: [-inf, lower[1], lower[2]],
                xu: [inf, upper[1], upper[2]])
            var plain = Self.workspace(lp, .boundsOnly), outward = Self.workspace(lp, .reduceMILP)
            #expect(plain.tighten(row: 0, column: 0) == outward.tighten(row: 0, column: 0))
            #expect(plain.xl[0] == outward.xl[0] && plain.xu[0] == outward.xu[0])
        }
    }

    /// The healthy case: `3·x + y ≤ 0.9` with y ≥ 0 gives x ≤ 0.3, the lower bound x has. The
    /// exact end is a unit in the last place above 0.3; the column is fixed all the same, at
    /// its own bound, and leaves.
    @Test func aColumnWhoseTwoEndsMeetIsStillFixed() {
        let lp = denseLP(rows: [[3, 1]], rl: [-inf], ru: [0.9], c: [1, 1], xl: [0.3, 0], xu: [5, 9])
        var ws = Self.workspace(lp, .reduceMILP, rules: [.boundTightening, .fixedColumns])
        // 0.9 − 3·0.3 in doubles taken exactly: the end is above 0.3, and 0.3 is its double.
        #expect(0.9 / 3 == 0.3 && (0.9).addingProduct(-3, 0.3) > 0)
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl[0] == 0.3 && ws.xu[0] == 0.3)
        #expect(ws.fixedColumns() == nil && !ws.columnActive[0])
        // A singleton row that does so: 3·x ≤ 0.9.
        let single = denseLP(rows: [[3]], rl: [-inf], ru: [0.9], c: [1], xl: [0.3], xu: [5])
        var other = Self.workspace(single, .reduceMILP, rules: [.singletonRows])
        #expect(other.singletonRows() == nil && other.xl[0] == 0.3 && other.xu[0] == 0.3 && !other.rowActive[0])
        // … and an equation fixes its column at the plain quotient.
        let equation = denseLP(rows: [[3]], rl: [1], ru: [1], c: [1], xl: [0], xu: [5])
        var fixed = Self.workspace(equation, .reduceMILP, rules: [.singletonRows])
        #expect(fixed.singletonRows() == nil && fixed.xl[0] == 1.0 / 3 && fixed.xu[0] == 1.0 / 3)
    }

    /// The two sides of a singleton row: `3·x ≤ 1` gives the double below 1/3 in mode `.full`,
    /// as always, and the one above it where the row may hand an end back that M1 took from it
    /// (mode `.reduceMILP` with M1, once an end has been computed); the column keeps an own
    /// end that is as good.
    @Test func aSingletonRowsEndIsNotInsideTheExactOne() {
        func upper(_ mode: Presolve.Mode, own: Double, computed: Bool = true, rules: Rules = [.singletonRows, .boundTightening]) -> Double {
            let lp = denseLP(rows: [[3]], rl: [-inf], ru: [1], c: [1], xl: [0], xu: [own])
            var ws = Self.workspace(lp, mode, rules: rules)
            ws.handsOnComputedEnds = computed
            #expect(ws.singletonRows() == nil && !ws.rowActive[0])
            return ws.xu[0]
        }
        let third = 1.0 / 3                                             // below 1/3
        #expect(upper(.full, own: 5) == third)
        #expect(upper(.reduceMILP, own: 5, computed: false) == third && upper(.reduceMILP, own: 5, rules: [.singletonRows]) == third)
        #expect(upper(.reduceMILP, own: 5) > third && upper(.reduceMILP, own: 5) <= third.nextUp.nextUp)
        #expect(upper(.reduceMILP, own: third.nextUp) == third.nextUp)
        #expect(upper(.reduceMILP, own: 0.25) == 0.25)
    }

    /// An unknown rounding of the row's side (a product that overflowed) gives no end, and the
    /// column keeps the bound it has.
    @Test func aSideThatIsNotKnownGivesNoEnd() {
        #expect(PresolveWorkspace.movedOutward(1, remainder: 0, rounding: .infinity, coefficient: 2, up: true) == .infinity)
        #expect(PresolveWorkspace.movedOutward(1, remainder: 0, rounding: .infinity, coefficient: -2, up: false) == -.infinity)
        #expect(PresolveWorkspace.movedOutward(1, remainder: 0, rounding: 0, coefficient: 2, up: true) == 1)
        #expect(PresolveWorkspace.movedOutward(1, remainder: 0, rounding: 1, coefficient: 2, up: true) > 1.5)
        #expect(PresolveWorkspace.movedOutward(1, remainder: 0, rounding: 1, coefficient: 2, up: false) < 0.5)
    }

    /// The defect in its other form: with rule P6 off, the slacks of P5 and the singleton rows
    /// climbed the finding's chain in its place, from an end of x_15 that M1 had rounded
    /// inward, and x_0 ≥ 0 became x_0 ≥ 178.
    @Test func theSlacksOfAChainHandBackNoTighterEnd() throws {
        let lp = DoubletonRepairFindingTests.chain()
        let rules = Rules.milp.subtracting([.doubletonEquations, .freeColumnSingletons])
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
        #expect(pre.statistics.fired(.slackColumns) >= 5)
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
            Issue.record("the reduced problem has no optimum: \(pre.outcome), \(pre.reduced.n) columns")
            return
        }
        #expect(lp.internalObjective(at: pre.expandPrimal(point)) <= -2.4714285714 + 1e-6)
    }

    /// `a = 2·b` (row 0), `b = y + w − miss` (row 1), the pair beside z in `a − 2·b + z ≤ 3` and y,
    /// w and z in `y + 2·w + z ≤ 3.5`; a in [0, 2], b in [0, 1], y and w in [0, 0.5]: minimize
    /// b + y + 1.5·w − z. The equation of row 0 puts b in the place of a, and b is then in row 1
    /// alone, with bounds the row implies to `miss` and a cost (without one it is rule P5's).
    static func pairBehindAFreeColumn(miss: Double) -> CompiledLP {
        denseLP(
            rows: [[1, -2, 0, 0, 0], [0, 1, -1, -1, 0], [1, -2, 0, 0, 1], [0, 0, 1, 2, 1]], rl: [0, -miss, -inf, -inf],
            ru: [0, -miss, 3, 3.5], c: [0, 1, 1, 1.5, -1], xl: [0, 0, 0, 0, 0], xu: [2, 1, 0.5, 0.5, 10])
    }

    /// The defect between two rules: b may miss its bound by 9e-8 for itself, and a, which it
    /// stands for, would miss its own by twice that. Rule P6 leaves b where it is.
    @Test func whatAColumnStandsForThroughAnEquationCountsForRuleP6() throws {
        let lp = Self.pairBehindAFreeColumn(miss: 0.9e-7)
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(pre.statistics.fired(.doubletonEquations) == 1 && pre.statistics.fired(.freeColumnSingletons) == 0)
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
            Issue.record("no optimum: \(pre.outcome)")
            return
        }
        let violation = lp.maxViolation(at: pre.expandPrimal(point))
        #expect(violation.bounds <= 1.001e-7 && violation.rows <= 1e-9, "\(violation)")
    }

    /// Its healthy twin: with 4e-8 a is out by 8e-8, within the tolerance, and both leave.
    @Test func aPairWithinTheToleranceStillLeaves() throws {
        let lp = Self.pairBehindAFreeColumn(miss: 4e-8)
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(pre.statistics.fired(.doubletonEquations) == 1 && pre.statistics.fired(.freeColumnSingletons) == 1)
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
            Issue.record("no optimum: \(pre.outcome)")
            return
        }
        #expect(lp.maxViolation(at: pre.expandPrimal(point)).bounds <= 1.001e-7)
    }

    private func pow2(_ k: Int) -> Double { Double(sign: .plus, exponent: k, significand: 1) }
}
