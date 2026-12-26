// Rule M1 (bound tightening by activity, specification v0.2 §7.3) on rows of large numbers: the
// repair of 2026-12-24 of the two critical by-catch findings of the group review of MPR-03
// (`ReviewMPR03GroupFindingTests.theDefaultSearchFindsTheOptimumBehindASideOfEightyMillion` and
// `.theDefaultSearchFindsThePointBehindSidesOfBillions`).
//
// An end of a column that M1 takes from a row is a difference over the row's entry. Behind a side
// of 7.8e7 the difference is known to 1e-8 and, over an entry of 0.001, the end to 1e-5: the
// integer snap of 1e-7 rounded a whole value of the column away. Here, for mode `.boundsOnly`, the
// one of the default search: that no value of a model typed in decimals is lost, over planted
// equations and over the 10,200 models with large sides of the review's seeded family; that an
// engine is given an end known so coarsely only where the row does not show it that end, and then
// moved out; and that nothing moves where the numbers are small or exact. Mode `.reduceMILP` (`presolve: .reduce`) is as it was; what is open there is a bare
// failing test (`LargeSidesRepairFindingTests`). The statements: `verification/lean/CancellingEnds.lean`.
//
// Everything above "White box" uses only what the package had before the repair, so that it can be
// run against the sources of that time: every test of a value that was lost is red there.

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal
import ZTronLPTestSupport

@Suite("Presolve: bound tightening by activity (M1), rows of large numbers")
struct LargeSidesRepairTests {
    typealias Rules = Presolve.Options.Rules

    static func workspace(
        _ lp: CompiledLP, _ mode: Presolve.Mode = .boundsOnly, rules: Rules = [.boundTightening]
    ) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules))
    }

    /// The double nearest to `units / scale`: what a decimal number is stored as.
    static func typed(_ units: Int, over scale: Int) -> Double {
        precondition(units.magnitude < 1 << 53, "the quotient would round twice")
        return Double(units) / Double(scale)
    }

    /// Runs the passes to their end; whether they came to one without a contradiction.
    static func ends(_ ws: inout PresolveWorkspace) -> Bool {
        ws.runPasses(stop: { false }) == nil
    }

    /// Rule M1 as it was until 2026-12-24, run to its end alone, in mode `.boundsOnly`: an end is
    /// the plain quotient, for an integer column rounded inward with the snap. `nil` where it
    /// ended the run as infeasible. The tests compare with it: what it lost, and that nothing
    /// else moved.
    static func ruleAsItWas(_ lp: CompiledLP) -> (xl: [Double], xu: [Double])? {
        var ws = workspace(lp)
        for _ in 0..<ws.maxPasses {
            var changed = false
            for i in 0..<lp.m {
                for entry in ws.entries(ofRow: i) {
                    let j = Int(entry.column)
                    let own = (lower: ws.xl[j], upper: ws.xu[j])
                    var ends = ws.impliedBounds(column: j, row: i, coefficient: entry.value)
                    if ws.isInteger[j] {
                        ends.upper = ends.upper.map { ($0 + ws.boundTighteningSnap($0)).rounded(.down) }
                        ends.lower = ends.lower.map { ($0 - ws.boundTighteningSnap($0)).rounded(.up) }
                    }
                    let threshold = PresolveWorkspace.boundTighteningImprovement * max(1, own.upper - own.lower)
                    let newLower = ends.lower.flatMap { own.lower == -inf || $0 - own.lower > threshold ? $0 : nil }
                    let newUpper = ends.upper.flatMap { own.upper == inf || own.upper - $0 > threshold ? $0 : nil }
                    guard newLower != nil || newUpper != nil else { continue }
                    var lower = newLower ?? own.lower, upper = newUpper ?? own.upper
                    if lower > upper, (newLower == nil) != (newUpper == nil), !ws.isInteger[j],
                        !CompiledLP.boundsCross(lower: lower, upper: upper, tolerance: ws.feasibility)
                    {
                        if newLower != nil { upper = lower } else { lower = upper }
                    }
                    ws.setBounds(column: j, lower: lower, upper: upper)
                    changed = true
                    if lower > upper, ws.normalizeBounds(j) != nil { return nil }
                }
            }
            if !changed { break }
        }
        return (ws.xl, ws.xu)
    }

    // MARK: - No value is lost

    /// One planted equation `a·x + w·z = b`, z whole: a = `entry`/1000, w = `small`/10⁶ and
    /// b = a·`large` + w·`value`, all typed, so each stored as the double next to it.
    struct Planted {
        let entry, small, large, value: Int
        let lp: CompiledLP

        /// x free of bounds that matter, or with the typed end `x ≥ large` (`x ≤ large`).
        init(entry: Int, small: Int, large: Int, value: Int, typedEnd: Bool) {
            (self.entry, self.small, self.large, self.value) = (entry, small, large, value)
            let a = LargeSidesRepairTests.typed(entry, over: 1000)
            let w = LargeSidesRepairTests.typed(small, over: 1_000_000)
            let b = LargeSidesRepairTests.typed(entry * large * 1000 + small * value, over: 1_000_000)
            lp = denseLP(
                rows: [[a, w]], rl: [b], ru: [b], c: [0, 0], xl: [Double(typedEnd ? large : large - 1000), Double(value - 2)],
                xu: [Double(large + 1000), Double(value + 3)], integer: [1])
        }
    }

    static func planted(typedEnd: Bool) -> [Planted] {
        var all: [Planted] = []
        for entry in [100, 300, 500, 700, 1500, 2000, 3000] {
            for small in [300, 700, 1000, 1500, 3000, 7000, 10_000, 30_000] {
                for large in [100_000, 777_000, 10_000_000, 77_700_000, 249_999_999, 777_000_000, 2_500_000_000] {
                    for (sign, value) in [(1, 0), (-1, 2), (1, -3), (-1, 5)] {
                        all.append(Planted(entry: entry, small: sign * small, large: large, value: value, typedEnd: typedEnd))
                    }
                }
            }
        }
        return all
    }

    /// `a·x + w·z = b` holds, as typed, at every whole z of [value − 2, value + 3] with an x
    /// well inside its bounds. None of them is taken away, and x at each of them, as near as a
    /// double says it, is inside the bounds the engine gets: an end that is handed on is known to
    /// a billionth. (The rule as it was took one from hundreds of these 1568 models.)
    @Test func noWholeValueIsLostBehindALargeSide() {
        var lostByTheRuleAsItWas = 0
        var tightened = 0
        for model in Self.planted(typedEnd: false) {
            let (low, high) = (Double(model.value - 2), Double(model.value + 3))
            let was = Self.ruleAsItWas(model.lp)
            if was == nil || was!.xl[1] > low || was!.xu[1] < high { lostByTheRuleAsItWas += 1 }
            let pre = Presolve.run(model.lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
            #expect(pre.outcome == .reduced, "\(model)")
            let (xl, xu) = (pre.reduced.xl, pre.reduced.xu)
            #expect(xl[1] == low && xu[1] == high, "[\(xl[1]), \(xu[1])] for [\(low), \(high)] \(model)")
            if pre.statistics.boundsTightened > 0 { tightened += 1 }
            for z in (model.value - 2)...(model.value + 3) {
                let x = Double(model.large) + Double(model.small * (model.value - z)) / Double(1000 * model.entry)
                #expect(
                    xl[0] - 1e-9 <= x.nextUp && xu[0] + 1e-9 >= x.nextDown, "x = \(x) in [\(xl[0]), \(xu[0])] \(model)")
            }
        }
        print("large sides, x not bounded: the rule as it was lost a value of \(lostByTheRuleAsItWas) models")
        #expect(lostByTheRuleAsItWas > 100)
        #expect(tightened > 1500, "the rule still runs")
    }

    /// The same with x ≥ `large`, a typed bound, so that no end M1 wrote is read: the numbers of
    /// the model alone are off by as much, and exact arithmetic on them as they are stored does
    /// not help (`outward_on_the_stored_numbers_is_not_enough`). z ≤ value for a, w > 0 (z ≥
    /// value for w < 0) is what the row says. The value is kept, and the bound is still taken:
    /// what the numbers leave open is far below a unit of z.
    @Test func aValueBehindATypedBoundIsKeptAndTheBoundIsStillTaken() {
        var lostByTheRuleAsItWas = 0
        for model in Self.planted(typedEnd: true) {
            let value = Double(model.value)
            let was = Self.ruleAsItWas(model.lp)
            if was == nil || was!.xl[1] > value || was!.xu[1] < value { lostByTheRuleAsItWas += 1 }
            var ws = Self.workspace(model.lp)
            let ended = Self.ends(&ws)
            #expect(ended, "\(model)")
            let kept = model.small > 0 ? (value - 2, value) : (value, value + 3)
            #expect(ws.xl[1] == kept.0 && ws.xu[1] == kept.1, "[\(ws.xl[1]), \(ws.xu[1])] for \(kept) \(model)")
        }
        print("large sides, x bounded by the model: the rule as it was lost the value of \(lostByTheRuleAsItWas) models")
        #expect(lostByTheRuleAsItWas > 100)
    }

    /// Two continuous columns, no snap to hide behind (seed 94423 of the review's family): in
    /// `3·x + 0.3·y ≤ 23310000000.1125`, `2·x + 15·y = 15540000005.625` with x ≥ 7.77e9 the one
    /// point is (7770000000, 0.375), and the plain quotients left y ≤ 0.374997. The bounds the
    /// engine gets hold the point.
    @Test func aPairOfContinuousColumnsKeepsItsPoint() {
        let lp = denseLP(
            rows: [[3, 0.3], [2, 15]], rl: [-inf, 15_540_000_005.625], ru: [23_310_000_000.1125, 15_540_000_005.625],
            c: [0, 0], xl: [7_770_000_000, 0], xu: [31_080_000_000, 1])
        let was = Self.ruleAsItWas(lp)
        #expect(was == nil || was!.xu[1] < 0.375, "the rule as it was cuts the point off")
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl[0] <= 7_770_000_000 && pre.reduced.xl[1] <= 0.375 && pre.reduced.xu[1] >= 0.375)
        #expect(pre.reduced.xu[0] >= 7_770_000_000)
    }

    /// What an end is known to follows it into the next row. x is what `y + x = 100000.3` leaves
    /// of y = 100000, 0.30000000000291 for 0.3: known well enough to be handed on as it was
    /// computed. In `x − 0.00001·z = 0.29997` it gives z the lower end 3.00000029, which the
    /// tolerance alone rounds to 4. The value 3 is the only one, and it is kept.
    @Test func anEndHandedOnAsItWasComputedIsReadWithWhatItIsKnownTo() {
        let lp = Self.handedOn
        let was = Self.ruleAsItWas(lp)
        #expect(was == nil || was!.xl[2] > 3, "the rule as it was cuts 3 off: \(String(describing: was))")
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl[2] == 3 && pre.reduced.xu[2] == 3, "z in [\(pre.reduced.xl[2]), \(pre.reduced.xu[2])]")
        #expect(pre.reduced.xl[1] == 100_000.3 - 100_000 && pre.reduced.xu[1] == 100_000.3 - 100_000, "x as it was computed")
        // The same through an end that is too coarse to be handed on: y = 7.77e8, x = 2 to 1e-4.
        let coarse = denseLP(
            rows: [[0.1, 0.001, 0], [0, 1, -0.001]], rl: [77_700_000.002, 1.997], ru: [77_700_000.002, 1.997], c: [0, 0, 0],
            xl: [777_000_000, 0, 0], xu: [777_000_000, 5, 9], integer: [2])
        let second = Presolve.run(coarse, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
        #expect(second.outcome == .reduced)
        #expect(second.reduced.xl[2] == 3 && second.reduced.xu[2] == 3, "z in \(second.reduced.xl) \(second.reduced.xu)")
    }

    static let handedOn = denseLP(
        rows: [[1, 1, 0], [0, 1, -0.00001]], rl: [100_000.3, 0.29997], ru: [100_000.3, 0.29997], c: [0, 0, 0],
        xl: [100_000, 0, 0], xu: [100_000, 5, 9], integer: [2])

    // MARK: - The review's family with large sides

    /// The columns of `point` that the bounds cut off: a whole one beyond a bound at all, another
    /// one by more than a millionth.
    static func cutOff(_ point: [Double], _ xl: [Double], _ xu: [Double], integer: [Int32]) -> [Int] {
        point.indices.filter { j in
            let room = integer.contains(Int32(j)) ? 0 : 1e-6
            return point[j] < xl[j] - room || point[j] > xu[j] + room
        }
    }

    /// The models of the family whose answer the search got wrong through M1, with their optimum:
    /// 15 of the 16 that the review named (the last, 60706, has another cause), and the ones
    /// that a run over 122,400 models showed besides. The points come from an exact simplex over
    /// fractions, of the numbers as they are typed; no code of this package has a part in them.
    ///
    /// That run (2026-12-24, the default search before and after the repair, all twelve kinds,
    /// 10,200 models each): against the exact optimum 19 answers went from wrong to right and
    /// none the other way but the two named here. 96753 (kind 9) has no exact point and answers
    /// as HiGHS 1.16.1 now. 8887 answers −2.875 for −2.375, at a point that misses one row by
    /// 1e-16 of it, as HiGHS without its presolve and as this search without M1 did all along.
    static let optima: [(seed: UInt64, point: [Double])] = [
        (1711, [-1, 1, 5, -2, 0, 77_699_999.998]),
        (9511, [-1, 3, 4.65, 5, -1, 9_999_999.9965]),
        (10_195, [1, -2, 1.6282051282051282, 3.8846153846153846, 2_500_000_000]),
        (19_339, [-2, -2.83775, 0, -1, 100_000_000.004]),
        (20_887, [2, -1.25075, 1, 100_000_000.001]),
        (35_575, [4, 4, 2, 0, 2_500_000_000]),
        (38_647, [2, 7, 3, 3, 0, 7_770_000_000]),
        (43_507, [-1, 2, 2, -2.125, 3, 777_000_000]),
        (48_775, [-1, -2, 1, -0.03657894736842105, 3.484736842105263, 7_769_999_999.82]),
        (54_199, [0, -1, 6, 1.8125, 0.34375, 3.3125, 30_000_000]),
        (66_991, [-3, 1, 4, 2.375, 1_000_000]),
        (69_691, [-2, -1, 3.8339, 2.422742857142857, 77_699_999.999]),
        (76_063, [3, 3, 1.5833333333333333, 2_499_999.9998666667]),
        (78_079, [-1, -1.5833333333333333, 2_500_000_000]),
        (78_427, [2, 1, 5, 2.25, -2, -1.5, 77_700_000]),
        (84_115, [4, 5, 249_999_999.996]),
        (84_619, [8, -2.5, 776_999.9998]),
        (89_011, [5, 2, 1, 3, 777_000]),
        (94_423, [2, 3, -1, 0.375, 7_770_000_000]),
        (96_799, [6, 2, 1.625, 1_000_000_000]),
        (98_767, [-1, -1, 4.40625, 0, 7, 777_000]),
        (101_527, [4, 3, 1, -0.5, 1, -1, 300_000_000]),
        (106_543, [5, -2, 0.3125, 2, 249_999_999.996]),
        (108_775, [5, -3, 2.9790952380952382, -2.6013333333333333, 2, 7_769_999.991]),
        (120_499, [-2, 2, 7, 3.0833333333333335, -2, 77_699_999.985]),
    ]

    /// M1 keeps the optimum of every one of them. (The rule as it was cut every one off, or said
    /// that the model has no point.)
    @Test func theOptimaThatTheSearchLostAreKept() {
        var lostByTheRuleAsItWas = 0
        for (seed, point) in Self.optima {
            let model = Self.largeSideModel(seed)
            let lp = model.lp
            let was = Self.ruleAsItWas(lp)
            if was == nil || !Self.cutOff(point, was!.xl, was!.xu, integer: model.integer).isEmpty {
                lostByTheRuleAsItWas += 1
            }
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
            #expect(pre.outcome == .reduced, "seed \(seed): \(pre.outcome)")
            let cut = Self.cutOff(point, pre.reduced.xl, pre.reduced.xu, integer: model.integer)
            #expect(cut.isEmpty, "seed \(seed): columns \(cut) of \(point) in \(pre.reduced.xl) \(pre.reduced.xu)")
        }
        print("large sides, the optima: the rule as it was lost \(lostByTheRuleAsItWas) of \(Self.optima.count)")
        #expect(lostByTheRuleAsItWas >= 20)
    }

    /// All 10,200 models with large sides (kind 7) of the first 122,400 of the family. Each was
    /// built around a point that holds it but for the rounding of its sides: M1 keeps that point,
    /// and the presolve of the default search never says that there is none. (The rule as it was
    /// lost it on 594 of them. The models are the review's, by a hash over their numbers that was
    /// taken from its own printout.)
    @Test func theFamilyKeepsItsPlantedPoints() {
        var hash: UInt64 = 1_469_598_103_934_665_603
        func fold(_ bits: UInt64) { hash = (hash ^ bits) &* 1_099_511_628_211 }
        var (models, lostByTheRuleAsItWas, tightened) = (0, 0, 0)
        for seed in stride(from: UInt64(7), to: 122_400, by: 12) {
            let model = Self.largeSideModel(seed)
            let entries = model.entries.map { $0.value }
            for values in [model.c, model.xl, model.xu, model.rl, model.ru, entries] {
                for value in values { fold(value.bitPattern) }
            }
            for entry in model.entries { fold(UInt64(entry.row * 64 + entry.col)) }
            let lp = model.lp
            models += 1
            let was = Self.ruleAsItWas(lp)
            if was == nil || !Self.cutOff(model.at, was!.xl, was!.xu, integer: model.integer).isEmpty {
                lostByTheRuleAsItWas += 1
            }
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
            tightened += pre.statistics.boundsTightened
            #expect(pre.outcome == .reduced, "seed \(seed): \(pre.outcome)")
            let cut = Self.cutOff(model.at, pre.reduced.xl, pre.reduced.xu, integer: model.integer)
            #expect(cut.isEmpty, "seed \(seed): columns \(cut) of \(model.at) in \(pre.reduced.xl) \(pre.reduced.xu)")
            let outcome = Presolve.run(lp, mode: .boundsOnly).outcome
            #expect(outcome == .reduced, "seed \(seed), the default rules: \(outcome)")
        }
        print("large sides, the family: \(models) models, \(tightened) bounds tightened;",
            "the rule as it was lost \(lostByTheRuleAsItWas) of the points")
        #expect(models == 10_200 && hash == 2_784_888_844_438_032_637, "the models are not the review's: \(hash)")
        #expect(lostByTheRuleAsItWas > 300)
        #expect(tightened > 10_000, "the rule still runs: \(tightened)")
    }

    /// A model as lists.
    struct LargeSideModel {
        var entries: [(row: Int, col: Int, value: Double)] = []
        var c: [Double] = []
        var xl: [Double] = []
        var xu: [Double] = []
        var rl: [Double] = []
        var ru: [Double] = []
        var integer: [Int32] = []
        /// The point the model was built around.
        var at: [Double] = []

        var lp: CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: rl.count, cols: xl.count, entries), c: c, c0: 0, sense: .minimize, xl: xl,
                xu: xu, rl: rl, ru: ru, integerColumns: integer)
        }
    }

    /// Model `seed` of the review's family where it is one with large sides (`seed % 12 == 7`):
    /// `ReviewMPR03Group.model(_:)` of `ZTronLPOptimizerTests`, which this target cannot read,
    /// with what the other kinds do left out and every draw in its place. 1 to 3 whole columns and
    /// 1 to 3 others in small boxes, 2 to 4 rows through a point, and one equation `a·t + w·x_k = b`
    /// with a new column t of 3e4 to 7.77e9, which is in up to 3 of the rows as well.
    static func largeSideModel(_ seed: UInt64) -> LargeSideModel {
        precondition(seed % 12 == 7, "not of the kind with large sides")
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x3D0B)
        var model = LargeSideModel()
        func pick(_ values: [Double]) -> Double { values[g.integer(in: 0...(values.count - 1))] }
        func signed(_ value: Double) -> Double { g.chance(0.5) ? value : -value }
        func entry() -> Double { signed(pick([1, 2, 3, 0.5, 4, 1.5, 0.3, 7])) }

        let whole = g.integer(in: 1...3)
        let others = g.integer(in: 1...3)
        let base = whole + others
        for j in 0..<base {
            let low = Double(g.integer(in: -3...2))
            let width = g.integer(in: 1...6)
            let eighths = g.integer(in: 0...8)
            let steps = g.integer(in: 0...width)
            model.xl.append(low)
            model.xu.append(low + Double(width))
            model.at.append(low + (j < whole ? Double(steps) : Double(width) * Double(eighths) / 8))
            model.c.append(Double(g.integer(in: -6...6)) / 2)
            if j < whole { model.integer.append(Int32(j)) }
        }
        let otherPartner = whole + g.integer(in: 0...(others - 1))
        let wholePartner = g.integer(in: 0...(whole - 1))
        let k = g.chance(0.5) ? otherPartner : wholePartner

        let rows = g.integer(in: 2...4)
        for r in 0..<rows {
            var activity = 0.0
            var count = 0
            for j in 0..<base {
                if !g.chance(0.7) { continue }
                let value = entry()
                model.entries.append((row: r, col: j, value: value))
                activity += value * model.at[j]
                count += 1
            }
            if count == 0 {
                let value = entry()
                model.entries.append((row: r, col: 0, value: value))
                activity += value * model.at[0]
                count = 1
            }
            let slack = pick([0, 0.5, 1.25, 2, 3.5])
            let above = pick([0.5, 1, 2])
            let shape = g.integer(in: 0...4)
            let equation = shape == 4 && count >= 3
            let (hasLower, hasUpper) = (shape == 2 || shape == 3, shape != 2)
            model.rl.append(equation ? activity : hasLower ? activity - slack : -inf)
            model.ru.append(equation ? activity : !hasUpper ? inf : activity + (shape == 3 ? above : slack))
        }

        let places = g.integer(in: 0...3)
        let magnitudes: [Double] = [1, 2, 0.5, 3, 7, 0.3, 1.5, 0.1]
        let magnitudeA = pick(magnitudes)
        let magnitudeW = pick(magnitudes)
        let decade = pick([1e-3, 1e-2, 0.1, 1, 10, 100, 1e3])
        let a = signed(magnitudeA)
        let w = signed(magnitudeW * decade)
        _ = pick([0, 1, 2.5, -1.75, 0.3, 10, -4])  // the value of t in the other kinds
        let size = pick([1e5, 1e6, 1e7, 1e8, 1e9])
        let value = size * pick([1, 0.3, 2.5, 7.77])
        let isOpen = g.chance(0.15)
        let side = g.integer(in: 1...3)
        var lower = value - value * pick([0, 0.5, 1, 3, 10])
        var upper = value + value * pick([0, 0.5, 1, 3, 10])
        if lower == upper { upper = lower + value }
        if isOpen && side != 2 { lower = -inf }
        if isOpen && side != 1 { upper = inf }
        model.c.append(Double(g.integer(in: -6...6)) / 2)
        model.entries.append((row: rows, col: base, value: a))
        model.entries.append((row: rows, col: k, value: w))
        let b = a * value + w * model.at[k]
        model.rl.append(b)
        model.ru.append(b)
        model.xl.append(lower)
        model.xu.append(upper)
        model.at.append(value)
        var free = Array(0..<rows)
        for _ in 0..<places where !free.isEmpty {
            let row = free.remove(at: g.integer(in: 0...(free.count - 1)))
            let coefficient = entry()
            model.entries.append((row: row, col: base, value: coefficient))
            model.rl[row] += coefficient * value
            model.ru[row] += coefficient * value
        }
        if g.chance(0.3) {
            var order = Array(0...rows)
            order.shuffle(using: &g)
            var place = [Int](repeating: 0, count: rows + 1)
            for (new, old) in order.enumerated() { place[old] = new }
            let (rl, ru, entries) = (model.rl, model.ru, model.entries)
            model.entries = entries.map { (row: place[$0.row], col: $0.col, value: $0.value) }
            model.rl = order.map { rl[$0] }
            model.ru = order.map { ru[$0] }
        }
        return model
    }

    // MARK: - What the engine is given

    /// The row of the first finding, `0.1·x − 0.001·z = 77699999.998`, z whole in [2, 3], under
    /// the default rules. x is known to 1e-6 through it: the engine keeps the bounds of the
    /// model for x, and the row with both its sides. No rule takes the row out for what the run
    /// has concluded from it.
    @Test func anEndKnownTooCoarselyIsNotHandedOnAndItsRowStays() {
        let lp = Self.firstFinding
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.outcome == .reduced)
        #expect(pre.statistics.fired(.boundTightening) > 0)
        #expect(pre.reduced.xl == lp.xl && pre.reduced.xu == lp.xu)
        #expect(pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru)
    }

    static let firstFinding = denseLP(
        rows: [[0.1, -0.001]], rl: [77_699_999.998], ru: [77_699_999.998], c: [1, -1], xl: [-6_993_000_000, 2],
        xu: [3_108_000_000, 3], integer: [1])

    /// A chain `x_k − 0.1·x_(k+1) = 1` from a column of 8.9e7 down (seed 82792 of the review's
    /// family). The ends next to that column are known to 1e-8 and are not handed on; each link
    /// makes a tenth of it, and from 8890 down the engine gets every end again, within 1e-9 of
    /// the true one. (Without them the search answered −2678.37 for −2677.375: along ten rows
    /// the engine's own tolerance adds up.)
    @Test func furtherDownAChainTheEndsAreHandedOnAgain() {
        // x_0 = 10, x_(k+1) = 10·x_k − 10: 90, 890, …, 88888890.
        var values = [10.0]
        for _ in 0..<7 { values.append(10 * values[values.count - 1] - 10) }
        let n = values.count
        var rows: [[Double]] = []
        for k in (0..<(n - 1)).reversed() {
            var row = [Double](repeating: 0, count: n)
            (row[k], row[k + 1]) = (1, -0.1)
            rows.append(row)
        }
        #expect(values[n - 1] == 88_888_890)
        let sides = [Double](repeating: 1, count: n - 1)
        let lp = denseLP(
            rows: rows, rl: sides, ru: sides, c: [Double](repeating: 0, count: n), xl: values.map { $0 - 100 },
            xu: values.dropLast().map { $0 + 100 } + [88_888_890])
        var bounds = (lp.xl, lp.xu)
        bounds.0[n - 1] = 88_888_890
        let pre = Presolve.run(
            lp.withColumnBounds(xl: bounds.0, xu: bounds.1), mode: .boundsOnly, options: .init(rules: [.boundTightening]))
        #expect(pre.outcome == .reduced)
        for k in 0..<(n - 1) {
            let (low, high) = (pre.reduced.xl[k], pre.reduced.xu[k])
            #expect(low <= values[k] + 1e-9 && high >= values[k] - 1e-9)
            if values[k] < 9000 {
                #expect(low >= values[k] - 2e-9 && high <= values[k] + 2e-9, "x_\(k) = \(values[k]) in [\(low), \(high)]")
            }
        }
        #expect(pre.reduced.xl[n - 2] == values[n - 2] - 100, "the end next to 88888890 is not handed on")
    }

    /// An end beyond the column's other bound is judged as it was computed (seed 80326 of the
    /// review's family). In `0.007·x + 1000·y = 10000.007` with x = 1 and y ≤ 9.999999993 the row
    /// asks for x ≥ 1.001: no point. The end is known to 2e-9, and moved out by that it is no
    /// longer an improvement by a thousandth of the column (a threshold for bounds, not for
    /// contradictions): y took the row's value then, 7e-9 beyond its bound.
    @Test func anEndBeyondTheOtherBoundIsJudgedAsItWasComputed() {
        let lp = denseLP(
            rows: [[0.007, 1000]], rl: [10_000.007], ru: [10_000.007], c: [1, 1], xl: [1, 9.996999993], xu: [1, 9.999999993])
        #expect(Self.ruleAsItWas(lp) == nil, "the rule as it was finds the contradiction")
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
        guard case .infeasible = pre.outcome else {
            Issue.record("\(pre.outcome): x in [\(pre.reduced.xl), \(pre.reduced.xu)]")
            return
        }
    }

    /// Which ends an engine is given depends on what it reads from the row itself. Planted:
    /// `A·y − a·x = −(A·h + a·v)` with y ≥ −h gives x in [0, 4] the lower end v, and with x turned
    /// round, x in [−4, 0], the upper end −v. Nothing is cut off in any of them. Where A is more
    /// than ten thousand times a, the engine gets the end, moved out by at most forty units in
    /// the last place of A·h over a. Where A is less, an end known to worse than a billionth stays
    /// with the run: the engine keeps the bound that x had, and the row. (On the repair as it was
    /// first, all ends known to worse than that stayed with the run, and the search answered
    /// 4.0733 for 4.25: `LargeSidesRepairSearchTests`.)
    @Test func anEndThatItsRowDoesNotShowIsHandedOnMovedOut() {
        var (models, movedOut, kept) = (0, 0, 0)
        for (large, scale) in [3000, 500, 7].flatMap({ large in [1, 10, 100, 1000, 10_000, 100_000].map { (large, $0) } }) {
            for (size, end) in [4, 60, 900].flatMap({ size in [40_000, 39_990, 31_416, 10_000, 5000, 100].map { (size, $0) } }) {
                let side = -Self.typed(large * size * 10_000 * scale + end, over: 10_000 * scale)
                let entry = Self.typed(1, over: scale)
                for turned in [false, true] {
                    let lp = denseLP(
                        rows: [[Double(large), turned ? entry : -entry]], rl: [side], ru: [side], c: [0, 1],
                        xl: [-Double(size), turned ? -4 : 0], xu: [-Double(size) + 1, turned ? 0 : 4])
                    let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
                    let given = turned ? -pre.reduced.xu[1] : pre.reduced.xl[1]
                    let what = "\(large)·y \(turned ? "+" : "−") x/\(scale) = \(side), end \(end)e-4: \(given)"
                    models += 1
                    #expect(pre.outcome == .reduced, "\(what)")
                    #expect(given <= Self.typed(end, over: 10_000) + 1e-9, "\(what)")
                    let out = Self.typed(end, over: 10_000) - given
                    if large * scale > 10_000 {
                        #expect(out <= 1e-9 + 40 * Double(large * size).ulp * Double(scale), "\(what)")
                        if out > 1e-9 { movedOut += 1 }
                    } else {
                        #expect(out <= 2e-9 || given == 0, "\(what)")
                        if given == 0 { kept += 1 }
                    }
                }
            }
        }
        #expect(models == 648 && movedOut > 150 && kept > 20, "\(models) models, \(movedOut) moved out, \(kept) kept")
    }

    /// A value beside the column's other bound is not that bound. In `x + t = 1000000.0000003` with
    /// t ≥ 1000000 the row leaves x at most 3e-7, and `1000000·x ≥ 0.3·y` makes of that the whole y =
    /// 1. x = 0 would lose it. And the end, known to 5e-10, is not one for an engine: over the
    /// entry of a million it is worth 5e-4 of the other row. x keeps its bounds, y ≤ 1 is taken.
    @Test func aValueBesideTheOtherBoundIsNotTheBound() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1_000_000, 0, -0.3]], rl: [1_000_000.0000003, 0], ru: [1_000_000.0000003, inf], c: [0, 0, -1],
            xl: [0, 1_000_000, 0], xu: [1, 1_000_001, 3], integer: [2])
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl[0] == 0 && pre.reduced.xu[0] == 1, "x in [\(pre.reduced.xl[0]), \(pre.reduced.xu[0])]")
        #expect(pre.reduced.xl[2] == 0 && pre.reduced.xu[2] == 1, "y in [\(pre.reduced.xl[2]), \(pre.reduced.xu[2])]")
    }

    /// Rules P2 and P3 leave a row alone that has a column with such an end. The first row gives
    /// x a lower end, 777000000.5 moved out by what it is known to. Over it `x + y ≥ 777000000.4`
    /// is redundant, and `x + y ≤` that very end leaves y no room; and the engine does not get
    /// that end. Where the model itself gives x the bound, in numbers that a double holds, both
    /// rules do as they did.
    @Test func aRowThatLeansOnAnEndTheEngineDoesNotGetIsLeftAlone() {
        func model(ownBound: Double, atLeast: Double, atMost: Double) -> CompiledLP {
            denseLP(
                rows: [[0.1, 0, 0.001], [1, 1, 0]], rl: [77_700_000.05, atLeast], ru: [inf, atMost], c: [1, -1, 0],
                xl: [ownBound, 0, 0], xu: [3_108_000_000, 1, 0])
        }
        let rules: Rules = [.boundTightening, .redundantRows, .forcingRows, .dominatedColumns]
        func run(_ lp: CompiledLP) -> Presolve { Presolve.run(lp, mode: .boundsOnly, options: .init(rules: rules)) }

        let redundant = run(model(ownBound: 0, atLeast: 777_000_000.4, atMost: inf))
        #expect(redundant.outcome == .reduced && redundant.statistics.fired(.boundTightening) > 0)
        #expect(redundant.reduced.rl[1] == 777_000_000.4 && redundant.reduced.xl[0] == 0)
        #expect(run(model(ownBound: 777_000_000.5, atLeast: 777_000_000.4, atMost: inf)).reduced.rl[1] == -inf)

        var ws = Self.workspace(model(ownBound: 0, atLeast: -inf, atMost: inf))
        _ = ws.boundTightening()
        let end = ws.xl[0]
        #expect(end < 777_000_000.5 && end > 777_000_000.49999)
        let forcing = run(model(ownBound: 0, atLeast: -inf, atMost: end))
        #expect(forcing.outcome == .reduced && forcing.statistics.fired(.boundTightening) > 0)
        #expect(forcing.reduced.ru[1] == end && forcing.reduced.xl[0] == 0)
        #expect(forcing.reduced.xu[1] == 1, "\(forcing.reduced.xu)")
        let own = run(model(ownBound: 777_000_000.5, atLeast: -inf, atMost: 777_000_000.5))
        #expect(own.reduced.xu[0] == 777_000_000.5 && own.reduced.xu[1] == 0, "\(own.reduced.xu)")
    }

    // MARK: - Nothing else moves

    /// A model of small numbers with a point: 3 to 5 rows, 4 to 6 columns, half of them whole.
    /// Every entry, bound and slack is a whole multiple of 1/`scale`; the columns, and the sides
    /// with them, are then taken times `factor`.
    static func smallModel(_ seed: UInt64, scale: Int, entries: [Int], factor: Double = 1) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &* 7919 &+ 24)
        let n = rng.integer(in: 4...6), m = rng.integer(in: 3...5)
        let integer = (0..<n).filter { $0 % 2 == 0 }
        var point: [Int] = [], xl: [Double] = [], xu: [Double] = []
        for j in 0..<n {
            let unit = integer.contains(j) ? scale : 1
            let low = rng.integer(in: -3...2) * scale, wide = rng.integer(in: 1...5) * scale
            point.append(low + rng.integer(in: 0...(wide / unit)) * unit)
            xl.append(Double(low) / Double(scale) * factor)
            xu.append(rng.chance(0.2) && !integer.contains(j) ? inf : Double(low + wide) / Double(scale) * factor)
        }
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
        for _ in 0..<m {
            let row = (0..<n).map { _ in rng.chance(0.6) ? entries[rng.integer(in: 0...(entries.count - 1))] : 0 }
            let value = zip(row, point).reduce(0) { $0 + $1.0 * $1.1 }
            rows.append(row.map { Double($0) / Double(scale) })
            let slack = rng.integer(in: 0...scale) * scale
            rl.append(rng.chance(0.5) ? Double(value - slack) / Double(scale * scale) * factor : -inf)
            ru.append(rng.chance(0.6) ? Double(value + slack) / Double(scale * scale) * factor : inf)
        }
        return denseLP(
            rows: rows, rl: rl, ru: ru, c: [Double](repeating: 0, count: n), xl: xl, xu: xu, integer: integer.map { Int32($0) })
    }

    /// Decimals of ordinary size (entries 0.5 to 3 in steps of a tenth, terms to 20): an integer
    /// column gets the bounds it always got, bit for bit, and a continuous one the bounds it
    /// always got or the same end as it was computed, inside the box it always got and within
    /// 1e-14 of it.
    ///
    /// Repair of 2026-12-24 (§13.17 item 100, `theDefaultSearchHasNoValueThatNoPointHas`): in mode
    /// `.boundsOnly` the engine gets the end of a continuous column as rule M1 computed it from the
    /// ends that the other columns of the row were moved out from (`handOnPlainEnds()`), and no
    /// longer the plain quotient over the working bounds. 329 of the 3,495 continuous columns
    /// have a bound that is not the one of `ruleAsItWas`: none outside its box, the farthest
    /// 7.2e-15 from it (against the larger of 1 and its size). Counted in units in the last place
    /// of the bound: 97 by one, 74 by two, 62 by three or four, 69 by five to sixteen, 27 by
    /// more, which are bounds near 0. Before it no column of the 7,502 had another bound (the
    /// doc said: "and a continuous one the bounds it always got, bit for bit, but for the few
    /// that a chain of rows leaves known to less than a billionth"), and the test asked that no
    /// more than one in a hundred has.
    @Test func smallNumbersKeepTheirBoundsBitForBit() {
        /// The difference of two bounds against the larger of 1 and their sizes.
        func far(_ a: Double, _ b: Double) -> Double {
            a == b ? 0 : abs(a - b) / max(1, abs(a), abs(b))
        }
        var bounds = 0, moved = 0, tightened = 0
        var farthest = 0.0
        for seed in 0..<UInt64(1500) {
            let lp = Self.smallModel(seed, scale: 10, entries: [5, 7, 10, 12, 15, 20, 23, 30, -5, -7, -10, -13, -20, -30])
            guard let was = Self.ruleAsItWas(lp) else { continue }
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
            #expect(pre.outcome == .reduced, "seed \(seed): \(pre.outcome)")
            guard pre.outcome == .reduced else { continue }
            tightened += pre.statistics.boundsTightened
            for j in 0..<lp.n {
                let same = pre.reduced.xl[j] == was.xl[j] && pre.reduced.xu[j] == was.xu[j]
                bounds += 1
                if lp.integerColumns.contains(Int32(j)) {
                    #expect(same, "seed \(seed), integer column \(j)")
                } else if !same {
                    moved += 1
                    let (lower, upper) = (pre.reduced.xl[j], pre.reduced.xu[j])
                    #expect(
                        lower >= was.xl[j] && upper <= was.xu[j],
                        "seed \(seed), column \(j): [\(lower), \(upper)] is not inside [\(was.xl[j]), \(was.xu[j])]")
                    let distance = max(far(lower, was.xl[j]), far(upper, was.xu[j]))
                    #expect(distance <= 1e-14, "seed \(seed), column \(j): \(distance) from the bounds of before")
                    farthest = max(farthest, distance)
                }
            }
        }
        print(
            "small numbers: \(tightened) bounds tightened, \(bounds) columns, \(moved) with a bound that is not the one of before,"
                + " the farthest \(farthest) from it")
        #expect(tightened > 3000)
        // Before the repair of 2026-12-24 (§13.17 item 100):
        // `#expect(moved * 100 <= bounds, "\(moved) of \(bounds)")`, with 0 of 7,502.
        #expect(moved * 10 <= bounds, "\(moved) of \(bounds)")
    }

    /// Numbers a double holds exactly ask for nothing, whatever their size: whole numbers to
    /// 1e13 give the bounds the rule always gave, bit for bit, and they are handed on. (Entries 1
    /// and −1, and one factor for every column, so that every end is a whole number too.)
    @Test func wholeNumbersKeepTheirBoundsAtAnySize() {
        var tightened = 0
        for seed in 0..<UInt64(1000) {
            let factor = Double(1 << (seed % 40)) + 1
            let lp = Self.smallModel(seed, scale: 1, entries: [1, -1, 1], factor: factor)
            guard let was = Self.ruleAsItWas(lp) else { continue }
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
            #expect(pre.outcome == .reduced && pre.reduced.xl == was.xl && pre.reduced.xu == was.xu, "seed \(seed)")
            tightened += pre.statistics.boundsTightened
        }
        print("whole numbers: \(tightened) bounds tightened")
        #expect(tightened > 500)
    }
}

/// What this repair met and left: bare failing tests.
@Suite("Presolve: ends behind large sides, open findings")
struct LargeSidesRepairFindingTests {
    typealias Base = LargeSidesRepairTests

    /// In mode `.reduceMILP` (`presolve: .reduce`), where rows and columns leave, M1 still writes
    /// the plain ends, and cuts the optimum of these models off as it did in the default search.
    /// `presolve: .reduce` answers "infeasible" for −3750000001 on 35575 and −13.67 for −17 on
    /// 38647; on the other three it is off by less than the default gap (−0.2916774 for −0.2916667,
    /// 1165480.65 for 1165477.5, 14.62498 for 14.625). With the repair of the bounds-only mode in
    /// this mode too these five came out right or nearer, and 29719 went from its optimum
    /// −2999999997.125 to "infeasible": so the mode waits for a repair of its own.
    @Test(arguments: [35_575, 38_647, 78_079, 89_011, 96_799] as [UInt64])
    func theOptimumIsKeptWhereColumnsLeave(_ seed: UInt64) throws {
        let point = try #require(Base.optima.first(where: { $0.seed == seed })).point
        let model = Base.largeSideModel(seed)
        var ws = Base.workspace(model.lp, .reduceMILP)
        let ended = Base.ends(&ws)
        #expect(ended, "M1 says that the model has no point; \(point) is one")
        let cut = Base.cutOff(point, ws.xl, ws.xu, integer: model.integer)
        #expect(cut.isEmpty, "columns \(cut) of \(point) in \(ws.xl) \(ws.xu)")
    }

    /// Seed 1305 of the review's family (kind 9, bounds that contradict each other within the
    /// tolerance; the model has no exact point). `3000·x4 − 0.0001·x2 = −12000.0004` with x4 = −4
    /// leaves x2 ≤ 4 the one value 4, known to 1.5e-7. Before this repair M1 fixed x2 there. On
    /// the repair as it was first the end was too coarse to be handed on, and the engine got x2 in
    /// [0, 4] with a row in which it cannot see x2: the search answered 4.07333 with x2 = 3.98667,
    /// a point that misses the row by 1.3e-6 of 12000, where it answered 4.25 before and HiGHS
    /// 1.16.1 does. The end is handed on, moved out (`isHeld`), and the answer is 4.25 again.
    @Test func aColumnWithOneValueLeftIsGivenToTheEngineWithIt() {
        let lp = denseLP(
            rows: [[-0.0001, 3000]], rl: [-12_000.0004], ru: [-12_000.0004], c: [1, 0], xl: [0, -3.9999999999999996],
            xu: [4, -3.9989999999999997])
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl[0] >= 4 - 1e-6, "x2 in [\(pre.reduced.xl[0]), \(pre.reduced.xu[0])]")
    }

    /// Rule MPR-03 takes ends by the same arithmetic. In `0.1·x + 0.003·y = 30000000.0075`,
    /// x ≥ 3e8 (seed 3523 of the review's family), y stands for both and gets the upper end
    /// 2.5: the stored numbers say 2.4999995, and with M1 repaired in mode `.reduceMILP` too the
    /// search of the reduced problem lost the point at 2.5. The numbers are known to 1.5e-8, over
    /// 0.003 to 5e-6. A row of small numbers of the same kind should keep the plain quotient, bit
    /// for bit. (Moving the end out by what it is known to, at most half the tolerance of x, was
    /// built and taken out again: `aMissWithinTheToleranceIsNoReasonToRefuse` and
    /// `theNumeratorOfAnEndIsFused` ask for the plain quotient behind sides of 1e9 and 1.2e8.)
    @Test func theEndADoubletonHandsOnHoldsTheValueOfLargeNumbers() throws {
        func upperEnd(_ side: Double, _ x: Double) throws -> (upper: Double, plain: Double) {
            let lp = denseLP(
                rows: [[0.1, 0.003], [1, 1]], rl: [side, -inf], ru: [side, inf], c: [1, 1], xl: [x, 0], xu: [2 * x, 5])
            let ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
            let found = try #require(ws.doubleton(row: 0))
            #expect(found.removed == 0 && found.kept == 1)
            let bounds = try #require(ws.doubletonBounds(found))
            #expect(bounds.upperFromRemoved)
            return (bounds.upper, side.addingProduct(-0.1, x) / 0.003)
        }
        let large = try upperEnd(30_000_000.0075, 300_000_000)
        #expect(large.plain < 2.5 - 1e-7, "the plain quotient \(large.plain)")
        #expect(large.upper >= 2.5 && large.upper < 2.5 + 1e-5, "\(large.upper)")
        let small = try upperEnd(30.0075, 300)
        #expect(small.upper == small.plain && abs(small.upper - 2.5) < 1e-11, "\(small.upper)")
    }
}

// MARK: - White box

/// The numbers that rule M1 keeps beside the ends it computes. (Nothing above this line names a
/// declaration that came with the repair.)
@Suite("Presolve: what is known of the ends rule M1 computes")
struct LargeSidesRepairWhiteBoxTests {
    typealias Base = LargeSidesRepairTests

    /// An end that is handed on as it was computed has its doubt beside it; one that is not is in
    /// the run moved out by what it is known to, with the column's own bounds held for the engine
    /// and its row marked; and against whole numbers of any size nothing is noted at all.
    @Test func whatIsKnownOfAnEndIsKeptBesideIt() {
        var handedOn = Base.workspace(Base.handedOn)
        _ = Base.ends(&handedOn)
        #expect(handedOn.xlDoubt[1].inside > 0 && handedOn.xlDoubt[1].inside <= handedOn.coarseEnd)
        #expect(handedOn.heldEnds.isEmpty)

        let lp = Base.firstFinding
        var ws = Base.workspace(lp)
        _ = ws.boundTightening()
        #expect(ws.xl[0] < 777_000_000 && ws.xl[0] > 777_000_000 - 1e-5)
        #expect(ws.xu[0] > 777_000_000.01 && ws.xu[0] < 777_000_000.01 + 1e-5)
        #expect(ws.heldEnds[0] == PresolveWorkspace.HeldEnds(lower: lp.xl[0], upper: lp.xu[0]))
        #expect(ws.leans(row: 0))
        #expect(ws.xlDoubt[0].inside == 0 && ws.xlDoubt[0].outside > 1e-6, "a bound that was moved out lies inside nothing")

        for seed in 0..<UInt64(200) {
            let whole = Base.smallModel(seed, scale: 1, entries: [1, -1, 1], factor: Double(1 << (seed % 40)) + 1)
            var ws = Base.workspace(whole)
            _ = Base.ends(&ws)
            #expect(ws.heldEnds.isEmpty && ws.xlDoubt.isEmpty && ws.leaningRows.isEmpty, "seed \(seed)")
        }
    }

    /// The two conditions of `isHeld` on one row: whether the row shows the end to an engine to a
    /// thousandth (entries up to ten thousand times the column's own), and whether a point that stops
    /// on the end stays within the tolerance of the row, 1e-7 in the units of the row.
    @Test func anEndIsHeldWhereTheRowShowsItOrShowsMore() {
        let row = [3000, 0.31, -0.29, 1e-6]
        let ws = Base.workspace(denseLP(rows: [row], rl: [-inf], ru: [1], c: [0, 0, 0, 0], xl: [0, 0, 0, 0], xu: [1, 1, 1, 1]))
        func isHeld(_ outside: Double, _ column: Int, in ws: PresolveWorkspace) -> Bool {
            ws.isHeld(PresolveWorkspace.EndDoubt(outside: outside), row: 0, coefficient: row[column])
        }
        #expect(ws.largestEntry(ofRow: 0) == 3000)
        #expect(isHeld(1e-8, 0, in: ws) && isHeld(1e-8, 1, in: ws))
        // Beside 3000 the entry −0.29 is not shown to a thousandth: its end is handed on where it is
        // known to 1e-7 over 0.29, 3.4e-7, and the end behind 1e-6 where it is known to a tenth.
        #expect(!isHeld(1e-8, 2, in: ws) && !isHeld(3.4e-7, 2, in: ws) && isHeld(3.5e-7, 2, in: ws))
        #expect(!isHeld(0.05, 3, in: ws) && !isHeld(0.099, 3, in: ws) && isHeld(0.101, 3, in: ws))
        // With one value left for the column of 3000 the row is read no better: the same answers
        // (`LargeSidesRepairOrderTests`, seed 1305 with its columns in another order).
        let fixed = Base.workspace(denseLP(rows: [row], rl: [-inf], ru: [1], c: [0, 0, 0, 0], xl: [0, 0, 0, 0], xu: [0, 1, 1, 1]))
        #expect(!isHeld(1e-8, 2, in: fixed) && !isHeld(3.4e-7, 2, in: fixed) && isHeld(3.5e-7, 2, in: fixed))
        // A row without an entry above 1 has its tolerance in its own units: 1e-7 of 0.3 here.
        let small = Base.workspace(denseLP(rows: [[0.3, 0.00001]], rl: [-inf], ru: [1], c: [0, 0], xl: [0, 0], xu: [1, 1]))
        func isHeldInSmall(_ outside: Double) -> Bool {
            small.isHeld(PresolveWorkspace.EndDoubt(outside: outside), row: 0, coefficient: 0.00001)
        }
        #expect(!isHeldInSmall(2.9e-3) && isHeldInSmall(3.1e-3))
        let end = PresolveWorkspace.EndDoubt(inside: 3e-8, outside: 2e-8).movedOut
        #expect(end.inside == 0 && end.outside >= 5e-8 && end.outside < 5.000001e-8)
        // What `numeratorDoubt` keeps for the row says the same.
        var doubts: PresolveWorkspace.RowDoubts?
        _ = ws.numeratorDoubt(1, isLower: false, row: 0, column: 2, coefficient: -0.29, doubts: &doubts)
        #expect(doubts?.largestEntry == 3000)
    }

    /// A rule that fixes a column at one of its bounds hands on what is known of that bound: the
    /// other side is then not handed on either, and nothing else is changed by it. A value of the
    /// rule's own is handed on.
    @Test func whatIsKnownOfABoundFollowsIt() {
        let lp = denseLP(
            rows: [[0.1, -0.001]], rl: [77_699_999.998], ru: [77_699_999.998], c: [0, 0], xl: [-6_993_000_000, 2],
            xu: [3_108_000_000, 3], integer: [1])
        var ws = Base.workspace(lp)
        _ = ws.boundTightening()
        var fixed = ws
        fixed.setBounds(column: 0, lower: ws.xl[0], upper: ws.xl[0])
        #expect(fixed.heldEnds[0] == PresolveWorkspace.HeldEnds(lower: lp.xl[0], upper: lp.xu[0]))
        fixed.releaseHeldEnds()
        #expect(fixed.xl == lp.xl && fixed.xu == lp.xu && fixed.heldEnds.isEmpty)
        var own = ws
        own.setBounds(column: 0, lower: 777_000_000.004, upper: 777_000_000.004)
        #expect(own.heldEnds[0] == nil)
        var half = ws
        half.setBounds(column: 0, lower: 777_000_000.004, upper: ws.xu[0])
        #expect(half.heldEnds[0] == PresolveWorkspace.HeldEnds(lower: nil, upper: lp.xu[0]))
        half.releaseHeldEnds()
        #expect(half.xl[0] == 777_000_000.004 && half.xu[0] == lp.xu[0])
        // The number beside a bound that was written as computed goes with it in the same way.
        ws = Base.workspace(lp)
        let (low, high) = (PresolveWorkspace.EndDoubt(inside: 3e-10), PresolveWorkspace.EndDoubt(inside: 5e-10, outside: 6e-10))
        ws.noteDoubt(column: 0, lower: low, upper: high)
        ws.setBounds(column: 0, lower: ws.xu[0], upper: ws.xu[0])
        #expect(ws.xuDoubt[0] == high && ws.xlDoubt[0] == PresolveWorkspace.EndDoubt(inside: 6e-10, outside: 5e-10))
        ws.setBounds(column: 0, lower: 1, upper: 2)
        #expect(ws.xlDoubt[0] == PresolveWorkspace.EndDoubt() && ws.xuDoubt[0] == PresolveWorkspace.EndDoubt())
    }

    /// The numbers that are read as exact, and those that are not.
    @Test func whichNumbersAreReadAsExact() {
        for value in [0, 1, -3, 0.5, 1.75, -0.375, 1e15, 15_540_000_005.625, 4_503_599_627_370_497, 0x1p-900] {
            #expect(PresolveWorkspace.isStoredExactly(value), "\(value)")
        }
        for value in [0.1, -0.3, 1e-9, 77_699_999.998, 1.0 / 3, 0.1 + 0.2, 1e300, .pi] {
            #expect(!PresolveWorkspace.isStoredExactly(value), "\(value)")
        }
    }

    /// The doubts that M1 keeps while it walks a row are those of the row as it stands: after
    /// each replaced bound the kept sums are those of a new walk, to the rounding of the sums.
    @Test func theDoubtsKeptAlongARowAreThoseOfANewWalk() {
        var compared = 0
        for seed in 0..<UInt64(400) {
            var lp = Base.smallModel(seed, scale: 10, entries: [5, 7, 10, 12, 15, 20, 23, 30, -5, -7, -10, -13, -20, -30])
            // A column of large numbers in every third model, so that one term is most of a row.
            if seed % 3 == 0 {
                var (xl, xu) = (lp.xl, lp.xu)
                (xl[1], xu[1]) = (-900_000_000.1, 7_000_000_000.3)
                lp = lp.withColumnBounds(xl: xl, xu: xu)
            }
            var ws = Base.workspace(lp)
            for i in 0..<lp.m {
                var doubts: PresolveWorkspace.RowDoubts?
                for entry in ws.entries(ofRow: i) {
                    let j = Int(entry.column)
                    _ = ws.tighten(row: i, column: j, coefficient: entry.value, doubts: &doubts)
                    if ws.xl[j] > ws.xu[j] { break }
                    guard let kept = doubts else { continue }
                    for (sum, atMinimum) in [(kept.minimum, true), (kept.maximum, false)] {
                        let anew = ws.activityDoubt(row: i, atMinimum: atMinimum)
                        #expect(abs(sum.size - anew.size) <= 1e-12 * max(1, anew.size), "seed \(seed) row \(i)")
                        #expect(abs(sum.inside - anew.inside) <= 1e-12 * max(1e-9, anew.inside), "seed \(seed) row \(i)")
                        #expect(abs(sum.outside - anew.outside) <= 1e-12 * max(1e-9, anew.outside), "seed \(seed) row \(i)")
                        compared += 1
                    }
                }
            }
        }
        #expect(compared > 1000, "\(compared)")
    }
}
