// The two repairs of group PRE-22 (rules P2, P3 and P4 as bound changes, M2 of specification
// v0.2 §7.3), after the group's review.
//
// Part A: rule P3 fixes an integer column of a forcing row only where the bound on the row's
// true distance is below the column's step, `|d| + E < |a_ij|`
// (`slack_below_step_forces_integer`, `fixing_forced_integers_keeps_opt`,
// `seen_plus_unseen_bounds_slack`, `slack_equal_step_not_forced` in
// `verification/lean/BoundRulesAsBounds.lean`, section E).
//
// Part B: a side that P2 freed is judged again over the final bounds of the run; where one
// no longer holds, the run is made again with that row kept (`end_check_keeps_opt`,
// `restoring_alone_is_not_enough`, section F).
//
// The models of the review are copied here by their numbers (`ReviewPRE22Models` is in
// another test target).

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal
import ZTronLPTestSupport

@Suite("Presolve: the repairs of M2 (PRE-22)")
struct PresolveM2RepairTests {
    typealias Rules = Presolve.Options.Rules
    static let inf = Double.infinity
    /// P3 alone, with the rounding of rule 6: what shows the rule without M1, P2 and P4.
    static let p3Alone: Rules = [.integerRounding, .forcingRows]

    static func model(
        rows: Int, _ entries: [(row: Int, col: Int, value: Double)], c: [Double], xl: [Double], xu: [Double],
        rl: [Double], ru: [Double], integer: [Int32] = []
    ) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows, cols: c.count, entries), c: c, xl: xl, xu: xu,
            rl: rl, ru: ru, integerColumns: integer)
    }

    // MARK: - Part A: P3 and the step of an integer column

    /// Finding 1 of the review: `5e-8·x + y ≤ 101000 + 9e-8`, x an integer in
    /// [2e10, 2e10 + 1], y in [1e5, 1e5 + 5e-4], `min −x + y`. The slack 9e-8 is rounding by
    /// σ and ρ, and it is 1.8 steps of x: x = 2e10 + 1 satisfies the row.
    static func integerRoom(integer: Bool = true, lowerSide: Bool = false) -> CompiledLP {
        let s: Double = lowerSide ? -1 : 1
        return model(
            rows: 1, [(0, 0, s * 5e-8), (0, 1, s * 1)], c: [-1, 1], xl: [2e10, 1e5], xu: [2e10 + 1, 1e5 + 5e-4],
            rl: [lowerSide ? -(101000 + 9e-8) : -inf], ru: [lowerSide ? inf : 101000 + 9e-8],
            integer: integer ? [0] : [])
    }

    /// The reviewer's model in a default run of mode `.boundsOnly`: x keeps its upper bound
    /// 2e10 + 1 (its coefficient 5e-8 is not above the reach 9e-8), and the continuous y is
    /// fixed at 1e5 as before (the per-column reading). With y fixed the row cannot bind, P2
    /// frees it and P4 then takes x to 2e10 + 1 (cost −1, no lock): the lower bound of x may
    /// rise, the upper one stays. P3 alone leaves x in [2e10, 2e10 + 1].
    @Test func p3LeavesAnIntegerColumnWhoseStepTheSlackReaches() {
        let alone = Presolve.run(Self.integerRoom(), mode: .boundsOnly, options: .init(rules: Self.p3Alone))
        #expect(alone.reduced.xl == [2e10, 1e5] && alone.reduced.xu == [2e10 + 1, 1e5], "P3 alone: \(alone.reduced.xl) to \(alone.reduced.xu)")
        #expect(alone.statistics.fired(.forcingRows) == 1 && alone.statistics.boundsTightened == 1)
        let pre = Presolve.run(Self.integerRoom(), mode: .boundsOnly)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl[0] >= 2e10 && pre.reduced.xu[0] == 2e10 + 1, "x: \(pre.reduced.xl[0]) to \(pre.reduced.xu[0])")
        #expect(pre.reduced.xl[1] == 1e5 && pre.reduced.xu[1] == 1e5, "y: \(pre.reduced.xl[1]) to \(pre.reduced.xu[1])")
    }

    /// The same row written as `≥` on the negated coefficients: forcing at its lower side.
    @Test func p3LeavesThatIntegerColumnOnTheLowerSideToo() {
        let pre = Presolve.run(Self.integerRoom(lowerSide: true), mode: .boundsOnly)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl[0] >= 2e10 && pre.reduced.xu[0] == 2e10 + 1, "x: \(pre.reduced.xl[0]) to \(pre.reduced.xu[0])")
        #expect(pre.reduced.xl[1] == 1e5 && pre.reduced.xu[1] == 1e5, "y: \(pre.reduced.xl[1]) to \(pre.reduced.xu[1])")
    }

    /// Not refused, exactly forcing: `x + y ≤ 1e10 + 3` with x an integer in
    /// [1e10, 1e10 + 5] and y an integer in [3, 9]. L = 1e10 + 3 exactly, d = 0, the reach is
    /// 0 and below every step: P3 fixes both columns, the one with the bound 1e10 too.
    @Test func anExactlyForcingRowStillFixesAnIntegerColumnWithALargeBound() {
        let lp = Self.model(
            rows: 1, [(0, 0, 1), (0, 1, 1)], c: [-1, -1], xl: [1e10, 3], xu: [1e10 + 5, 9],
            rl: [-Self.inf], ru: [1e10 + 3], integer: [0, 1])
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.p3Alone))
        #expect(pre.reduced.xl == [1e10, 3] && pre.reduced.xu == [1e10, 3])
        #expect(pre.statistics.fired(.forcingRows) == 1 && pre.statistics.boundsTightened == 2)
        // The default run arrives at the same bounds (there M1 meets the row first).
        let byDefault = Presolve.run(lp, mode: .boundsOnly)
        #expect(byDefault.reduced.xl == [1e10, 3] && byDefault.reduced.xu == [1e10, 3])
    }

    /// Not refused, the usual case: `x1 + x2 + x3 ≥ 6` with three integers in [0, 2] is
    /// forcing at its lower side with d = 0; `2·x1 + x2 − x3 ≤ −2` likewise at its upper
    /// side (L = 0 + 0 − 2). Every column is fixed, as before.
    @Test func aForcingRowOverSmallIntegerColumnsFixesAllOfThem() {
        let lower = Self.model(
            rows: 1, [(0, 0, 1), (0, 1, 1), (0, 2, 1)], c: [1, 1, 1], xl: [0, 0, 0], xu: [2, 2, 2],
            rl: [6], ru: [Self.inf], integer: [0, 1, 2])
        var pre = Presolve.run(lower, mode: .boundsOnly, options: .init(rules: Self.p3Alone))
        #expect(pre.reduced.xl == [2, 2, 2] && pre.reduced.xu == [2, 2, 2])
        #expect(pre.statistics.fired(.forcingRows) == 1 && pre.statistics.boundsTightened == 3)
        let upper = Self.model(
            rows: 1, [(0, 0, 2), (0, 1, 1), (0, 2, -1)], c: [1, 1, 1], xl: [0, 0, 0], xu: [2, 2, 2],
            rl: [-Self.inf], ru: [-2], integer: [0, 1, 2])
        pre = Presolve.run(upper, mode: .boundsOnly, options: .init(rules: Self.p3Alone))
        #expect(pre.reduced.xl == [0, 0, 2] && pre.reduced.xu == [0, 0, 2])
        #expect(pre.statistics.fired(.forcingRows) == 1 && pre.statistics.boundsTightened == 3)
    }

    /// The edge, in doubles that are exact: `2⁻²⁴·x + y ≤ 2¹⁸ + s` with x an integer in
    /// [2⁴¹, 2⁴¹ + 1] and y in [2¹⁷, 2¹⁷ + 1]. L = 2¹⁷ + 2¹⁷ = 2¹⁸ exactly (no rounding: E is
    /// 0), the unit in the last place of 2¹⁸ is 2⁻³⁴, so the slack s is the d the test
    /// reads, exactly. σ is 1e-12·(2¹⁸ + s) = 2.6e-7 and ρ is 1e-10·2¹⁷ = 1.3e-5, both above
    /// the step 2⁻²⁴ = 6e-8, which is below the feasibility tolerance of the first test.
    /// - s = 2⁻²⁴ − 2⁻³⁴, one unit below the step: x is fixed at 2⁴¹ (x = 2⁴¹ + 1 would
    ///   pass the row by 2⁻³⁴);
    /// - s = 2⁻²⁴, the step: x keeps both bounds (x = 2⁴¹ + 1, y = 2¹⁷ satisfies the row
    ///   with equality: `slack_equal_step_not_forced`).
    /// y, continuous, is fixed at 2¹⁷ in both.
    @Test func aSlackBelowTheStepFixesAndASlackAtTheStepDoesNot() {
        let step = 0x1p-24, x0 = 0x1p41, y0 = 0x1p17
        func run(_ slack: Double) -> Presolve {
            let lp = Self.model(
                rows: 1, [(0, 0, step), (0, 1, 1)], c: [-1, 1], xl: [x0, y0], xu: [x0 + 1, y0 + 1],
                rl: [-Self.inf], ru: [0x1p18 + slack], integer: [0])
            #expect(lp.ru[0] - 0x1p18 == slack && lp.xu[0] - x0 == 1)
            return Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.p3Alone))
        }
        let below = run(step - 0x1p-34)
        #expect(below.reduced.xl == [x0, y0] && below.reduced.xu == [x0, y0], "below: \(below.reduced.xu)")
        #expect(below.statistics.fired(.forcingRows) == 1 && below.statistics.boundsTightened == 2)
        let at = run(step)
        #expect(at.reduced.xl == [x0, y0] && at.reduced.xu == [x0 + 1, y0], "at the step: \(at.reduced.xu)")
        #expect(at.statistics.fired(.forcingRows) == 1 && at.statistics.boundsTightened == 1)
    }

    /// A row whose only columns to fix are integer columns the slack reaches fixes nothing
    /// and is no firing: the passes end. `2⁻²⁴·x + 2⁻²⁴·w ≤ 2¹⁸ + 2⁻²⁴`, x and w integers in
    /// [2⁴¹, 2⁴¹ + 1]: L = 2¹⁸, the slack is one step of either.
    @Test func aRowThatFixesNothingDoesNotFire() {
        let step = 0x1p-24, x0 = 0x1p41
        let lp = Self.model(
            rows: 1, [(0, 0, step), (0, 1, step)], c: [-1, -1], xl: [x0, x0], xu: [x0 + 1, x0 + 1],
            rl: [-Self.inf], ru: [0x1p18 + step], integer: [0, 1])
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.p3Alone))
        #expect(pre.reduced.xl == lp.xl && pre.reduced.xu == lp.xu)
        #expect(pre.statistics.fired(.forcingRows) == 0 && pre.statistics.boundsTightened == 0)
    }

    /// The hypothesis of `fixing_forced_integers_same_mfeasible` that the Lean report adds
    /// (`fixing_forced_needs_consistent_bounds`): the value a column is fixed at lies within
    /// the column's own bounds. `x + y ≤ 1` with x an integer in [1, 0] (the bounds cross)
    /// and y in [0, 1] reads as forcing with d = 0; `forcingRowsAsBounds()` fixes nothing.
    @Test func p3AsBoundsFixesNothingOverCrossedBounds() {
        let lp = Self.model(
            rows: 1, [(0, 0, 1), (0, 1, 1)], c: [1, 1], xl: [1, 0], xu: [0, 1], rl: [-Self.inf], ru: [1],
            integer: [0])
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: Self.p3Alone))
        #expect(ws.forcingSide(row: 0) == .upper)
        ws.forcingRowsAsBounds()
        #expect(ws.xl == [1, 0] && ws.xu == [0, 1])
        #expect(ws.statistics.fired(.forcingRows) == 0 && ws.statistics.boundsTightened == 0 && !ws.changed)
    }

    /// The hypothesis of `dominated_fix_keeps_opt_with_freed_rows` that the Lean report adds
    /// (`dominated_fix_needs_l_le_u`): xl_j ≤ u_j. A column with cost −1 and no row to hold
    /// it, an integer in [1, 0]: `dominatedColumnsAsBounds()` does not fix it at u = 0; the
    /// crossing ends the rule with a reason and the bounds stay.
    @Test func p4AsBoundsFixesNothingOverCrossedBounds() {
        let lp = Self.model(
            rows: 1, [(0, 1, 1), (0, 2, 1)], c: [-1, 0, 0], xl: [1, 0, 0], xu: [0, 1, 1], rl: [-Self.inf], ru: [5],
            integer: [0])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: [.integerRounding, .dominatedColumns]))
        let reason = ws.dominatedColumnsAsBounds()
        #expect(reason != nil)
        #expect(ws.xl[0] == 1 && ws.xu[0] == 0)
        #expect(ws.statistics.fired(.dominatedColumns) == 0)
    }

    /// The value postsolve gives each column when every column left in the reduced problem
    /// stands at its upper bound: for x of `integerRoom`, the most the presolve lets it be.
    static func top(_ pre: Presolve) -> [Double] { pre.expandPrimal(pre.reduced.xu) }

    /// Mode `.full` on the mixed model (rule P3 alone, and every default rule): the presolve
    /// must leave x = 2e10 + 1 reachable. There the row goes with its columns, so a column
    /// cannot be left out: the row is left alone.
    @Test(arguments: ["P3 alone", "default rules"])
    func modeFullKeepsTheIntegerPointOfTheMixedModel(_ which: String) {
        let options = which == "P3 alone" ? Presolve.Options(rules: [.forcingRows]) : Presolve.Options()
        for lowerSide in [false, true] {
            let pre = Presolve.run(Self.integerRoom(lowerSide: lowerSide), mode: .full, options: options)
            #expect(pre.outcome == .reduced || pre.outcome == .solved)
            let top = Self.top(pre)
            #expect(top[0] >= 2e10 + 1, "\(which), lower side \(lowerSide): the presolve holds x at \(top[0])")
            #expect(pre.statistics.fired(.forcingRows) == 0)
        }
    }

    /// Mode `.full` on the same model with no integer mark, a linear program: unchanged.
    /// The row is forcing within rounding, it goes with both columns, x at 2e10, y at 1e5.
    @Test func modeFullOnTheLinearProgramIsUnchanged() {
        for lowerSide in [false, true] {
            let pre = Presolve.run(
                Self.integerRoom(integer: false, lowerSide: lowerSide), mode: .full, options: .init(rules: [.forcingRows]))
            #expect(pre.outcome == .solved && pre.reduced.n == 0 && pre.reduced.m == 0)
            #expect(pre.statistics.fired(.forcingRows) == 1 && pre.statistics.rowsRemoved == 1)
            #expect(pre.statistics.columnsRemoved == 2)
            #expect(pre.expandPrimal([]) == [2e10, 1e5])
        }
    }

    // MARK: - Part B: a freed side judged again over the final bounds

    /// Finding 2 of the review. `min −x1 + x2 + x3` s.t.
    ///   R0: `big·x0 + x1 ≤ big + 1`
    ///   R1: `1000·x0 ≥ 1000·(1 + eps)`
    ///   R2: `x2 + x3 ≥ 1.5`
    /// x0, x1 in [0, 1], x2 an integer in [0, 3], x3 ≥ 0. R0 cannot bind over the box and P2
    /// frees it in pass 1; the singleton row R1 then gives x0 the value 1 + eps, outside
    /// the box P2 judged; P4 fixes x1 at 1 (no up-lock on the freed R0), and R0 is missed by
    /// big·eps.
    static func freedThenLoosened(big: Double = 1e6, eps: Double = 5e-8) -> CompiledLP {
        model(
            rows: 3, [(0, 0, big), (0, 1, 1), (1, 0, 1000), (2, 2, 1), (2, 3, 1)],
            c: [0, -1, 1, 1], xl: [0, 0, 0, 0], xu: [1, 1, 3, inf],
            rl: [-inf, 1000 * (1 + eps), 1.5], ru: [big + 1, inf, inf], integer: [2])
    }

    /// On the reviewer's model the first row keeps its finite side in the result, and x1 is
    /// not fixed at 1.
    @Test func aRowWhoseFreedSideNoLongerHoldsIsKept() {
        let lp = Self.freedThenLoosened()
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.ru[0] == 1e6 + 1, "R0's upper side: \(pre.reduced.ru[0])")
        #expect(!(pre.reduced.xl[1] == 1 && pre.reduced.xu[1] == 1), "x1 is fixed at 1")
        #expect(pre.reduced.xl[0] > 1 && pre.reduced.xl[0] == pre.reduced.xu[0], "x0: \(pre.reduced.xl[0]) to \(pre.reduced.xu[0])")
    }

    /// The property of part B: every row side that is finite in the model and infinite in
    /// the reduced problem of a run of mode `.boundsOnly` is satisfied by the corner of the
    /// reduced box that is worst for it, within P2's tolerance
    /// (`feasibility·min(1, max |a_ij|)`) and the rounding of the sum formed here (a
    /// relative 1e-12 of what it sums). The list of the sides that are not, empty when the
    /// property holds.
    static func freedSidesNotImplied(_ pre: Presolve, feasibility: Double = Tolerances.default.primalFeasibility) -> [String] {
        let lp = pre.original
        let box = pre.reduced
        guard pre.outcome == .reduced, box.m == lp.m, box.n == lp.n else { return [] }
        let aT = lp.aT
        var missed: [String] = []
        for i in 0..<lp.m {
            var least = 0.0, most = 0.0, largest = 0.0, summed = 0.0
            for p in aT.range(ofColumn: i) {
                let j = Int(aT.rowIndex[p])
                let a = aT.values[p]
                guard a != 0 else { continue }
                let low = a > 0 ? a * box.xl[j] : a * box.xu[j]
                let high = a > 0 ? a * box.xu[j] : a * box.xl[j]
                least += low
                most += high
                largest = Swift.max(largest, Swift.abs(a))
                summed += Swift.max(Swift.abs(low), Swift.abs(high))
            }
            let allowed = feasibility * Swift.min(1, largest) + 1e-12 * summed
            if lp.ru[i].isFinite && box.ru[i] == inf && !(most <= lp.ru[i] + allowed) {
                missed.append("row \(i) upper: the box reaches \(most), the side is \(lp.ru[i])")
            }
            if lp.rl[i].isFinite && box.rl[i] == -inf && !(least >= lp.rl[i] - allowed) {
                missed.append("row \(i) lower: the box reaches \(least), the side is \(lp.rl[i])")
            }
        }
        return missed
    }

    static func everyFreedSideIsImplied(_ pre: Presolve) -> Bool { freedSidesNotImplied(pre).isEmpty }

    /// The property on the reviewer's model.
    @Test func everyFreedSideIsImpliedOnTheReviewersModel() {
        let pre = Presolve.run(Self.freedThenLoosened(), mode: .boundsOnly)
        #expect(Self.freedSidesNotImplied(pre) == [])
    }

    /// The property over the instance families of `PresolveMILPTests`
    /// (`boundRulesKeepTheOptimumInARun`'s three).
    @Test(arguments: ["family 1, default rules", "family 2, default rules", "family 2, without M1"])
    func everyFreedSideIsImpliedOverTheFamilies(_ which: String) {
        let second = which.hasPrefix("family 2")
        let rules = which.hasSuffix("without M1") ? PresolveMILPTests.withoutM1 : Rules.all
        var failed = 0, freedOn = 0, again = 0
        for seed in 0..<UInt64(PresolveMILPTests.tighteningCount) {
            let lp = second ? PresolveMILPTests.firingInstance(seed) : PresolveMILPTests.tighteningInstance(seed)
            let options = Presolve.Options(rules: rules)
            let pre = Presolve.run(lp, mode: .boundsOnly, options: options)
            if pre.statistics.fired(.redundantRows) > 0 { freedOn += 1 }
            if Self.ranAgain(lp, pre, options: options) { again += 1 }
            if !Self.everyFreedSideIsImplied(pre) { failed += 1 }
        }
        print(
            "PRE-22 repair B everyFreedSideIsImpliedOverTheFamilies, \(which): \(PresolveMILPTests.tighteningCount) instances,",
            "P2 fired on \(freedOn), \(failed) with a freed side that is not implied, \(again) ran a second time")
        #expect(failed == 0)
    }

    /// Whether `Presolve.run` made its passes more than once on `lp`: its result `pre` then
    /// differs from what one round of passes on a fresh workspace assembles (a second round
    /// keeps a row the first freed, so a row side differs). Observed through the workspace,
    /// with no declaration of its own.
    static func ranAgain(_ lp: CompiledLP, _ pre: Presolve, options: Presolve.Options = Presolve.Options()) -> Bool {
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: options)
        guard ws.runPasses(stop: { false }) == nil else { return false }
        let once = ws.assemble().reduced
        let reduced = pre.reduced
        return once.rl != reduced.rl || once.ru != reduced.ru || once.xl != reduced.xl || once.xu != reduced.xu
    }

    /// The `seed`-th small mixed model with crossings inside the tolerance planted. 3 to 6
    /// columns in [0, u], u from 1 to 3, about half of them integers, costs from −2 to 2; 2
    /// to 4 rows `≤ ru` of two or more entries with magnitudes from 1 to 1e6, about half of
    /// them with `ru` at or one above the most the row can take (P2 frees those); and one or
    /// two columns moved out of their box by g, 1e-8 to 9e-8: by a row of one column that
    /// asks for `u + g` (or for `−g`), or by a lower bound g above the upper one; a
    /// continuous column where the model has one.
    static func plantedInstance(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &+ 0x5EED_22B0)
        let n = rng.integer(in: 3...6)
        let m = rng.integer(in: 2...4)
        var xl = [Double](repeating: 0, count: n)
        var xu = (0..<n).map { _ in Double(rng.integer(in: 1...3)) }
        let integer = (0..<n).filter { _ in rng.chance(0.5) }.map { Int32($0) }
        let c = (0..<n).map { _ in Double(rng.integer(in: -2...2)) }
        let magnitudes: [Double] = [1, 2, 3, 1e3, 1e6]
        var entries: [(row: Int, col: Int, value: Double)] = []
        var rl: [Double] = [], ru: [Double] = []
        for i in 0..<m {
            var most = 0.0
            var count = 0
            for j in 0..<n where rng.chance(0.6) || (j >= n - 2 && count < 2 - (n - 1 - j)) {
                let a = magnitudes[rng.integer(in: 0...4)] * (rng.chance(0.8) ? 1 : -1)
                entries.append((i, j, a))
                if a > 0 { most += a * xu[j] }
                count += 1
            }
            rl.append(-inf)
            ru.append(rng.chance(0.55) ? most + Double(rng.integer(in: 0...1)) : (most * rng.uniform(in: 0.3...0.9)).rounded(.down))
        }
        let gaps: [Double] = [1e-8, 5e-8, 9e-8]
        for _ in 0..<rng.integer(in: 1...2) {
            // A continuous column where there is one: an integer column moved off a whole
            // number mostly ends the run as infeasible.
            let continuous = (0..<n).filter { !integer.contains(Int32($0)) }
            let j = continuous.isEmpty ? rng.integer(in: 0...(n - 1)) : continuous[rng.integer(in: 0...(continuous.count - 1))]
            let g = gaps[rng.integer(in: 0...2)]
            let scale: Double = rng.chance(0.5) ? 1 : 1000
            switch rng.integer(in: 0...3) {
            case 0, 1:      // a row of one column asks for u + g
                entries.append((rl.count, j, scale))
                rl.append(scale * (xu[j] + g))
                ru.append(inf)
            case 2:         // a row of one column asks for −g
                entries.append((rl.count, j, scale))
                rl.append(-inf)
                ru.append(scale * (xl[j] - g))
            default:        // the bounds cross by g
                xl[j] = xu[j] + g
                if rng.chance(0.5) { xu[j] = xl[j] - g }
            }
        }
        return model(rows: rl.count, entries, c: c, xl: xl, xu: xu, rl: rl, ru: ru, integer: integer)
    }

    /// The property over 200 random mixed models with crossings inside the tolerance
    /// planted. The line printed says on how many a row was freed and how many ran a second
    /// time.
    @Test func everyFreedSideIsImpliedOverPlantedCrossings() {
        var failed = 0, freedOn = 0, again = 0, infeasible = 0
        var first: [String] = []
        for seed in 0..<UInt64(200) {
            let lp = Self.plantedInstance(seed)
            let pre = Presolve.run(lp, mode: .boundsOnly)
            if pre.outcome != .reduced { infeasible += 1; continue }
            if pre.statistics.fired(.redundantRows) > 0 { freedOn += 1 }
            if Self.ranAgain(lp, pre) { again += 1 }
            let missed = Self.freedSidesNotImplied(pre)
            if !missed.isEmpty {
                failed += 1
                if first.count < 3 { first.append("seed \(seed): \(missed.joined(separator: "; "))") }
            }
        }
        print(
            "PRE-22 repair B everyFreedSideIsImpliedOverPlantedCrossings: 200 models, \(infeasible) infeasible,",
            "P2 fired on \(freedOn), \(failed) with a freed side that is not implied, \(again) ran a second time;",
            first.joined(separator: " | "))
        #expect(failed == 0)
    }

    /// Not refused: where P2 frees a row and nothing moves a column out afterwards, the
    /// result is what it was before the repair, bit for bit: the expectations of
    /// `PresolveMILPTests/aDefaultRunFreesARedundantRow`, and the result of one round of
    /// passes on a fresh workspace.
    @Test func aFreedRowThatStaysImpliedGivesTheResultOfOneRun() {
        let lp = PresolveMILPTests.runRedundantModel
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.outcome == .reduced && pre.reduced.m == 2 && pre.reduced.n == 2)
        #expect(pre.isIdentityMapping && pre.removedRows == 0 && pre.removedColumns == 0)
        #expect(pre.reduced.rl == [-Self.inf, 0] && pre.reduced.ru == [Self.inf, 0])
        #expect(pre.reduced.xl == lp.xl && pre.reduced.xu == lp.xu && pre.reduced.a == lp.a && pre.reduced.c == lp.c)
        #expect(pre.statistics.fired(.redundantRows) == 1 && pre.statistics.rowsRemoved == 0)
        #expect(pre.statistics.columnsRemoved == 0 && pre.statistics.boundsTightened == 0)
        #expect(pre.statistics.fired(.forcingRows) == 0 && pre.statistics.fired(.dominatedColumns) == 0)
        #expect(pre.usedRulesBeyondV01 && pre.expandPrimal([0.5, 0.5]) == [0.5, 0.5])
        #expect(!Self.ranAgain(lp, pre))
        // The question is asked as often as one round asks it, and once more before the
        // problem is assembled.
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly)
        var once = 0
        _ = ws.runPasses(stop: { once += 1; return false })
        var asked = 0
        _ = Presolve.run(lp, mode: .boundsOnly, stop: { asked += 1; return false })
        #expect(asked == once + 1)
    }

    /// `stop` answered yes between the first run and the second ends the run with `nil`. On
    /// the reviewer's model one round of passes asks k times and the run once more before
    /// the freed sides are judged; the next question is the second run's first.
    @Test func stopBetweenTheFirstRunAndTheSecondEndsTheRun() {
        let lp = Self.freedThenLoosened()
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly)
        var k = 0
        #expect(ws.runPasses(stop: { k += 1; return false }) == nil)
        var asked = 0
        let stopped = Presolve.run(lp, mode: .boundsOnly, stop: { asked += 1; return asked > k + 1 })
        #expect(stopped == nil, "asked \(asked) times, one round asks \(k)")
        #expect(asked == k + 2)
        // Never answered yes: a result, and more questions than one round asks.
        asked = 0
        let whole = Presolve.run(lp, mode: .boundsOnly, stop: { asked += 1; return false })
        #expect(whole != nil && asked > k + 1, "asked \(asked) times, one round asks \(k)")
    }

    /// The third run. `min −x1` s.t.
    ///   R0: `big·x0 + x1 ≤ big + 1`        R1: `1000·x0 ≥ 1000·(1 + eps)`
    ///   R2: `big·x2 − x1 ≤ big`            R3: `1000·x2 ≥ 1000·(1 + eps)`
    /// x0, x1, x2 in [0, 1]. Over the box as given neither R0 nor R2 can bind, and both are
    /// freed in pass 1; R1 and R3 then move x0 and x2 to 1 + eps.
    /// - First run: P4 fixes x1 at 1 (cost −1; R0 is freed, R2 does not hold it back). Over
    ///   the final box R0 reaches big + 1 + big·eps and fails; R2 reaches
    ///   big + big·eps − 1 and holds.
    /// - Second run, R0 kept: x1 is held by R0 and stays below 1, so R2 reaches
    ///   big + big·eps with x1 = 0 and fails: a side the second run freed is not implied.
    /// - Third run: no row is freed. Both rows keep their sides in the result.
    /// Written after the repair (the walk by hand reads the workspace's members of the
    /// repair), so it was not seen red.
    @Test func aSecondRunThatFailsTooIsFollowedByARunThatFreesNothing() {
        let big = 1e6, eps = 5e-8
        let lp = Self.model(
            rows: 4, [(0, 0, big), (0, 1, 1), (1, 0, 1000), (2, 2, big), (2, 1, -1), (3, 2, 1000)],
            c: [0, -1, 0], xl: [0, 0, 0], xu: [1, 1, 1],
            rl: [-Self.inf, 1000 * (1 + eps), -Self.inf, 1000 * (1 + eps)], ru: [big + 1, Self.inf, big, Self.inf])
        // The three runs by hand.
        var first = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly)
        #expect(first.runPasses(stop: { false }) == nil)
        let lostFirst = first.rowsWithAFreedSideThatNoLongerHolds()
        #expect(lostFirst == [0], "first run: \(lostFirst), x \(first.xl) to \(first.xu)")
        var second = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly)
        second.rowsKeptFromFreeing = lostFirst
        #expect(second.runPasses(stop: { false }) == nil)
        let lostSecond = second.rowsWithAFreedSideThatNoLongerHolds()
        #expect(lostSecond == [2], "second run: \(lostSecond), x \(second.xl) to \(second.xu)")
        var third = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly)
        third.freesRedundantRows = false
        #expect(third.runPasses(stop: { false }) == nil)
        #expect(third.freedSides.isEmpty && third.rowsWithAFreedSideThatNoLongerHolds().isEmpty)
        let byHand = third.assemble().reduced
        // The run is the third.
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.outcome == .reduced && pre.reduced.ru == lp.ru && pre.reduced.rl == lp.rl)
        #expect(pre.reduced.xl == byHand.xl && pre.reduced.xu == byHand.xu)
        #expect(pre.statistics.fired(.redundantRows) == 0)
        #expect(!(pre.reduced.xl[1] == 1 && pre.reduced.xu[1] == 1), "x1 is fixed at 1")
        #expect(Self.freedSidesNotImplied(pre) == [])
    }
}
