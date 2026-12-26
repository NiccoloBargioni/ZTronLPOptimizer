// Review of group PRE-22 (rules P2, P3, P4 as bound changes in mode `.boundsOnly`, M2 of
// specification v0.2 §7.3): confirmations the review rests on, and the tests that kill the
// mutants that survive the group's own tests. Target: ZTronLPCoreTests.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("PRE-22 review: confirmations")
struct ReviewPRE22ConfirmationTests {
    typealias Rules = Presolve.Options.Rules
    static let inf = Double.infinity
    var inf: Double { Double.infinity }
    static let m2: Rules = [.redundantRows, .forcingRows, .dominatedColumns]

    /// The "kind 3" model of the authors' report 2 with its integer part (the session's
    /// `PresolveM2AnswerTests`): `min x0 + x1 + x3 + x4 + x5`, `x0 + x1 ≥ 1`, `3x0 + 3x1 ≤ 20`,
    /// `x1 + 1e-4·x2 = 1`, `x1 − x3 ≥ 1 + 5e-8`, `x4 + x5 ≥ 1.5`.
    static let kind3 = denseLP(
        rows: [[1, 1, 0, 0, 0, 0], [3, 3, 0, 0, 0, 0], [0, 1, 1e-4, 0, 0, 0], [0, 1, 0, -1, 0, 0], [0, 0, 0, 0, 1, 1]],
        rl: [1, -inf, 1, 1 + 5e-8, 1.5], ru: [inf, 20, 1, inf, inf], c: [1, 1, 0, 1, 1, 1],
        xl: [0, 0, 0, 0, 0, 0], xu: [1, 1, 1e4, inf, 3, inf], integer: [4])

    /// Question C: the mechanism the authors and the session's test describe, pass by pass.
    /// Pass 1: M1 fixes x1 at the row's value 1 + 5e-8 (a crossing of its bound 1 within the
    /// tolerance), P2 frees rows 0 and 1 and the lower side of the equation, P4 fixes the
    /// costless x2 at 0 (the equation's upper side locks it up only) and x0 at 0. Pass 2: the
    /// equation's upper side is reached at 1 + 5e-8, within P2's tolerance 1e-7, and freed.
    @Test func theKind3ChainIsM1ThenP2ThenP4ThenP2() {
        let lp = Self.kind3
        var states: [String] = []
        for passes in 1...3 {
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(maxPasses: passes))
            states.append(
                "passes \(passes): \(pre.outcome) xl \(pre.reduced.xl) xu \(pre.reduced.xu) rl \(pre.reduced.rl) ru \(pre.reduced.ru) "
                    + "M1 \(pre.statistics.fired(.boundTightening)) P2 \(pre.statistics.fired(.redundantRows)) "
                    + "P3 \(pre.statistics.fired(.forcingRows)) P4 \(pre.statistics.fired(.dominatedColumns))")
        }
        for s in states { print("REVIEW-PRE22 kind3 \(s)") }
        let one = Presolve.run(lp, mode: .boundsOnly, options: .init(maxPasses: 1))
        #expect(one.reduced.xl[1] == 1 + 5e-8 && one.reduced.xu[1] == 1 + 5e-8)
        #expect(one.reduced.xl[2] == 0 && one.reduced.xu[2] == 0)
        #expect(one.reduced.rl[2] == -inf && one.reduced.ru[2] == 1)
        let all = Presolve.run(lp, mode: .boundsOnly)
        #expect(all.reduced.rl[2] == -inf && all.reduced.ru[2] == inf)
        #expect(all.statistics.fired(.redundantRows) == 5 && all.statistics.fired(.dominatedColumns) == 2)
        #expect(all.statistics.fired(.boundTightening) == 2 && all.statistics.fired(.forcingRows) == 0)
    }

    /// Question D: the passes end. On the instance families of the group's own tests (both
    /// families of `PresolveMILPTests`, 40 each in debug) and on 200 random models with
    /// fractional data, crossings within the tolerance and singleton rows, the default run at
    /// 20 passes equals the run at 200, and the smallest limit that gives the same result is
    /// printed (the most any model needs).
    @Test func thePassesEndOnTheFamilies() {
        var needed = 0, models = 0, capped = 0, busy = 0, busyWithoutM2 = 0
        var worst = ""
        let withoutM2 = Rules.all.subtracting(Self.m2)
        func check(_ lp: CompiledLP, _ name: String) {
            models += 1
            let far = Presolve.run(lp, mode: .boundsOnly, options: .init(maxPasses: 200))
            let at20 = Presolve.run(lp, mode: .boundsOnly)
            if "\(far.outcome)" != "\(at20.outcome)" || far.reduced != at20.reduced { capped += 1; print("REVIEW-PRE22 D capped: \(name)") }
            // Statistics that still grow between 20 and 200 passes: a rule fires in every pass.
            if far.statistics != at20.statistics { busy += 1; print("REVIEW-PRE22 D still firing after 20 passes: \(name)") }
            let farWithout = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: withoutM2, maxPasses: 200))
            let at20Without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: withoutM2))
            if farWithout.statistics != at20Without.statistics { busyWithoutM2 += 1 }
            for k in 1...200 {
                let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(maxPasses: k))
                if "\(pre.outcome)" == "\(far.outcome)" && pre.reduced == far.reduced {
                    if k > needed { needed = k; worst = name }
                    break
                }
            }
        }
        for seed in 0..<UInt64(PresolveMILPTests.tighteningCount) {
            check(PresolveMILPTests.tighteningInstance(seed), "family 1 seed \(seed)")
            check(PresolveMILPTests.firingInstance(seed), "family 2 seed \(seed)")
        }
        for seed in 0..<UInt64(200) {
            check(Self.nearlyCrossedModel(seed), "near seed \(seed)")
        }
        print(
            "REVIEW-PRE22 D: \(models) models, at most \(needed) passes to the final bounds (\(worst)), \(capped) differ at 200 passes;",
            "\(busy) still fire after 20 passes by default, \(busyWithoutM2) without M2")
        #expect(capped == 0 && needed < 20)
    }

    /// Fractional data, a singleton row per model that asks one column for a hair beyond its
    /// bound (within the tolerance), a row of large coefficients, costs of both signs.
    static func nearlyCrossedModel(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &+ 0x22_0D)
        let n = rng.integer(in: 3...6), m = rng.integer(in: 2...5)
        var rows: [[Double]] = []
        var rl: [Double] = [], ru: [Double] = []
        let xl = (0..<n).map { _ in Double(rng.integer(in: 0...2)) }
        let xu = xl.map { $0 + Double(rng.integer(in: 1...3)) }
        for _ in 0..<m {
            var row = (0..<n).map { _ in rng.chance(0.6) ? rng.uniform(in: -5...5) : 0 }
            if rng.chance(0.3) { row[rng.integer(in: 0...(n - 1))] = 1e6 }
            var low = 0.0, high = 0.0
            for j in 0..<n { low += Swift.min(row[j] * xl[j], row[j] * xu[j]); high += Swift.max(row[j] * xl[j], row[j] * xu[j]) }
            switch rng.integer(in: 0...3) {
            case 0: rl.append(-inf); ru.append(high + rng.uniform(in: -1e-7...1e-7))
            case 1: rl.append(low + rng.uniform(in: -1e-7...1e-7)); ru.append(inf)
            case 2: rl.append(-inf); ru.append(low + rng.uniform(in: 0...1) * (high - low))
            default: rl.append(low + rng.uniform(in: 0...0.5) * (high - low)); ru.append(inf)
            }
            rows.append(row)
        }
        // A row of one column that asks for a hair beyond the bound.
        let j = rng.integer(in: 0...(n - 1))
        var single = [Double](repeating: 0, count: n)
        single[j] = rng.chance(0.5) ? 1 : 1000
        rows.append(single)
        rl.append(single[j] * (xu[j] + rng.uniform(in: 0...9e-8)))
        ru.append(inf)
        let c = (0..<n).map { _ in rng.chance(0.3) ? 0 : rng.uniform(in: -3...3) }
        let integer = (0..<n).filter { _ in rng.chance(0.3) }.map(Int32.init)
        return denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: integer)
    }

    /// Question G, the order in the pass (rows MPR-01.3 and PRE-22.5: M1 before P2). A row that
    /// M1's bounds make redundant is freed in the same pass. `x + y ≤ 2` gives x, y ≤ 2; then
    /// `x + y ≤ 5` reaches 4 at most. Costs −1 keep P4 out (the first row locks both up).
    /// With one pass the second row is freed already; with P2 ahead of M1 it would wait for the
    /// second pass. Kills the mutant that swaps `boundTightening()` and `redundantRows()` in
    /// `runPasses`, which every test of the group passes.
    @Test func m1RunsBeforeP2InThePass() {
        let lp = denseLP(rows: [[1, 1], [1, 1]], rl: [-inf, -inf], ru: [2, 5], c: [-1, -1], xl: [0, 0], xu: [10, 10])
        let one = Presolve.run(lp, mode: .boundsOnly, options: .init(maxPasses: 1))
        #expect(one.reduced.xu == [2, 2])
        #expect(one.reduced.ru == [2, inf], "\(one.reduced.ru)")
        #expect(one.statistics.fired(.redundantRows) == 1 && one.statistics.fired(.boundTightening) == 2)
    }
}

@Suite("PRE-22 review: probe of the passes")
struct ReviewPRE22PassProbe {
    @Test func nearSeed78PassByPass() {
        let lp = ReviewPRE22ConfirmationTests.nearlyCrossedModel(78)
        print("REVIEW-PRE22 D78 model xl \(lp.xl) xu \(lp.xu) rl \(lp.rl) ru \(lp.ru) c \(lp.c) integer \(lp.integerColumns)")
        print("REVIEW-PRE22 D78 entries \((0..<lp.n).map { j in (lp.a.colStart[j]..<lp.a.colStart[j + 1]).map { p in (Int(lp.a.rowIndex[p]), lp.a.values[p]) } })")
        var previous: Presolve? = nil
        for k in [1, 2, 3, 4, 5, 6, 10, 19, 20, 21, 50, 200] {
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(maxPasses: k))
            let s = pre.statistics
            print(
                "REVIEW-PRE22 D78 passes \(k): \(pre.outcome) xl \(pre.reduced.xl) xu \(pre.reduced.xu) rl \(pre.reduced.rl) ru \(pre.reduced.ru)",
                "M1 \(s.fired(.boundTightening)) P2 \(s.fired(.redundantRows)) P3 \(s.fired(.forcingRows)) P4 \(s.fired(.dominatedColumns))",
                "singleton \(s.fired(.singletonRows)) rounding \(s.fired(.integerRounding)) bounds \(s.boundsTightened)",
                "same as before: \(previous.map { $0.reduced == pre.reduced } ?? false)")
            previous = pre
        }
        let noM2 = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Presolve.Options.Rules.all.subtracting(ReviewPRE22ConfirmationTests.m2), maxPasses: 200))
        let noM2at20 = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Presolve.Options.Rules.all.subtracting(ReviewPRE22ConfirmationTests.m2)))
        print("REVIEW-PRE22 D78 without M2: statistics equal at 20 and 200: \(noM2.statistics == noM2at20.statistics); M1 at 200 \(noM2.statistics.fired(.boundTightening)), at 20 \(noM2at20.statistics.fired(.boundTightening)); singleton at 200 \(noM2.statistics.fired(.singletonRows))")
    }
}
