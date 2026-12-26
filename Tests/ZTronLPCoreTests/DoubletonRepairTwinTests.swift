// Repair of §13.17 item 76 (a) to (c): corrected twins of tests of the reviews of MPR-03 and
// MPR-04 that ask for what the repair took away. The originals stand unchanged in the reviews'
// files and stay red; each twin says what its original pins:
//
// - *the row's order*: which of two continuous columns leaves. Since the repair the one
//   leaves that makes no error grow, so a test of the postsolve that names column 0 for a
//   ratio of 128 does not get its step any more. `inTheRowsOrder(_:)` lifts the two limits
//   on the growth for it;
// - *a pair the row's order may not take*: `x0 + (1e8 + 1)·x1 = 1e8` with x0 in [0, 2] is the
//   defect itself.
//
// `tenThousandExactPairs…`, `aReducedCost…` and `theRoundingOfAZero…`, their generator and
// `wrongSign` are the review's text (`ReviewMPR04Step2Tests.swift`), but for that function.

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal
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

@Suite struct DoubletonRepairTwinTests {
    typealias S = ReviewMPR04Step1Support

    /// `PresolveTests.doubletonAlone(_:)` with the roles in the row's order, whatever the
    /// growth: any ratio, for a test of what comes back.
    static func inTheRowsOrder(_ lp: CompiledLP) -> (pre: Presolve, steps: [Presolve.Step]) {
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
        ws.doubletonOrderGrowth = .infinity
        ws.doubletonGrowthLimit = .infinity
        #expect(ws.doubletonEquations() == nil)
        return (ws.assemble(), ws.steps)
    }

    // MARK: Which column leaves

    /// Twin of `aSecondRowOfTheSamePairIsJudgedAsAnEmptyRow` (MPR-03.5), which names x0 as
    /// the column that leaves `0.1·x0 + 0.3·x1 = 0.7`. With the ratio 3 it is x1. Whichever
    /// it is, a multiple of the row leaves an empty row that holds and a contradiction ends
    /// the run.
    @Test func aSecondRowOfTheSamePairIsJudgedAsAnEmptyRowWhicheverColumnLeft() {
        func reason(_ second: [Double], _ b: Double) -> String? {
            var ws = PresolveMILPTests.doubletonWorkspace(
                denseLP(rows: [[0.1, 0.3], second], rl: [0.7, b], ru: [0.7, b], c: [1, 1], xl: [0, 0], xu: [9, 9]))
            if let reason = ws.doubletonEquations() { return reason }
            #expect(ws.columnActive.filter { $0 }.count == 1 && ws.rowCount[1] == 0)
            for j in 0..<2 where ws.columnActive[j] { #expect(ws.columnCount[j] == 0) }
            return ws.emptyRows()
        }
        #expect(reason([0.2, 0.6], 1.4) == nil)
        #expect(reason([0.7, 2.1], 4.9) == nil)
        #expect(reason([0.2, 0.6], 1.5) != nil)
    }

    /// Twin of `aChainOfRatiosLeavesTheRemovedColumnsReducedCostsAtZero` (MPR-04.1), which
    /// asks that a chain of ratios 12.3 is followed into its last column to the end. One
    /// equation of it may stay now. With the optimal duals of what is left (all bases
    /// listed) the free columns that left have a reduced cost of 0 to the tolerance, on the
    /// longest chain too, where it was 8.8e-7, and the value is that of the ones.
    @Test(arguments: [4, 7, 10])
    func aChainOfRatiosLeavesTheRemovedColumnsReducedCostsWithinTheTolerance(length: Int) throws {
        let lp = S.ratios(length)
        let run = S.alone(lp)
        #expect(run.doubletons.count >= length - 1, "\(run.doubletons.count) of \(length) equations")
        let best = try #require(S.optimum(run.pre.reduced))
        let point = run.pre.expandPrimal(best.x)
        #expect(abs(lp.objective(at: point) - (2.9 * 1025 - 1)) <= 1e-9 * 2.9 * 1025, "\(lp.objective(at: point))")
        let d = lp.reducedCosts(forDuals: run.pre.expandDual(best.y))
        for step in run.doubletons where lp.xl[step.removed] == -inf && lp.xu[step.removed] == inf {
            #expect(abs(d[step.removed]) <= 1e-7, "\(length) equations, column \(step.removed): \(d[step.removed])")
        }
    }

    // MARK: The 1e8 limit

    /// Twin of the first two cases of `theLimitComparesAWrittenCoefficientWithTheEntriesOfItsRow`
    /// (MPR-03.5): a coefficient at the limit is written and one above it is not, here with
    /// an x0 as wide as the numbers of its row. In the model of the original the box of x1
    /// would be 2e-8 wide, so x0 does not leave, and x1 does not either: row 2 would get an
    /// entry of 1e-8 beside a 1. With a ratio of 1e7 x1 does leave, and the pair is reduced.
    @Test func aCoefficientAtTheLimitIsWrittenWhereTheColumnIsWide() throws {
        func model(_ a01: Double, _ box0: (Double, Double)) -> CompiledLP {
            denseLP(
                rows: [[1, a01, 0], [1, 1, 1], [0, 1, -1]], rl: [a01 - 1, -inf, -3], ru: [a01 - 1, 10, inf], c: [3, 1, 2],
                xl: [box0.0, 0, 0], xu: [box0.1, 5, inf], c0: 5)
        }
        func outcome(_ lp: CompiledLP) throws -> PresolveWorkspace.DoubletonOutcome {
            var ws = PresolveMILPTests.doubletonWorkspace(lp)
            let role = try #require(ws.doubletonRoles(row: 0).first)
            #expect(role.removed == 0)
            var work = 0
            return ws.substitute(doubleton: role, work: &work)
        }
        #expect(try outcome(model(1e8 + 1, (-5e8, 2e8))) == .substituted)
        #expect(try outcome(model(1e8 + 2, (-5e8, 2e8))) == .refused(.coefficientRatio(row: 1)))
        #expect(try outcome(model(1e8 + 1, (0, 2))) == .refused(.precision))
        for (ratio, leaves) in [(1e8 + 1, false), (1e7 + 1, true)] {
            var ws = PresolveMILPTests.doubletonWorkspace(model(ratio, (0, 2)))
            #expect(ws.doubletonEquations() == nil)
            #expect(ws.columnActive == [true, !leaves, true] && ws.rowActive == [!leaves, true, true], "\(ratio)")
        }
    }

    // MARK: The postsolve at any ratio

    /// 10,000 exact pairs, dual-degenerate ones among them: the expanded pair is optimal to
    /// the last bit, d_k − q·d_j = d'_k, and which column has the reduced cost 0 is as the
    /// supplier of the end says.
    @Test func tenThousandExactPairsComeBackOptimalInTheRowsOrder() {
        var counts: [String: Int] = [:]
        var worst = 0.0
        for seed in 0..<10_000 as Range<UInt64> {
            let pair = Pair.make(seed)
            let (pre, steps) = Self.inTheRowsOrder(pair.lp)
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
        print("twin, 10,000 pairs: worst \(worst); \(counts.sorted { $0.key < $1.key })")
        #expect(worst == 0)
        #expect(counts["not the plan"] == nil, "\(counts)")
        #expect((counts["a box of one value, second"] ?? 0) > 50 && (counts["a box of one value, first"] ?? 0) > 50)
        #expect((counts["on an end, d' = 0"] ?? 0) > 500 && (counts["on an end, second"] ?? 0) > 500)
    }

    /// The same pairs with a reduced cost off by ±1e-9, ±1e-12 and an ulp: what the pair comes
    /// back with, as built, with a threshold of exactly 0 and with the tolerance 1e-7.
    /// Asserted, beyond what the original asks: the wrong sign as built is at most the noise,
    /// for every ratio (item 78 (b): it was 1/|q| times that, `aReducedCostWithinTheTolerance…`).
    @Test func aReducedCostWithinTheToleranceComesBackNoLarger() {
        for noise in [1e-9, -1e-9, 1e-12, -1e-12, 0x1p-52, -0x1p-52] {
            var built = 0.0, zero = 0.0, tolerant = 0.0, scaled = 0.0
            var moved = 0, movedAtZero = 0
            for seed in 0..<10_000 as Range<UInt64> {
                let pair = Pair.make(seed, noise: noise, degenerate: seed % 2 == 0 ? true : nil)
                let (pre, steps) = Self.inTheRowsOrder(pair.lp)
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
            print("twin, noise \(noise): wrong sign as built \(built), threshold 0 \(zero), tolerance 1e-7 \(tolerant); moved \(moved), with threshold 0 \(movedAtZero)")
            #expect(scaled <= 1.01 * abs(noise) + 1e-13)
            #expect(built <= 1.01 * abs(noise) + 1e-13)
            #expect(tolerant <= 1.01 * abs(noise) + 1e-13)
        }
    }

    /// The rounding of a reduced cost that is 0 moves nothing (kills "threshold 0"):
    /// c_0 = 0.1, a_k = 3, c_1 = 0.3, and 0.3 − 3·0.1 is −5.6e-17 in doubles.
    @Test func theRoundingOfAZeroMovesNoDualInTheRowsOrder() {
        let lp = PresolveTests.doubletonModel(a01: 3, b: 6, box0: (0, 3), box1: (0, 5), c: [0.1, 0.3, 2])
        let (pre, steps) = Self.inTheRowsOrder(lp)
        let record = PresolveTests.doubletonSteps(steps).first?.record
        #expect(record?.upperFromRemoved == true && record?.lowerFromRemoved == true)
        #expect(lp.reducedCosts(forDuals: [0.1, 0, 0])[1] < 0)
        #expect(pre.expandDual([0, 0]) == [0.1, 0, 0], "\(pre.expandDual([0, 0]))")
    }
}
