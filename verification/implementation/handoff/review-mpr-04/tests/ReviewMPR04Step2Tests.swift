// Review of step MPR-04.2 (the dual of a doubleton equation where the kept column rests on
// an end the removed column supplied). One suite of findings, red on the tree as it stands,
// and one of confirmations. Uses `PresolveTests.doubletonModel`, `doubletonAlone`,
// `doubletonSteps` and `fixedCase` of `PresolveTests+Doubleton.swift`.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

/// The largest reduced cost or row dual that has no bound to lean on: |d_j| where x_j is not
/// on the bound of its sign, |y_i| the same for the row. The absolute number, not the least
/// of it and the distance (`optimalityViolation` takes that).
private func wrongSign(_ lp: CompiledLP, x: [Double], y: [Double], near: Double = 1e-9) -> Double {
    let d = lp.reducedCosts(forDuals: y)
    let activity = lp.rowActivity(x)
    var worst = 0.0
    for j in 0..<lp.n {
        if d[j] > 0 && abs(x[j] - lp.xl[j]) > near { worst = max(worst, d[j]) }
        if d[j] < 0 && abs(x[j] - lp.xu[j]) > near { worst = max(worst, -d[j]) }
    }
    for i in 0..<lp.m {
        if y[i] > 0 && abs(activity[i] - lp.rl[i]) > near { worst = max(worst, y[i]) }
        if y[i] < 0 && abs(activity[i] - lp.ru[i]) > near { worst = max(worst, -y[i]) }
    }
    return worst
}

/// A model with one doubleton equation and an optimal pair, all numbers exact in doubles
/// (whole numbers, entries of the equation powers of two). Column 0 is the one that leaves.
private struct Pair {
    var lp: CompiledLP
    var x: [Double]
    /// The duals of rows 1 to 3 (those of the reduced problem).
    var y: [Double]
    var reducedCost: Double
    var ratio: Double
    var onLower: Bool
    var onUpper: Bool
    var fromRemoved: Bool

    /// Pair `seed`. `noise` is added to the cost of the kept column, so to its reduced cost.
    static func make(_ seed: UInt64, noise: Double = 0, degenerate: Bool? = nil) -> Pair {
        var g = SeededGenerator(seed: seed)
        func whole(_ range: ClosedRange<Int>) -> Double { Double(Int.random(in: range, using: &g)) }
        let aj = [1.0, -1, 2, -2, 0.5, -0.5].randomElement(using: &g)!
        let ak = [1.0, -1, 2, -2, 4, -4, 0.5, -0.5, 64, -64, 0.015625, -0.015625].randomElement(using: &g)!
        let q = ak / aj
        // x_j on its lower bound, on its upper one or inside; one side sometimes missing.
        let xj = whole(-5...5)
        let placeJ = Int.random(in: 0...2, using: &g)
        var lj = placeJ == 0 ? xj : xj - whole(1...6)
        var uj = placeJ == 1 ? xj : xj + whole(1...6)
        if placeJ != 0 && Int.random(in: 0..<5, using: &g) == 0 { lj = -inf }
        if placeJ != 1 && Int.random(in: 0..<5, using: &g) == 0 { uj = inf }
        let xk = whole(-5...5)
        let placeK = Int.random(in: 0...3, using: &g)
        let lk = placeK == 0 ? xk : xk - whole(1...600)
        let uk = placeK == 1 ? xk : xk + whole(1...600)
        // The box after the step, by hand: x_k = x_k* + (x_j* − x_j)/q.
        let atLj = xk + (xj - lj) / q
        let atUj = xk + (xj - uj) / q
        let endL = q > 0 ? atUj : atLj
        let endU = q > 0 ? atLj : atUj
        let onLower = max(lk, endL) == xk
        let onUpper = min(uk, endU) == xk
        let size = (degenerate ?? (Int.random(in: 0..<3, using: &g) == 0)) ? 0 : whole(1...5)
        var target = 0.0
        if onLower && onUpper { target = Bool.random(using: &g) ? size : -size }
        else if onLower { target = size }
        else if onUpper { target = -size }
        let fromRemoved = target > 0 ? endL > lk : target < 0 ? endU < uk : false
        // The other rows and two more columns.
        var rows = [[aj, ak, 0, 0]]
        var rl = [aj * xj + ak * xk]
        var ru = rl
        var x = [xj, xk]
        var xl = [lj, lk]
        var xu = [uj, uk]
        for _ in 0..<2 {
            let value = whole(-5...5)
            x.append(value)
            let place = Int.random(in: 0...2, using: &g)
            xl.append(place == 0 ? value : value - whole(1...6))
            xu.append(place == 1 ? value : value + whole(1...6))
        }
        var y: [Double] = []
        for r in 0..<3 {
            var row = [0.0, 0, 0, 0]
            if r == 0 || (r == 1 && Bool.random(using: &g)) { row[0] = whole(1...3) }
            row[1] = whole(1...3) * (Bool.random(using: &g) ? 1 : -1)
            row[2] = whole(-3...3)
            row[3] = whole(-3...3)
            let activity = row[0] * x[0] + row[1] * x[1] + row[2] * x[2] + row[3] * x[3]
            let dual = whole(-3...3)
            y.append(dual)
            rows.append(row)
            rl.append(dual > 0 ? activity : -inf)
            ru.append(dual < 0 ? activity : (dual > 0 ? inf : activity + whole(0...4)))
        }
        let cj = whole(-9...9)
        var c = [cj, target + q * cj, 0, 0]
        for r in 0..<3 { c[1] += (rows[r + 1][1] - q * rows[r + 1][0]) * y[r] }
        c[1] += noise
        for j in 2..<4 {
            var d = whole(0...4)
            if x[j] == xl[j] { } else if x[j] == xu[j] { d = -d } else { d = 0 }
            c[j] = d
            for r in 0..<3 { c[j] += rows[r + 1][j] * y[r] }
        }
        return Pair(
            lp: denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu), x: x, y: y,
            reducedCost: target, ratio: q, onLower: onLower, onUpper: onUpper, fromRemoved: fromRemoved)
    }
}

/// `2·x_0 − x_1 = 0`, `−x_{t−1} + 2·x_t − x_{t+1} = 0`, x_0 in [0, 1], the others in
/// [0, 10·N], max x_N: the point is x_t = t + 1, and every x_{t+1} ends on the bound that
/// x_t passes on. Column t leaves with row t and has its other entry in row t + 1.
private func chain(_ count: Int) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for t in 0..<count {
        if t > 0 { entries.append((t, t - 1, -1)) }
        entries.append((t, t, 2))
        entries.append((t, t + 1, -1))
    }
    var c = [Double](repeating: 0, count: count + 1)
    c[count] = -1
    var xu = [Double](repeating: 10 * Double(count), count: count + 1)
    xu[0] = 1
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: count, cols: count + 1, entries), c: c, c0: 0, sense: .maximize,
        xl: [Double](repeating: 0, count: count + 1), xu: xu, rl: [Double](repeating: 0, count: count),
        ru: [Double](repeating: 0, count: count), integerColumns: [], names: nil)
}

@Suite struct ReviewMPR04Step2FindingTests {
    /// F1. A reduced pair whose one reduced cost is wrong by less than any tolerance comes
    /// back wrong by 1/|q| times as much. `x0 + 0.001·x1 = 1`, x0 in [0, 2], x1 in [0, 1e6]:
    /// x1 rests on its own lower bound 0 with the reduced cost −1e-9 (both simplex methods
    /// stop there), the sign points at the upper end 1000, which x0 supplied, and the dual
    /// moves: x0, at 1 in the middle of its box, gets 1e-6. The first formula leaves −1e-9.
    @Test func aReducedCostWithinTheToleranceIsNotMadeLargerByTheRatio() {
        let lp = denseLP(
            rows: [[1, 0.001, 0], [1, 1, 1], [0, 1, -1]], rl: [1, -inf, -3], ru: [1, 1e6, inf], c: [0, -1e-9, 1e4],
            xl: [0, 0, 0], xu: [2, 1e6, inf])
        let (pre, _) = PresolveTests.doubletonAlone(lp)
        let before = wrongSign(pre.reduced, x: [0, 0], y: [0, 0])
        let y = pre.expandDual([0, 0])
        let after = wrongSign(lp, x: pre.expandPrimal([0, 0]), y: y)
        #expect(after <= 1e-7, "wrong by \(before) in the reduced problem, by \(after) in the problem as given; duals \(y)")
    }

    /// F2. The second formula is written as a step from the first, whose size is that of
    /// c_j / a_j: what the sum rounds off stays on the kept column, and d_k is not 0.
    @Test func theKeptColumnsReducedCostIsZeroAlsoWhereTheRemovedOneIsDear() {
        var worst = 0.0
        var where_ = ""
        for (q, cost) in [(100.1, 123_456.7), (1000.1, 123_456.7), (10_000.1, 123_456.7), (10_000.1, 1_234_567.8)] {
            let lp = PresolveTests.doubletonModel(a01: q, b: 2 * q, box0: (0, q), box1: (0, 5), c: [cost, 0.3, 2])
            let (pre, _) = PresolveTests.doubletonAlone(lp)
            let y = pre.expandDual([0, 0])
            let kept = abs(lp.reducedCosts(forDuals: y)[1])
            let direct = abs(0.3 - q * (0.3 / q))
            print("F2 q \(q) c_j \(cost): d_k \(kept), with the formula of the row \(direct)")
            if kept > worst { (worst, where_) = (kept, "q \(q), c_j \(cost)") }
        }
        #expect(worst <= 1e-9, "d_k = \(worst) for \(where_)")
    }

    /// F3. The time of the dual postsolve on a chain of doubletons (a discrete Laplacian).
    /// Each step writes its equation's dual, and each write computes the dual of every
    /// earlier step again: 4 times the steps take 16 times as long.
    @Test func theDualPostsolveOfAChainIsNotQuadratic() {
        func seconds(_ count: Int) -> Double {
            let (pre, steps) = PresolveTests.doubletonAlone(chain(count))
            #expect(PresolveTests.doubletonSteps(steps).count == count)
            var best = Double.infinity
            for _ in 0..<3 {
                let spent = ContinuousClock().measure { _ = pre.expandDual([]) }
                best = min(best, Double(spent.components.seconds) + Double(spent.components.attoseconds) / 1e18)
            }
            return best
        }
        let short = seconds(250)
        let long = seconds(1000)
        print("F3 250 steps \(short) s, 1000 steps \(long) s, ratio \(long / short)")
        #expect(long <= 8 * short, "250 steps: \(short) s; 1000 steps: \(long) s")
    }

    /// F4, a sentence of the comment of `expandDual`: after the paragraph on the second
    /// formula it says "That dual is on the equation from before the walk". What is there
    /// before the walk is the first formula's dual (3 here), not that one (1/2).
    @Test func theDualSaidToBeThereBeforeTheWalkIsThere() {
        let (pre, steps) = PresolveTests.doubletonAlone(PresolveTests.doubletonModel())
        var before = [0.0, 0, 0]
        var pending = Presolve.PendingDoubletons(steps: steps, objective: true)
        pending.start(&before)
        #expect(before == pre.expandDual([0, 0]), "before the walk \(before), after it \(pre.expandDual([0, 0]))")
    }
}

@Suite struct ReviewMPR04Step2ConfirmationTests {
    /// The eight cases by hand. `x0 ± 2·x1`, x0 in [0, 2], x1 in [1, 2] after the step, both
    /// ends from x0. The duals and reduced costs of the minimization form, written out.
    @Test func theEightCasesByHand() {
        // a01, b, the cost of x1 (minimization form), the optimal point, y_0, d_0.
        let cases: [(Double, Double, Double, [Double], Double, Double)] = [
            (2, 4, 10, [2, 1, 0], 5, -2),       // q > 0, lower end of x1: x0 at its upper bound
            (2, 4, 1, [0, 2, 0], 0.5, 2.5),     // q > 0, upper end: x0 at its lower bound
            (-2, -2, 1, [0, 1, 0], -0.5, 3.5),  // q < 0, lower end: x0 at its lower bound
            (-2, -2, -10, [2, 2, 0], 5, -2),    // q < 0, upper end: x0 at its upper bound
        ]
        for (a01, b, c1, x, y0, d0) in cases {
            for sense in [ObjectiveSense.minimize, .maximize] {
                let base = PresolveTests.doubletonModel(a01: a01, b: b, c: [3, c1, 2])
                let lp = CompiledLP(
                    a: base.a, c: base.c, c0: base.c0, sense: sense, xl: base.xl, xu: base.xu, rl: base.rl,
                    ru: base.ru, integerColumns: [], names: nil)
                let (pre, _) = PresolveTests.doubletonAlone(lp)
                let y = pre.expandDual([0, 0])
                #expect(pre.expandPrimal([x[1], 0]) == x)
                #expect(y == [y0, 0, 0], "\(a01) \(c1): \(y)")
                #expect(lp.reducedCosts(forDuals: y)[..<3] == [d0, 0, 2], "\(a01) \(c1): \(lp.reducedCosts(forDuals: y))")
                #expect(wrongSign(lp, x: x, y: y) == 0 && lp.maxViolation(at: x).bounds == 0 && lp.maxViolation(at: x).rows == 0)
            }
        }
    }

    /// 10,000 exact pairs, dual-degenerate ones among them: the expanded pair is optimal to
    /// the last bit, d_k − q·d_j = d'_k, and which column has the reduced cost 0 is as the
    /// supplier of the end says.
    @Test func tenThousandExactPairsComeBackOptimal() {
        var counts: [String: Int] = [:]
        var worst = 0.0
        for seed in 0..<10_000 as Range<UInt64> {
            let pair = Pair.make(seed)
            let (pre, steps) = PresolveTests.doubletonAlone(pair.lp)
            let taken = PresolveTests.doubletonSteps(steps)
            guard taken.count == 1, taken[0].removed == 0, taken[0].kept == 1 else {
                counts["not the plan", default: 0] += 1
                continue
            }
            let y = pre.expandDual(pair.y)
            let d = pair.lp.reducedCosts(forDuals: y)
            worst = max(worst, wrongSign(pair.lp, x: pair.x, y: y))
            #expect(d[1] - pair.ratio * d[0] == pair.reducedCost, "seed \(seed): \(d)")
            #expect(pair.fromRemoved ? d[1] == 0 : d[0] == 0, "seed \(seed): \(d), d'_k \(pair.reducedCost)")
            let place = pair.onLower && pair.onUpper ? "a box of one value" : pair.onLower || pair.onUpper ? "on an end" : "inside"
            counts["\(place), \(pair.reducedCost == 0 ? "d' = 0" : pair.fromRemoved ? "second" : "first")", default: 0] += 1
        }
        print("10,000 pairs: worst \(worst); \(counts.sorted { $0.key < $1.key })")
        #expect(worst == 0)
        #expect(counts["not the plan"] == nil, "\(counts)")
        #expect((counts["a box of one value, second"] ?? 0) > 50 && (counts["a box of one value, first"] ?? 0) > 50)
        #expect((counts["on an end, d' = 0"] ?? 0) > 500 && (counts["on an end, second"] ?? 0) > 500)
    }

    /// The same pairs with a reduced cost off by ±1e-9, ±1e-12 and an ulp: what the pair comes
    /// back with, as built, with a threshold of exactly 0 and with the tolerance 1e-7.
    /// Printed; asserted is only that the wrong sign as built is at most the noise times
    /// max(1, 1/|q|), and that the tolerance leaves at most the noise.
    @Test func whatTheThresholdLeavesAroundZero() {
        for noise in [1e-9, -1e-9, 1e-12, -1e-12, 0x1p-52, -0x1p-52] {
            var built = 0.0, zero = 0.0, tolerant = 0.0, scaled = 0.0
            var moved = 0, movedAtZero = 0
            for seed in 0..<10_000 as Range<UInt64> {
                let pair = Pair.make(seed, noise: noise, degenerate: seed % 2 == 0 ? true : nil)
                let (pre, steps) = PresolveTests.doubletonAlone(pair.lp)
                guard let step = PresolveTests.doubletonSteps(steps).first else { continue }
                // The first formula, and d'_k as the walk reads it.
                var first = [0] + pair.y
                var sum = step.record.cost
                for entry in step.record.column { sum -= entry.coefficient * first[entry.row] }
                first[0] = sum / step.record.removedCoefficient
                let reducedCost = pair.lp.reducedCosts(forDuals: first)[1]
                func with(_ limit: Double) -> [Double] {
                    var y = first
                    if (reducedCost > limit && step.record.lowerFromRemoved) || (reducedCost < -limit && step.record.upperFromRemoved) {
                        y[0] += reducedCost / step.record.keptCoefficient
                    }
                    return y
                }
                let y = pre.expandDual(pair.y)
                let miss = wrongSign(pair.lp, x: pair.x, y: y)
                built = max(built, miss)
                scaled = max(scaled, miss * min(1, abs(pair.ratio)))
                zero = max(zero, wrongSign(pair.lp, x: pair.x, y: with(0)))
                tolerant = max(tolerant, wrongSign(pair.lp, x: pair.x, y: with(1e-7)))
                if y != first { moved += 1 }
                if with(0) != first { movedAtZero += 1 }
            }
            print("noise \(noise): wrong sign as built \(built), threshold 0 \(zero), tolerance 1e-7 \(tolerant); moved \(moved), with threshold 0 \(movedAtZero)")
            #expect(scaled <= 1.01 * abs(noise) + 1e-13)
            #expect(tolerant <= 1.01 * abs(noise) + 1e-13)
        }
    }

    /// The rounding of a reduced cost that is 0 moves nothing (kills "threshold 0"):
    /// c_0 = 0.1, a_k = 3, c_1 = 0.3, and 0.3 − 3·0.1 is −5.6e-17 in doubles.
    @Test func theRoundingOfAZeroMovesNoDual() {
        let lp = PresolveTests.doubletonModel(a01: 3, b: 6, box0: (0, 3), box1: (0, 5), c: [0.1, 0.3, 2])
        let (pre, steps) = PresolveTests.doubletonAlone(lp)
        let record = PresolveTests.doubletonSteps(steps).first?.record
        #expect(record?.upperFromRemoved == true && record?.lowerFromRemoved == true)
        #expect(lp.reducedCosts(forDuals: [0.1, 0, 0])[1] < 0)
        #expect(pre.expandDual([0, 0]) == [0.1, 0, 0], "\(pre.expandDual([0, 0]))")
    }

    /// Open choice 3, both halves. Row 0 takes x0 out and turns the entry 3 of x1 in row 1
    /// into 1; row 1 is then `x1 + x2 = 4`, x2 leaves and gives x1 its lower end 2. The dual
    /// of row 1 is 5 and that of row 0 follows it to −4, exactly. The formula over the column
    /// as given, evaluated where the walk stands (y_0 = −2, from the first formula), says 11/3.
    @Test func anEntryAnEarlierSubstitutionChangedIsTheOneTheDualTakes() {
        let lp = denseLP(
            rows: [[1, 2, 0, 0], [1, 3, 1, 0], [0, 1, 0, 1]], rl: [4, 8, -inf], ru: [4, 8, 100], c: [1, 7, 3, 1],
            xl: [-50, -20, 0, 0], xu: [50, 20, 2, 10])
        let (pre, steps) = PresolveTests.doubletonAlone(lp)
        let taken = PresolveTests.doubletonSteps(steps)
        #expect(taken.map(\.removed) == [0, 2] && taken.map(\.kept) == [1, 1], "\(taken)")
        #expect(taken.last?.record.keptCoefficient == 1 && taken.last?.record.lowerFromRemoved == true)
        let x = pre.expandPrimal([2, 0])
        let y = pre.expandDual([0])
        #expect(x == [0, 2, 2, 0] && y == [-4, 5, 0], "\(x) \(y)")
        #expect(lp.reducedCosts(forDuals: y)[..<4] == [0, 0, -2, 1], "\(lp.reducedCosts(forDuals: y))")
        #expect(wrongSign(lp, x: x, y: y) == 0)
        let asWritten = (7.0 - 2 * (1 - 3)) / 3
        let withIt = [1 - asWritten, asWritten, 0]
        #expect(abs(lp.reducedCosts(forDuals: withIt)[1]) > 1, "the row's formula would leave \(lp.reducedCosts(forDuals: withIt)[1])")
    }

    /// An end that a later rule made is nobody's of the two. `x0 + x1 = 4`, x0 ≥ 1 gives
    /// x1 ≤ 3; row 1 becomes `2·x1 ≤ 4`, a singleton row that leaves after the step and makes
    /// x1 ≤ 2. The singleton row takes the reduced cost, the equation keeps the first
    /// formula. With the row slack the end is x0's again and the equation takes it.
    @Test func anEndALaterRowMadeIsThatRows() {
        for (side, x, y) in [(8.0, [2.0, 2, 0], [1.0, -1, 0]), (12, [1, 3, 0], [-2, 0, 0])] {
            let lp = denseLP(
                rows: [[1, 1, 0], [1, 3, 0], [0, 1, 1]], rl: [4, -inf, 1], ru: [4, side, inf], c: [0, -2, 1],
                xl: [1, 0, 0], xu: [10, 10, 10])
            let pre = Presolve.run(
                lp, mode: .reduceMILP, options: .init(rules: Presolve.Options.Rules.v01.union(.doubletonEquations)))
            #expect(pre.statistics.fired(.doubletonEquations) == 1 && pre.columnOrigin == [1, 2] && pre.rowOrigin == [2])
            #expect(pre.reduced.xu.first == x[1])
            #expect(pre.expandPrimal([x[1], 0]) == x && pre.expandDual([0]) == y, "\(pre.expandDual([0]))")
            #expect(wrongSign(lp, x: x, y: y) == 0)
        }
    }

    /// The bound of the removed column that supplied the end came from a singleton row that
    /// left before: the reduced cost goes from x1 to x0 and from there to that row.
    @Test func theDualGoesOnToTheRowThatMadeTheRemovedColumnsBound() {
        let lp = denseLP(
            rows: [[1, 1, 0], [2, 0, 0], [0, 1, 1], [1, 1, 1]], rl: [4, 2, 1, -inf], ru: [4, inf, inf, 50], c: [0, -2, 1],
            xl: [0, 0, 0], xu: [10, 10, 10])
        let pre = Presolve.run(
            lp, mode: .reduceMILP, options: .init(rules: Presolve.Options.Rules.v01.union(.doubletonEquations)))
        #expect(pre.statistics.fired(.doubletonEquations) == 1 && pre.columnOrigin == [1, 2], "\(pre.columnOrigin) \(pre.rowOrigin)")
        let y = pre.expandDual([Double](repeating: 0, count: pre.reduced.m))
        #expect(pre.expandPrimal([3, 0]) == [1, 3, 0] && y == [-2, 1, 0, 0], "\(y)")
        #expect(wrongSign(lp, x: [1, 3, 0], y: y) == 0)
    }

    /// Which rule sets let the chain of F3 through to the dual postsolve: printed.
    @Test func theChainUnderTheRuleSetsOfACaller() {
        typealias Rules = Presolve.Options.Rules
        for (name, rules) in [("milp", Rules.milp), ("milp without M1", Rules.milp.subtracting(.boundTightening))] {
            for count in [250, 1000] {
                let lp = chain(count)
                let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
                let y = [Double](repeating: 0, count: pre.reduced.m)
                let spent = ContinuousClock().measure { _ = pre.expandDual(y) }
                let full = pre.expandDual(y)
                print("F3 \(name), \(count): \(pre.statistics.fired(.doubletonEquations)) doubletons, left \(pre.reduced.m)x\(pre.reduced.n), \(spent), d_0 \(lp.reducedCosts(forDuals: full)[0])")
                #expect(pre.statistics.fired(.doubletonEquations) > 0)
            }
        }
    }

    /// Writes that go back over many waiting steps, each on a transferred end: every x_t
    /// passes its reduced cost on to x_{t−1}, and x_0 has it all in the end.
    @Test func aChainOfTransferredEndsPassesTheReducedCostToTheFirstColumn() {
        let lp = chain(40)
        let (pre, steps) = PresolveTests.doubletonAlone(lp)
        #expect(PresolveTests.doubletonSteps(steps).count == 40)
        let x = pre.expandPrimal([41])
        let y = pre.expandDual([])
        #expect((0...40).allSatisfy { abs(x[$0] - Double($0 + 1)) <= 1e-9 })
        let d = lp.reducedCosts(forDuals: y)
        #expect(abs(d[0] + 41) <= 1e-9 && d[1...40].allSatisfy { abs($0) <= 1e-9 }, "\(d[0...3])")
    }

    /// The other rules before and after the substitution, on the seeded pairs with a third
    /// of the entries of the other rows gone: v0.1 (singleton rows), and `.all` without bound
    /// tightening, which in this mode moves bounds that no dual accounts for.
    @Test(arguments: [false, true]) func thePairsComeBackOptimalWithTheOtherRulesAround(allRules: Bool) {
        typealias Rules = Presolve.Options.Rules
        let rules = (allRules ? Rules.all.subtracting([.boundTightening, .integerRows]) : Rules.v01).union(.doubletonEquations)
        var asked = 0, fired = 0, more = 0, worst = 0.0
        for seed in 20_000..<25_000 as Range<UInt64> {
            var pair = Pair.make(seed)
            // Fewer entries, so that rows of one column come up; the costs keep the pair.
            let lp = pair.lp
            let y0 = PresolveTests.doubletonAlone(lp).pre.expandDual(pair.y)
            let d = lp.reducedCosts(forDuals: y0)
            var g = SeededGenerator(seed: seed)
            var rows = [[Double]](repeating: [0, 0, 0, 0], count: 4)
            for j in 0..<4 { for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { rows[Int(lp.a.rowIndex[p])][j] = lp.a.values[p] } }
            for r in 1..<4 { for j in 0..<4 where Int.random(in: 0..<3, using: &g) == 0 { rows[r][j] = 0 } }
            var c = [Double](repeating: 0, count: 4)
            for j in 0..<4 { c[j] = d[j]; for r in 0..<4 { c[j] += rows[r][j] * y0[r] } }
            var rl = lp.rl, ru = lp.ru
            for r in 1..<4 {
                var activity = 0.0
                for j in 0..<4 { activity += rows[r][j] * pair.x[j] }
                rl[r] = y0[r] > 0 ? activity : -inf
                ru[r] = y0[r] < 0 ? activity : y0[r] > 0 ? inf : activity + Double(seed % 3)
            }
            pair.lp = denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: lp.xl, xu: lp.xu)
            let pre = Presolve.run(
                pair.lp, mode: .reduceMILP, options: .init(rules: rules))
            if case .infeasible(let reason) = pre.outcome { Issue.record("seed \(seed): \(reason)"); continue }
            guard pre.statistics.fired(.doubletonEquations) > 0 else { continue }
            fired += 1
            let x = pre.columnOrigin.map { pair.x[Int($0)] }
            let y = pre.rowOrigin.map { y0[Int($0)] }
            // The restriction need not be optimal where a removed row held a dual that
            // another row or bound could carry: only optimal reduced pairs are asked.
            guard pre.reduced.n == 0 || wrongSign(pre.reduced, x: x, y: y) <= 1e-12 else { continue }
            let full = pre.expandPrimal(x)
            guard pair.lp.maxViolation(at: full).bounds <= 1e-9, pair.lp.maxViolation(at: full).rows <= 1e-9 else {
                Issue.record("seed \(seed): the point"); continue
            }
            asked += 1
            if pre.statistics.fired(.singletonRows) + pre.statistics.fired(.redundantRows) + pre.statistics.fired(.forcingRows) > 0 { more += 1 }
            let miss = wrongSign(pair.lp, x: full, y: pre.expandDual(y))
            if miss > 1e-9 { Issue.record("seed \(seed): \(miss); \(pre.statistics)") }
            worst = max(worst, miss)
        }
        print("around, all rules \(allRules): fired \(fired), asked \(asked), with other steps \(more), worst \(worst)")
        #expect(asked > 2_000 && more > 1_000)
    }

    /// The basis expansion moves the dual as `expandDual` does (no test of the step notices if
    /// it does not). x2 stands in the equation too and was fixed at 0 by the row `x2 ≤ 0`
    /// before the step: with the second formula (y_0 = 1/2) its reduced cost is 1/2 and it
    /// rests on its own lower bound; with the first (y_0 = 3) it would be −2 and the row
    /// would take it.
    @Test func theBasisExpansionReadsTheMovedDual() {
        let lp = denseLP(
            rows: [[1, 2, 1, 0], [1, 1, 0, 0], [0, 0, 1, 0], [0, 1, 0, -1]], rl: [4, -inf, -inf, -3], ru: [4, 10, 0, inf],
            c: [3, 1, 1, 2], xl: [0, 0, 0, 0], xu: [2, 5, 5, 10])
        let pre = Presolve.run(
            lp, mode: .reduceMILP, options: .init(rules: Presolve.Options.Rules.v01.union(.doubletonEquations)))
        #expect(pre.columnOrigin == [1, 3] && pre.rowOrigin == [3], "\(pre.columnOrigin) \(pre.rowOrigin)")
        guard pre.reduced.n == 2, pre.reduced.m == 1 else { return }
        #expect(pre.expandDual([0]) == [0.5, 0, 0, 0], "\(pre.expandDual([0]))")
        let basis = pre.expandBasis(Basis(status: [.atUpper, .atLower, .basic], basic: [2]), duals: [0])
        #expect(basis.status[2] == .atLower && basis.status[lp.n + 2] == .basic, "\(basis.status)")
        #expect(basis.basic.count == lp.m)
    }

    /// 3,000 seeded staircases of five equations, each a doubleton once the one before is
    /// done, with two inequalities across: the restriction of an optimal pair comes back optimal.
    @Test func staircasesOfDoubletonsComeBackOptimal() {
        var steps = 0, asked = 0, worst = 0.0, notReduced = 0
        for seed in 0..<3_000 as Range<UInt64> {
            var g = SeededGenerator(seed: 50_000 + seed)
            func whole(_ range: ClosedRange<Int>) -> Double { Double(Int.random(in: range, using: &g)) }
            func signed() -> Double { whole(1...3) * (Bool.random(using: &g) ? 1 : -1) }
            var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = [], x: [Double] = [], xl: [Double] = [], xu: [Double] = []
            for _ in 0..<6 {
                let value = whole(-4...4), place = Int.random(in: 0...2, using: &g)
                x.append(value)
                xl.append(place == 0 ? value : value - whole(1...9))
                xu.append(place == 1 ? value : value + whole(1...9))
            }
            var y: [Double] = []
            for t in 0..<7 {
                var row = [Double](repeating: 0, count: 6)
                if t < 5 {
                    if t > 0 { row[t - 1] = signed() }
                    row[t] = signed()
                    row[t + 1] = signed()
                } else {
                    for j in 0..<6 where Bool.random(using: &g) { row[j] = signed() }
                }
                let activity = zip(row, x).reduce(0) { $0 + $1.0 * $1.1 }
                let dual = whole(-3...3)
                rows.append(row)
                y.append(dual)
                rl.append(t < 5 || dual > 0 ? activity : -inf)
                ru.append(t < 5 || dual < 0 ? activity : dual > 0 ? inf : activity + whole(0...3))
            }
            var c: [Double] = []
            for j in 0..<6 {
                var cost = x[j] == xl[j] ? whole(0...4) : x[j] == xu[j] ? -whole(0...4) : 0
                for t in 0..<7 { cost += rows[t][j] * y[t] }
                c.append(cost)
            }
            let lp = denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu)
            let (pre, made) = PresolveTests.doubletonAlone(lp)
            let taken = PresolveTests.doubletonSteps(made).count
            guard taken > 1 else { continue }
            let rx = pre.columnOrigin.map { x[Int($0)] }, ry = pre.rowOrigin.map { y[Int($0)] }
            if wrongSign(pre.reduced, x: rx, y: ry, near: 1e-7) > 1e-9 { notReduced += 1; continue }
            asked += 1
            steps += taken
            let miss = wrongSign(lp, x: x, y: pre.expandDual(ry), near: 1e-7)
            worst = max(worst, miss)
            if miss > 1e-9 { Issue.record("seed \(seed): \(miss)") }
        }
        print("around, staircases: asked \(asked), steps \(steps), worst \(worst), reduced pair not optimal \(notReduced)")
        #expect(asked > 2_000 && steps > 6_000)
    }
}
