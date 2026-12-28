// The repair of the findings of `ReducedEndsFindingTests` (2026-12-28, specification v0.2 §7.3, §7.8;
// `verification/lean/OpenEnds.lean`): behind large sides the reducing presolve (`presolve: .reduce`, mode
// `.reduceMILP`) called models infeasible that have a point, or ended without a proof, because rule M1
// worked with an end inside the one of the model. The findings' own tests are in
// `ReducedEndsTests.swift` and are not changed. Every test here is on what a presolve leaves or a search
// answers; the parts are in `OpenEndsPartsTests.swift` of `ZTronLPCoreTests`.

import Testing
@testable import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex
import ZTronLPTestSupport

enum OpenEnds {
    typealias Support = ReviewMPR03Group

    struct Case: Sendable {
        var model: Support.Model
        /// The point of the numbers as typed that the optimum is at.
        var point: [Double]
        var optimum: Double
        var allowance: Double
        var text: String
    }

    /// Siblings of seed 78427, whose row `−7·x6 + 0.003·x3 = −543899999.99325` has x3 = 2.25 with x6 at its
    /// upper bound 77700000: with another x6 for it, from 1e7 to 9e8, and the side of that. The optimum of
    /// the numbers as typed is 3·x6 − 20.875.
    static func behindAnEquation(_ seed: UInt64) -> Case {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x784)
        let y = Double(g.integer(in: 1...90)) * 1e7 + Double(g.integer(in: 0...99))
        var model = Support.model(78_427)
        (model.xl[6], model.xu[6]) = (0.5 * y, y)
        let side = (6.75 - 7000 * y) / 1000
        (model.rl[4], model.ru[4]) = (side, side)
        return Case(
            model: model, point: [2, 1, 5, 2.25, -2, -1.5, y], optimum: 3 * y - 20.875, allowance: 1e-12 * 3 * y,
            text: "(78427, x6 \(y))")
    }

    /// Siblings of seed 58531, whose row `−1000·x0 + 0.3·x4 = 90001000` pins x4 at 3e8 with x0 = −1: with
    /// another value for it, from 1e8 to 9e9. The optimum is 2·x4 + 3.75.
    static func pinned(_ seed: UInt64) -> Case {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x585)
        let y = Double(g.integer(in: 10...900)) * 1e7 + Double(g.integer(in: 0...9))
        var model = Support.model(58_531)
        (model.xl[4], model.xu[4]) = (-9 * y, 11 * y)
        (model.rl[2], model.ru[2]) = (19 - 2 * y, 21.5 - 2 * y)
        let side = (3 * y + 10_000) / 10
        (model.rl[3], model.ru[3]) = (side, side)
        return Case(
            model: model, point: [-1, 0, 4.5, -3, y], optimum: 2 * y + 3.75, allowance: 1e-12 * 2 * y,
            text: "(58531, x4 \(y))")
    }

    /// `x + v ≥ X + V` with v ≤ V takes x and v with it. `0.3·x + 3·y ≤ 0.3·X + 3·Y` with y ≥ Y gives x its
    /// upper end, behind a side of 3e8 to 4e9, and `x + w − 4·u ≤ X − 4·U` with u ≤ U reads x. One point is
    /// left: x = X, v = V, y = Y, u = U, w = 0.
    static func behindAForcingRow(_ seed: UInt64) -> Case {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0xF0)
        let quarters = g.integer(in: 40_000_000...360_000_000), large = g.integer(in: 100_000_000...1_400_000_000)
        let (x, y) = (Double(quarters) / 4, Double(large))
        let (u, v) = (Double(g.integer(in: 2...9)), Double(g.integer(in: 10_000_000...90_000_000)))
        var model = Support.Model()
        (model.n, model.m, model.integer) = (5, 3, [0])
        model.entries = [(0, 1, 0.3), (0, 2, 3), (1, 1, 1), (1, 3, 1), (2, 1, 1), (2, 4, 1), (2, 0, -4)]
        (model.c, model.xl, model.xu) = ([3, 0.5, -1, 1, -2], [0, 0, y, 0, 0], [u, 3 * x, 2 * y, v, 5])
        (model.rl, model.ru) = ([-.infinity, x + v, -.infinity], [Double(3 * quarters + 120 * large) / 40, .infinity, x - 4 * u])
        return Case(
            model: model, point: [u, x, y, v, 0], optimum: 3 * u + 0.5 * x - y + v, allowance: 1e-12 * y,
            text: "(forcing, x \(x), y \(y), u \(u), v \(v))")
    }

    /// The siblings of the two other models (`ReducedEnds.behindLargeSides`), with their points.
    static func behindLargeSides(_ seed: UInt64) -> Case {
        let made = ReducedEnds.behindLargeSides(seed)
        let y = made.model.xl[4]
        let x = (made.model.ru[0] * 1000 + 16_750).rounded() / 1000
        return Case(
            model: made.model, point: seed % 2 == 0 ? [2, 3, -1, x, y] : [2, -2, 2.4523809523809523, 2.8214285714285716, y],
            optimum: made.optimum, allowance: made.allowance, text: made.text)
    }
}

@Suite("The ends of the reducing presolve behind large sides")
struct OpenEndsTests {
    typealias Support = ReviewMPR03Group

    /// Behind `presolve: .reduce` a model answers what its numbers as typed have, through either simplex:
    /// the 400 siblings of the findings through primal nodes (`behindLargeSidesNoAnswerIsLost` has the dual
    /// ones); 200 siblings of seed 78427; and 200 of seed 94423 with `15·x3 + 2·x4 ≥ …` for its equation,
    /// which leaves the same one point. Before the repair 28 of the 200 siblings of 94423 and 83 of those of
    /// 5911 had no optimum, 28 of the 200 of 78427 through either simplex, and 26 and 64 of the last 200.
    @Test func noModelBehindLargeSidesLosesItsPoint() async {
        var lost = [0, 0, 0, 0]
        func check(_ made: OpenEnds.Case, _ kind: Int, _ seed: UInt64, primal: Bool) async {
            let answer = await Support.search(made.model, presolve: .reduce, primal: primal)
            let good = answer.status == "optimal" && abs(answer.objective - made.optimum) <= made.allowance && answer.miss <= 1
            if !good { lost[kind] += 1 }
            #expect(good, "seed \(seed), primal \(primal): \(answer.text) for \(made.optimum) \(made.text)")
        }
        for seed in 0..<UInt64(400) { await check(OpenEnds.behindLargeSides(seed), Int(seed % 2), seed, primal: true) }
        for seed in 0..<UInt64(200) {
            var atLeast = OpenEnds.behindLargeSides(2 * seed)
            atLeast.model.ru[3] = .infinity
            for primal in [false, true] {
                await check(OpenEnds.behindAnEquation(seed), 2, seed, primal: primal)
                await check(atLeast, 3, seed, primal: primal)
            }
        }
        print("behind large sides, .reduce: lost \(lost) of [200, 200, 400, 400]")
    }

    /// The box that the reducing presolve leaves has the point of the numbers as typed: 3,000 siblings of the
    /// three models, without a search. A column that has left stood at that point, or is not asked.
    @Test func theReducedProblemHasThePointAsTyped() {
        var out = 0
        var worst = 0.0
        for seed in 0..<UInt64(3000) {
            let made = seed % 3 == 2 ? OpenEnds.behindAnEquation(seed) : OpenEnds.behindLargeSides(seed)
            let pre = Presolve.run(made.model.lp, mode: .reduceMILP, options: .init(rules: .milp))
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): \(reason) \(made.text)")
                continue
            }
            for (k, j) in pre.columnOrigin.enumerated() {
                let value = made.point[Int(j)]
                let miss = Swift.max(pre.reduced.xl[k] - value, value - pre.reduced.xu[k])
                worst = Swift.max(worst, miss)
                if miss > 1e-9 { out += 1 }
                #expect(miss <= 1e-9, "seed \(seed): x\(j) = \(value) is out by \(miss) \(made.text)")
            }
        }
        print("the point as typed: outside the box of \(out) of 3000, at most by \(worst)")
    }

    /// The optimum of the numbers as typed (an exact simplex over fractions), through either simplex.
    static func check(_ seed: UInt64, _ optimum: Double) async {
        for primal in [false, true] {
            let answer = await Support.search(Support.model(seed), presolve: .reduce, primal: primal)
            #expect(answer.status == "optimal", "seed \(seed), primal \(primal): \(answer.text)")
            #expect(
                abs(answer.objective - optimum) <= 1e-6 * Swift.max(1, abs(optimum)),
                "seed \(seed), primal \(primal): \(answer.text) for \(optimum)")
            #expect(answer.miss <= 1, "seed \(seed), primal \(primal): \(answer.text)")
        }
    }

    /// A column that a rule puts on its end gives the rows that read it what the run rounded in that end. With
    /// the distance to the bound that the run works with, x4 = 0.75 of seed 5347, behind a side of 4.5e8, gave
    /// a row 3.6e-6 too much, and with what the end is open by 4.5e-7: the search took no point that misses
    /// the row by that, and ended "feasible" at 299999997.867, right before the repair.
    @Test func aColumnPutOnItsEndGivesTheRowsWhatTheRunRounded() async { await Self.check(5_347, 299999997.3333333) }

    /// A row that is forcing takes a column behind a large side with it and puts it where the row holds: 200
    /// models with one point each, through either simplex.
    @Test func aForcingRowBehindALargeSideKeepsThePoint() async {
        var lost = 0, fired = 0
        for seed in 0..<UInt64(200) {
            let made = OpenEnds.behindAForcingRow(seed)
            let pre = Presolve.run(made.model.lp, mode: .reduceMILP, options: .init(rules: .milp))
            if pre.steps.contains(where: { if case .forcingRow = $0 { true } else { false } }) { fired += 1 }
            for primal in [false, true] {
                let answer = await Support.search(made.model, presolve: .reduce, primal: primal)
                let good = answer.status == "optimal" && abs(answer.objective - made.optimum) <= made.allowance && answer.miss <= 1
                if !good { lost += 1 }
                #expect(good, "seed \(seed), primal \(primal): \(answer.text) for \(made.optimum) \(made.text)")
            }
        }
        print("a forcing row behind a large side, .reduce: lost \(lost) of 400, taken in \(fired) of 200")
        #expect(fired > 100, "\(fired)")
    }

    /// Seed 69688 was right before the repair and has to stay so: 15 columns down a chain of ratio 10 and
    /// sides of 7.5e9. A candidate that moved the ends out by the half units for the run as well, and kept
    /// every two ends that meet, called it infeasible.
    @Test func aLongChainBehindLargeSidesKeepsItsOptimum() async { await Self.check(69_688, 74999956664.375) }

    /// The engine gets the nearer of the two ends: a column that stops on it pays the distance at its cost.
    /// With the run's own end the two answers were −1.14286627 and 1.81249448, right before.
    @Test(arguments: [(68_983, -8.0 / 7), (114_211, 1.8125)] as [(UInt64, Double)])
    func theEngineGetsTheNearerOfTheTwoEnds(_ seed: UInt64, _ optimum: Double) async { await Self.check(seed, optimum) }

    /// A row that is left with one column gives an end inside the one that the run works with and outside
    /// the one that was computed; the column leaves on the inner one, as before. On the other one the two
    /// answers were −2.12501461 and −0.75000858.
    @Test(arguments: [(57_091, -2.125), (81_379, -0.75)] as [(UInt64, Double)])
    func anInnerEndIsNotLostToTheNextRow(_ seed: UInt64, _ optimum: Double) async { await Self.check(seed, optimum) }

    /// A column that its row pins, x4 = 3e8 open by 2.8e-8, is fixed there, as before, and so are those of
    /// 100 siblings. With both ends kept, seed 58531 ended "feasible".
    @Test func aColumnThatARowPinsKeepsItsOneValue() async {
        await Self.check(58_531, 600000003.75)
        for seed in 0..<UInt64(100) {
            let made = OpenEnds.pinned(seed)
            let answer = await Support.search(made.model, presolve: .reduce)
            #expect(
                answer.status == "optimal" && abs(answer.objective - made.optimum) <= made.allowance && answer.miss <= 1,
                "seed \(seed): \(answer.text) for \(made.optimum) \(made.text)")
        }
    }

    /// An end that is beyond the column's other bound even when it is moved out is judged as computed. Seed
    /// 80326 has no point: x4 ≥ 1.001 for x4 ≤ 1. Moved out, that end is not worth writing beside x4 = 1, and
    /// without the judgement the answer was −33 with a bound missed by 7e-9.
    @Test func aModelWithoutAPointIsStillCalledSo() async {
        for primal in [false, true] {
            let answer = await Support.search(Support.model(80_326), presolve: .reduce, primal: primal)
            #expect(answer.status == "infeasible", "primal \(primal): \(answer.text)")
        }
    }
}

/// Met by the pass that made the tests above, and not repaired by it: it is not about the presolve.
@Suite("Finding: through primal nodes the default search loses a model with one point")
struct OnePointThroughPrimalNodesFindingTests {
    /// The models of `aForcingRowBehindALargeSideKeepsThePoint`, by the default search (`presolve: .boundsOnly`).
    /// Through dual nodes all 200 are right; through primal nodes seeds 56 and 134 are "infeasible".
    @Test func theDefaultSearchFindsTheOnePointThroughPrimalNodes() async {
        for seed in 0..<UInt64(200) {
            let made = OpenEnds.behindAForcingRow(seed)
            let answer = await ReviewMPR03Group.search(made.model, presolve: .boundsOnly, primal: true)
            #expect(answer.status == "optimal", "seed \(seed): \(answer.text) for \(made.optimum) \(made.text)")
        }
    }
}
