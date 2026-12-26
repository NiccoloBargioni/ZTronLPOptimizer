// What rule P6 and the doubleton equations do to a cost they write anew: the rounding of the
// update is measured and carried (`CostLoss`), and the step is not made where it could change
// the answer. The repair of
// `ReviewMPR02LPFindingTests/theDefaultSolveAnswersTheOptimumOfAFreeSingletonWithALargeCost`
// (§13.17 item 59 (j)); here: that nothing healthy is refused, and the defect in its other forms.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite struct CostLossTests {
    typealias Rules = Presolve.Options.Rules

    /// min big·z + c1·x1 + c2·x2 over z + a·x1 + b·x2 = 1 and x1 + x2 ≤ 1, z free, x1 and x2 in
    /// [0, 1]: rule P6 can take z and row 0.
    static func twin(big: Double, c1: Double, c2: Double, a: Double = 1, b: Double = 1, upper: Double = 1) -> CompiledLP {
        denseLP(
            rows: [[1, a, b], [0, 1, 1]], rl: [1, -inf], ru: [1, 1], c: [big, c1, c2], xl: [-inf, 0, 0], xu: [inf, upper, upper])
    }

    /// The value on the model of the reduced problem's optimum.
    static func answer(_ lp: CompiledLP, _ pre: Presolve) -> Double? {
        if pre.reduced.n == 0 { return lp.internalObjective(at: pre.expandPrimal([])) }
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else { return nil }
        return lp.internalObjective(at: pre.expandPrimal(point))
    }

    /// The healthy case: beside 0.30 and 0.29 a product of up to 1e9 leaves both costs to 6e-8,
    /// less than an engine's own tolerance on a reduced cost, and the column leaves as before.
    @Test(arguments: [1, 1e3, 1e6, 1e9]) func aCostThatSurvivesItsUpdateIsNoReasonToKeepAColumn(big: Double) throws {
        let lp = Self.twin(big: big, c1: 0.30, c2: 0.29)
        let pre = Presolve.run(lp)
        #expect(pre.statistics.fired(.freeColumnSingletons) == 1)
        #expect(abs(try #require(Self.answer(lp, pre)) - 0.29) <= 2e-7)
    }

    /// The healthy case at any size: costs that the update keeps to the last digit (0.5 and
    /// 0.25 beside 1e14), columns that have no cost of their own to lose, costs of the size of
    /// the product, and a column that cannot move far enough for the loss to count.
    @Test func whereNothingIsLostTheColumnLeavesWhateverItsCost() throws {
        for (label, lp, value) in [
            ("exact", Self.twin(big: 1e14, c1: 0.5, c2: 0.25), 0.25),
            ("no cost", Self.twin(big: 1e14, c1: 0, c2: 0, a: 3, b: 0.1), nil),
            ("large costs", Self.twin(big: 1e14, c1: 3e14 / 7, c2: 2e14 / 7), nil),
            ("no range", Self.twin(big: 1e14, c1: 0.30, c2: 0.29, upper: 1e-9), nil),
        ] as [(String, CompiledLP, Double?)] {
            let pre = Presolve.run(lp)
            #expect(pre.statistics.fired(.freeColumnSingletons) == 1, "\(label)")
            if let value { #expect(try #require(Self.answer(lp, pre)) == value, "\(label)") }
        }
    }

    /// The defect: from 1e10 on the two costs become one number, or numbers further off than
    /// their distance. The column stays with its row and the optimum is the cheaper one,
    /// whichever of the two that is.
    @Test(arguments: [(1e14, 0.29), (1e13, 0.2995), (1e12, 0.29995), (1e11, 0.29999), (1e10, 0.299999)])
    func aCostThatTheUpdateWouldLoseKeepsTheColumn(big: Double, cheap: Double) throws {
        for lp in [Self.twin(big: big, c1: 0.30, c2: cheap), Self.twin(big: big, c1: cheap, c2: 0.30)] {
            let pre = Presolve.run(lp)
            #expect(pre.statistics.fired(.freeColumnSingletons) == 0)
            #expect(abs(try #require(Self.answer(lp, pre)) - cheap) <= 1e-9)
        }
    }

    /// The defect over several steps: each of eight free columns of cost 1e9 / 3 rounds x1's cost
    /// by less than the tolerance, and together they are beyond it. What an update rounded is
    /// carried, and the steps end where the sum would be too much.
    @Test func theLossesOfSeveralUpdatesAddUp() throws {
        let k = 8
        var rows: [[Double]] = [], c = [Double](repeating: 1e9 / 3, count: k)
        for i in 0..<k {
            var row = [Double](repeating: 0, count: k + 2)
            (row[i], row[k], row[k + 1]) = (1, 1, 1)
            rows.append(row)
        }
        rows.append([Double](repeating: 0, count: k) + [1, 1])
        c += [0.30, 0.29]
        let lp = denseLP(
            rows: rows, rl: [Double](repeating: 1, count: k) + [-inf], ru: [Double](repeating: 1, count: k) + [1], c: c,
            xl: [Double](repeating: -inf, count: k) + [0, 0], xu: [Double](repeating: inf, count: k) + [1, 1])
        let pre = Presolve.run(lp)
        let taken = pre.statistics.fired(.freeColumnSingletons)
        #expect(taken >= 1 && taken < k)
        // The two costs less what the taken columns moved into them, exactly.
        for (position, origin) in pre.columnOrigin.enumerated() where Int(origin) >= k {
            var exact = ImpliedFreeChainTests.ExactParts()
            exact.add(c[Int(origin)])
            for _ in 0..<taken { exact.add(-(1e9 / 3)) }
            exact.add(-pre.reduced.c[position])
            #expect(exact.magnitude <= 1e-7)
        }
    }

    /// The defect along a chain: the cost of y comes out as 0 (1e9/3 less 1e9/3), and is known to
    /// 2e-8 only, the error of that quotient. Row 1 would put 1e5 times as much, 0.002, into
    /// the costs 0.300 and 0.301 of x1 and x2, whose order it changes. A cost of 0 with an
    /// error is no cost of 0.
    @Test func aCostThatCameOutAsZeroIsStillKnownToItsRoundingOnly() {
        let lp = denseLP(
            rows: [[3, 1, 0, 0], [0, 1, 1e5, -1e5], [0, 0, 1, 1]], rl: [0, 0, 1], ru: [0, 0, 1], c: [1e9, 1e9 / 3, 0.300, 0.301],
            xl: [-inf, -inf, 0, 0], xu: [inf, inf, 1, 1])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.freeColumnSingletons]))
        workspace.freeColumnSingletons()
        #expect(!workspace.columnActive[0] && workspace.c[1] == 0)
        let error = workspace.costLosses[1]?.error ?? 0
        #expect(error >= 1.98e-8 && error <= 1.99e-8, "\(error)")
        workspace.freeColumnSingletons()
        #expect(workspace.columnActive[1] && workspace.c[2] == 0.300 && workspace.c[3] == 0.301)
    }

    /// The same through the doubleton equations: `z + x1 = 1` and `w + x2 = 1` with costs of 1e14
    /// on z and w put them into the costs of x1 and x2, 0.30 and 0.29, over x1 + x2 ≤ 2.
    @Test func aDoubletonEquationKeepsTheDigitsOfTheOtherCostToo() throws {
        for (c1, c2) in [(0.30, 0.29), (0.29, 0.30)] {
            let lp = denseLP(
                rows: [[1, 0, 1, 0], [0, 1, 0, 1], [0, 0, 1, 1]], rl: [1, 1, -inf], ru: [1, 1, 2],
                c: [1e14, 1e14, c1, c2], xl: [-5, -5, 0, 0], xu: [5, 5, 6, 6])
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            #expect(abs(try #require(Self.answer(lp, pre)) - 0.58) <= 1e-9, "\(c1), \(c2)")
            // With costs of 1e3 the two equations are taken.
            let healthy = denseLP(
                rows: [[1, 0, 1, 0], [0, 1, 0, 1], [0, 0, 1, 1]], rl: [1, 1, -inf], ru: [1, 1, 2],
                c: [1e3, 1e3, c1, c2], xl: [-5, -5, 0, 0], xu: [5, 5, 6, 6])
            let taken = Presolve.run(healthy, mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
            #expect(taken.statistics.fired(.doubletonEquations) == 2)
        }
    }

    /// What is measured is no less than what was lost: on random equations with free columns of
    /// every size of cost, each cost of the reduced problem against the exact one, over the
    /// steps as they were made (`error_after_an_update`), and the limit of the rule on top.
    @Test func theMeasuredLossIsNoLessThanTheTrueOne() throws {
        var g = SeededGenerator(seed: 5910)
        var taken = 0, refused = 0
        for _ in 0..<2_000 {
            let free = g.integer(in: 1...3), others = g.integer(in: 2...4), n = free + others
            var rows: [[Double]] = []
            for i in 0..<free {
                var row = [Double](repeating: 0, count: n)
                row[i] = (g.chance(0.5) ? 1 : -1) * (g.chance(0.3) ? 1 : (g.uniform(in: 0.1...9) * 100).rounded() / 100)
                for j in free..<n where g.chance(0.8) { row[j] = (g.uniform(in: -9...9) * 100).rounded() / 100 }
                rows.append(row)
            }
            var last = [Double](repeating: 0, count: n)
            for j in free..<n { last[j] = 1 }
            rows.append(last)
            let c = (0..<n).map { j in
                (g.chance(0.5) ? 1.0 : -1) * (g.uniform(in: 0...9) * 100).rounded() / 100 * (j < free ? pow10(g.integer(in: 0...13)) : 1)
            }
            let lp = denseLP(
                rows: rows, rl: [Double](repeating: 1, count: free) + [-inf], ru: [Double](repeating: 1, count: free) + [3], c: c,
                xl: [Double](repeating: -inf, count: free) + [Double](repeating: 0, count: others),
                xu: [Double](repeating: inf, count: free) + [Double](repeating: 2, count: others))
            var ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.freeColumnSingletons]))
            ws.freeColumnSingletons()
            let gone = (0..<free).filter { !ws.columnActive[$0] }
            taken += gone.count
            refused += free - gone.count
            for k in free..<n {
                let loss = ws.costLosses[k] ?? PresolveWorkspace.CostLoss()
                // c_k less Σ c_j·a_ik/a_ij: the quotient is not a double, so the claim is tested
                // times the product of the a_ij, as an exact sum with two divisions left out:
                // for one free column only.
                guard gone.count == 1, let j = gone.first else { continue }
                var exact = ImpliedFreeChainTests.ExactParts()
                exact.add(product: c[k], rows[j][j])
                exact.add(product: -c[j], rows[j][k])
                exact.add(product: -ws.c[k], rows[j][j])
                #expect(exact.magnitude <= loss.error * abs(rows[j][j]) * (1 + 1e-12))
                #expect(loss.error * 1 <= 1e-7 * max(1, loss.smallest))
            }
        }
        #expect(taken > 500 && refused > 100, "\(taken) taken, \(refused) refused")
    }

    private func pow10(_ k: Int) -> Double { (0..<k).reduce(1.0) { value, _ in value * 10 } }
}
