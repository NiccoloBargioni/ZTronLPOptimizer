// The repair of the finding `aReducedSearchHasNoValueThatNoPointHas` (2026-12-25): the ends of
// continuous columns that the reducing presolve (`presolve: .reduce`, mode `.reduceMILP`) hands to the
// LP engine (specification v0.2 §7.8, §13.17 item 100 (g); `verification/lean/PlainEnds.lean`,
// `verification/lean/KnownEnds.lean`). The finding's own test is in `PlainEndsRepairTests.swift` and is
// not changed. Every test here is on what a solve answers; the parts are in
// `ReducedEndsPartsTests.swift` of `ZTronLPCoreTests`.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex
import ZTronLPTestSupport

enum ReducedEnds {
    typealias Support = ReviewMPR03Group
    typealias Repair = ReviewMPR03GroupRepair
    static let inf = Double.infinity

    /// The two models side by side, without a row or a column in common.
    static func beside(_ a: Support.Model, _ b: Support.Model) -> Support.Model {
        var both = a
        both.entries += b.entries.map { (row: $0.row + a.m, col: $0.col + a.n, value: $0.value) }
        both.integer += b.integer.map { $0 + Int32(a.n) }
        both.c += b.c
        both.xl += b.xl
        both.xu += b.xu
        both.rl += b.rl
        both.ru += b.ru
        both.n += b.n
        both.m += b.m
        return both
    }

    static func model(
        _ rows: [(cells: [Double], lower: Double, upper: Double)], c: [Double], _ xl: [Double], _ xu: [Double],
        integer: [Int32]
    ) -> Support.Model {
        var model = Support.Model()
        (model.n, model.m) = (c.count, rows.count)
        for (i, row) in rows.enumerated() {
            for (j, value) in row.cells.enumerated() where value != 0 { model.entries.append((row: i, col: j, value: value)) }
        }
        (model.c, model.xl, model.xu, model.integer) = (c, xl, xu, integer)
        (model.rl, model.ru) = (rows.map(\.lower), rows.map(\.upper))
        return model
    }

    struct Case: Sendable {
        var model: Support.Model
        /// The same model with the pinned columns fixed by their own bounds at their values.
        var fixed = Support.Model()
        var optimum = Double.nan
        var allowance = 0.0
        var text = ""
    }

    /// A costly continuous column y that an equation of whole numbers pins at one value, as in
    /// `PlainEndsRepair.pinned`, and that stays in the problem that the engine gets: two more rows,
    /// neither of them implied, hold it beside two columns s and t.
    ///
    /// `w·z + a·y = w·k + a·v`, where two rows leave the whole column z the one value k, with the
    /// equation between them or before them (`pin`), so that the two ends of y are found one after
    /// the other: then y keeps a box of two working ends, and the engine is asked where in it y
    /// stands. `g1·y + 2·s − t ≤ r1` and `g2·y + s + t ≥ r2` cross inside the box of s and t.
    /// The optimum is that of the same model with z and y fixed at their values (`fixed`).
    static func kept(_ seed: UInt64) -> Case {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x160)
        let k = Double(g.integer(in: 1...6))
        let a = Repair.pick(&g, [0.005, -0.005, 0.003, 0.3, -0.07, 0.015])
        let w = Repair.pick(&g, [1, -2, 3, 5, -7, 4])
        let v = Repair.pick(&g, [0, 0, 0, 1, -2, 0.5, 3])
        let cost = Repair.pick(&g, [3e12, -3e12, 3e13, 3e14, -3e14, 7e11])
        let costs = [Repair.pick(&g, [1, -3, 2]), Repair.pick(&g, [1.5, 0.25]), cost, 1, 3]
        let g1 = Repair.pick(&g, [7, -3, 0.5, -2, 1]), g2 = Repair.pick(&g, [-7, 3, 0.5, 2, -1])
        let pin = g.integer(in: 2...4)
        let side = w * k + a * v
        // The two operations of the rule, on the numbers as stored.
        let y = (side - w * k) / a
        typealias Row = (cells: [Double], lower: Double, upper: Double)
        let equation: Row = ([w, 0, a, 0, 0], side, side)
        let lowerRow: Row = ([1, 1, 0, 0, 0], k + 1.5, inf)
        let upperRow: Row = ([1, -1, 0, 0, 0], -inf, k - 1)
        let below = 1.3 + 0.1717 * Double(g.integer(in: 0...9)), above = 2.1 + 0.2323 * Double(g.integer(in: 0...9))
        let first: [Row] =
            pin == 2 ? [equation, lowerRow, upperRow] : pin == 3 ? [lowerRow, equation, upperRow] : [upperRow, equation, lowerRow]
        let r1 = g1 * v + 4 + 0.5 * Double(g.integer(in: 0...3)), r2 = g2 * v + 6 + 0.25 * Double(g.integer(in: 0...3))
        let rows = first + [([0, 0, g1, 2, -1], -inf, r1), ([0, 0, g2, 1, 1], r2, inf)]
        let model = Self.model(
            rows, c: costs, [k - 2, 1, v - below, 0, 0], [k + 2, 1.5, v + above, 10, 10], integer: [0])
        var fixed = model
        (fixed.xl[0], fixed.xu[0], fixed.xl[2], fixed.xu[2]) = (k, k, y, y)
        return Case(
            model: model, fixed: fixed, allowance: abs(cost) * 4 * y.ulp + 4 * (cost * y).ulp + 1e-6,
            text: "(a \(a), w \(w), k \(k), v \(v), cost \(cost), pin \(pin), g \(g1) \(g2))")
    }

    /// Siblings of the two models that a hand-on without a question lost, with another large value.
    /// Even seeds: 94423 with x4 ≥ y for its 7.77e9 and with x3 = x for its 0.375, whose rows
    /// `0.3·x3 + 3·x4 ≤ 0.3·x + 3·y` and `15·x3 + 2·x4 = 15·x + 2·y` leave that one point. Odd seeds:
    /// 5911 with x4 ≥ y for its 2.5e9, which leaves `−3·x1 − 7·x3 − 0.3·x4 ≥ −13.75 − 0.3·y` through its
    /// side. y is from 1e9 to 9e9; every side is the double nearest to its decimal. The optimum is that
    /// of the numbers as typed. An odd one is allowed what its numbers leave open: four units in the
    /// last place of 0.3·y are 1.9e-6 of the side at most, and one of the side is 1.83 of the objective.
    static func behindLargeSides(_ seed: UInt64) -> Case {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x944)
        let y = Double(g.integer(in: 100...900)) * 1e7 + Double(g.integer(in: 0...9))
        var model = Support.model(seed % 2 == 0 ? 94_423 : 5_911)
        guard seed % 2 == 0 else {
            (model.xl[4], model.xu[4]) = (y, 2 * y)
            (model.rl[0], model.rl[2]) = (6 - y, -(30 * y + 1375) / 100)
            (model.rl[4], model.ru[4]) = (-(y + 10_000) / 10, -(y + 10_000) / 10)
            return Case(model: model, optimum: -6.041666666666667, allowance: 4e-6, text: "(5911, y \(y))")
        }
        let x = Repair.pick(&g, [375, 250, 625, 800])           // in thousandths
        let equation = (15 * x + 2 * y * 1000) / 1000
        (model.xl[4], model.xu[4]) = (y, 4 * y)
        (model.ru[0], model.ru[2]) = ((x - 16_750) / 1000, (3 * x + 3 * y * 10_000) / 10_000)
        (model.rl[3], model.ru[3]) = (equation, equation)
        let optimum = 7 - 1.5 * x / 1000 - 3 * y
        return Case(model: model, optimum: optimum, allowance: 1e-12 * abs(optimum), text: "(94423, x \(x / 1000), y \(y))")
    }
}

@Suite("The ends that the reducing presolve hands to the engine")
struct ReducedEndsTests {
    typealias Support = ReviewMPR03Group

    /// What the ends as computed may not do, diagnosed on the two models that a hand-on without a
    /// question lost (§13.17 item 100 (g)): each keeps the answer it had, the optimum of the
    /// numbers as typed.
    ///
    /// 94423: `0.3·x3 + 3·x4 ≤ 23310000000.1125` and `15·x3 + 2·x4 = 15540000005.625`, whose one
    /// point as typed is x3 = 0.375, x4 = 7.77e9 (the doubles as stored have none, by 3.4e-8 in x3).
    /// The run worked with x3 in [0.37493324279785156, 0.3749974568684896] and
    /// x4 ≤ 7770000000.000501. As computed the lower end is 0.3749333699544271, known to 1.3e-6, and
    /// the one of x4 7770000000.0005, known to 5.9e-6: 194 and 176 tolerances in their rows. With
    /// these two the engine says "infeasible". The upper end of x3, known to 5e-5, is the same
    /// number either way, and 2.5e-6 inside 0.375. So neither box holds a point exactly, and the
    /// "optimal" that is asked for here rests on rounding, with the repair as without it.
    ///
    /// 5911: 2.5e9 has left `−3·x1 − 7·x3 ≥ −13.75` through its side, which is known to 4.8e-7
    /// and is handed on as −13.750000027755577. The upper end of x3 as computed, 2.8214285714285716
    /// for the working 2.82142858845847, stands inside what the row that is handed on admits: x1,
    /// a whole number, stopped at −1.9999999907, the bound of that LP lay above the best point, and
    /// the search ended "feasible".
    @Test(arguments: [(94_423, -23309999993.5625), (5_911, -6.041666666666667)] as [(UInt64, Double)])
    func anEndThatIsKnownTooCoarselyIsNotHandedOnAsComputed(_ seed: UInt64, _ optimum: Double) async {
        let model = Support.model(seed)
        let answer = await Support.search(model, presolve: .reduce)
        #expect(answer.status == "optimal", "\(answer.text)")
        #expect(abs(answer.objective - optimum) <= 1e-7 * Swift.max(1, abs(optimum)), "\(answer.text)")
        #expect(answer.miss <= 1, "\(answer.text)")
    }

    /// The same two models beside one of the finding (seed 47958, whose column of −7e13 is pinned
    /// at 0 and stood out by 8.9e-14), without a row in common: the coarse ends stay with the run
    /// and the good one goes to the engine, in one presolve. Before the repair both answers were
    /// 6.2 below the optimum; with every end handed on as computed there is no optimum any more
    /// ("infeasible", "feasible").
    @Test(arguments: [(94_423, -23309999993.5625), (5_911, -6.041666666666667)] as [(UInt64, Double)])
    func aCoarseEndBesideAGoodOneKeepsNeitherFromBeingRight(_ seed: UInt64, _ optimum: Double) async {
        let model = ReducedEnds.beside(Support.model(seed), Support.model(47_958))
        let answer = await Support.search(model, presolve: .reduce)
        #expect(answer.status == "optimal", "\(answer.text)")
        #expect(abs(answer.objective - (optimum - 9.3)) <= 1e-3, "\(answer.text)")
        #expect(answer.miss <= 1, "\(answer.text)")
    }

    /// An end that a doubleton equation gives and that the run does not take, because it is better than
    /// the column's own bound by less than it is known to, is not handed on either. Seed 64504: x7 has
    /// the bound 0.01010102, the equation gives 0.010101020000009148, and `1e-6·x1 − 100·x7 = −1.010101`
    /// multiplies the difference by 1e8. With that end in the reduced problem a presolve of that problem
    /// asked the whole column x1 for 2 and not for 1, and the answer was 3.3567 where it had been 0.4192,
    /// which HiGHS has too. (Green before the repair. No point holds the numbers of this model exactly.)
    @Test func anEndThatTheRunDidNotTakeIsNotHandedOn() async {
        let model = Support.model(64_504)
        let twice = await Support.reducedSearch(model, rules: .milp)
        let once = await Support.search(model, presolve: .reduce)
        for answer in [twice.outcome, once] {
            #expect(answer.status == "optimal", "\(answer.text)")
            #expect(abs(answer.objective - 0.4191919191919192) <= 1e-9, "\(answer.text)")
            #expect(answer.miss <= 1, "\(answer.text)")
        }
    }

    /// The finding as a family: behind `presolve: .reduce` a costly column that stays in the
    /// problem has the value that the numbers of the model give it, and not that value moved
    /// outward. Even seeds through the dual simplex, odd ones through the primal. (Before the repair
    /// 135 of the 240 were off, at worst by 48 times the optimum.)
    ///
    /// The reference is a solve of the package's own, of the model with the pinned columns fixed. Of
    /// those 135 models it is the exact optimum of the numbers as stored, within 0.14 of the
    /// allowance (a simplex over fractions, outside the package). The numbers as typed have another
    /// optimum where the side of the equation was rounded to a double: that rounding, over the entry,
    /// times the cost.
    @Test func aCostlyColumnThatStaysHasTheValueItsNumbersGive() async {
        var off = 0
        var worst = 0.0
        for seed in 0..<UInt64(240) {
            let made = ReducedEnds.kept(seed)
            let answer = await Support.search(made.model, presolve: .reduce, primal: seed % 2 == 1)
            let reference = await Support.search(made.fixed, presolve: .boundsOnly)
            #expect(answer.status == "optimal" && reference.status == "optimal", "seed \(seed): \(answer.text) \(made.text)")
            let distance = abs(answer.objective - reference.objective)
            if !(distance <= made.allowance) {
                off += 1
                worst = Swift.max(worst, distance / Swift.max(1, abs(reference.objective)))
            }
            #expect(distance <= made.allowance, "seed \(seed): \(answer.text) for \(reference.objective) \(made.text)")
        }
        print("pinned columns that stay, behind .reduce: \(off) of 240 off, at worst by \(worst) of the optimum")
    }

    /// Fifteen answers of the review's family that the repair changed, the finding's among them: the
    /// exact optimum of the numbers as typed (a simplex over fractions), through dual nodes, and through
    /// primal ones where the family asks them. Before, of the ones that are not in the finding's test:
    /// −19.00000003, 1.22488, 6.41944, 3.152037, −13.10027, 12244.04938, −1314.71256, −0.90003.
    /// (Of seed 119682 the doubles as stored have −0.90002.)
    @Test(
        arguments: [
            (43_855, -19), (53_106, 1.225), (56_310, 6.42), (69_282, 3.1520408163265308), (94_650, -13.1), (109_626, 12244.05),
            (116_886, -1314.7125), (119_682, -0.9), (69_954, -3.2666666666666666), (47_958, -9.3), (62_202, -2.525),
            (69_414, -74994.69), (7_758, 1.941911764705883), (39_270, -11.6625), (73_350, 1.93125),
        ] as [(UInt64, Double)])
    func aReducedSearchHasTheOptimumOfTheNumbers(_ seed: UInt64, _ optimum: Double) async {
        let primalToo: Set<UInt64> = [7_758, 69_282, 73_350, 119_682]
        for primal in primalToo.contains(seed) ? [false, true] : [false] {
            let answer = await Support.search(Support.model(seed), presolve: .reduce, primal: primal)
            #expect(answer.status == "optimal", "primal \(primal): \(answer.text)")
            #expect(abs(answer.objective - optimum) <= 1e-9 * Swift.max(1, abs(optimum)), "primal \(primal): \(answer.text)")
            #expect(answer.miss <= 1, "primal \(primal): \(answer.text)")
        }
    }
}

/// What the repair met and left: bare failing tests.
@Suite("The ends that the reducing presolve hands to the engine, open findings")
struct ReducedEndsFindingTests {
    /// Added by the session at the apply of the kit (specification v0.2 §13.17 item 114 (e) 3), from the pass's
    /// report: the family's own seed 78427 (`ReviewMPR03GroupTests`, family 7), "infeasible" behind
    /// `presolve: .reduce` before the kit and with it, where the default search has 233099979.125. HIGH, older
    /// than the repair of the ends, behind an option; red on purpose.
    @Test func theReducedSearchFindsThePointOfSeed78427() async {
        let answer = await Support.search(Support.model(78_427), presolve: .reduce)
        #expect(answer.status == "optimal", "\(answer.text)")
    }

    typealias Support = ReviewMPR03Group

    /// There before the repair of 2026-12-25 and not changed by it: with primal nodes the search
    /// behind `presolve: .reduce` calls seed 94423 of the review's family infeasible, where the dual
    /// ones have the optimum of the typed numbers (`anEndThatIsKnownTooCoarselyIsNotHandedOnAsComputed`).
    @Test func thePrimalNodesFindThePointBehindLargeSidesToo() async {
        let answer = await Support.search(Support.model(94_423), presolve: .reduce, primal: true)
        #expect(answer.status == "optimal", "\(answer.text)")
    }

    /// Beside the repair of 2026-12-25, not repaired by it: siblings of the two diagnosed models that
    /// lose their answer behind `presolve: .reduce`, dual nodes. Measured with the repair: 83 of the 200
    /// siblings of 5911 end "feasible", at the optimum of the typed numbers within 1.3e-6 and without a
    /// proof of it to the gap of 1e-9 that is asked, and 2 of the 200 of 94423 "infeasible". These ends
    /// are known to more than the limit and stay as the run worked with them: the reduced problems of the
    /// two originals are the same with the repair and without it, number for number. (The siblings have
    /// not been run without it. A replica of rule M1 outside the package, which gives the ends of 94423
    /// bit for bit, has the two "infeasible" ones, seeds 256 and 322, with the same ends either way; and
    /// on 72 of those 200, these two among them, either box leaves out the one point that the typed
    /// numbers have, by up to 2.5e-6: the run moves an end out by its own rounding, and not by what a
    /// side of 2.3e10 leaves open.)
    @Test func behindLargeSidesNoAnswerIsLost() async {
        var lost = [0, 0], off = [0, 0]
        for seed in 0..<UInt64(400) {
            let made = ReducedEnds.behindLargeSides(seed)
            let answer = await Support.search(made.model, presolve: .reduce)
            if answer.status != "optimal" { lost[Int(seed % 2)] += 1 }
            if !(abs(answer.objective - made.optimum) <= made.allowance) { off[Int(seed % 2)] += 1 }
            #expect(answer.status == "optimal", "seed \(seed): \(answer.text) \(made.text)")
            #expect(
                abs(answer.objective - made.optimum) <= made.allowance,
                "seed \(seed): \(answer.text) for \(made.optimum) \(made.text)")
            #expect(answer.miss <= 1, "seed \(seed): \(answer.text) \(made.text)")
        }
        print("behind large sides, .reduce: without an optimum \(lost) of [200, 200], off \(off)")
    }
}
