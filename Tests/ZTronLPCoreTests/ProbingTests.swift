// Probing on binary columns (specification v0.2 §7.9; group PRB-01, rows PRB-01.1 to
// PRB-01.6). Each section names its row. The claims the code stands on are proved in
// `verification/lean/Probing.lean` (H1 to H7), over mixed-integer points in exact arithmetic.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct ProbingTests {
    typealias Rules = Presolve.Options.Rules

    /// A workspace of mode `.reduceMILP` that has run nothing yet.
    static func workspace(
        _ lp: CompiledLP, rules: Rules = [.fixedColumns, .probing], mode: Presolve.Mode = .reduceMILP
    ) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules))
    }

    /// `ReviewMPR01Support.fingerprint` (outcome, mapping, the reduced problem whole, the
    /// statistics, the three postsolve maps on fixed arguments) and `hasDualPostsolve`.
    static func whole(_ pre: Presolve) -> UInt64 {
        var hash = ReviewMPR01Support.fingerprint(pre)
        ReviewMPR01Support.mix("\(pre.hasDualPostsolve)", into: &hash)
        return hash
    }

    // MARK: - PRB-01.1: the bit, the literal, the order

    /// `Rules.probing` is a bit of its own, the seventeenth, in none of the named sets and
    /// not among the rules of a default run; the statistics count it apart from the others.
    @Test func probingIsOffByDefault() {
        #expect(Rules.probing.rawValue == 1 << 16)
        #expect(!Rules.all.contains(.probing))
        #expect(!Rules.milp.contains(.probing))
        #expect(!Rules.v01.contains(.probing))
        #expect(!Presolve.Options().rules.contains(.probing))
        let members: [Rules] = [
            .fixedColumns, .singletonRows, .emptyRows, .emptyColumns, .integerRounding,
            .redundantRows, .forcingRows, .dominatedColumns, .slackColumns, .freeColumnSingletons,
            .duplicateRows, .duplicateColumns, .boundTightening, .integerRows,
            .coefficientTightening, .doubletonEquations,
        ]
        for member in members { #expect(member.isDisjoint(with: .probing), "\(member.rawValue)") }

        var statistics = Presolve.Statistics()
        #expect(statistics.fired(.probing) == 0)
        statistics.count(nil, rule: .probing, boundsTightened: 0)
        #expect(statistics.fired(.probing) == 1)
        #expect(statistics.fired(.milp) == 0)
        #expect(statistics.fired(Rules.milp.union(.probing)) == 1)
        #expect(statistics.boundsTightened == 0)

        requireSendable(Literal.self)
        #expect(Literal(column: 3, complemented: true) != Literal(column: 3, complemented: false))
        #expect(Set([Literal(column: 3, complemented: true), Literal(column: 3, complemented: true)]).count == 1)
    }

    /// Five rows over four binary columns with 3, 5, 5 and 1 entries.
    static func lengths3551() -> CompiledLP {
        denseLP(
            rows: [[1, 1, 1, 1], [1, 1, 1, 0], [1, 1, 1, 0], [0, 1, 1, 0], [0, 1, 1, 0]],
            rl: [Double](repeating: -inf, count: 5), ru: [Double](repeating: 3, count: 5),
            c: [0, 0, 0, 0], xl: [0, 0, 0, 0], xu: [1, 1, 1, 1], integer: [0, 1, 2, 3])
    }

    /// The row's case: lengths 3, 5, 5, 1 order as columns 1, 2, 0, 3 (longest first, a tie
    /// to the lower index).
    @Test func theProbingOrderIsByColumnLength() {
        #expect(Self.workspace(Self.lengths3551()).probingOrder() == [1, 2, 0, 3])
    }

    /// Only an active integer column with working bounds exactly 0 and 1 is in the order,
    /// and its length is the number of its entries in active rows. Columns: 0 binary; 1 an
    /// integer in [0, 2]; 2 continuous in [0, 1]; 3 binary; 4 an integer fixed at 1; 5 binary.
    @Test func theProbingOrderTakesActiveBinaryColumnsAndCountsTheirActiveEntries() {
        let lp = denseLP(
            rows: [[1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 0], [1, 0, 0, 0, 0, 1], [0, 0, 0, 0, 0, 1]],
            rl: [Double](repeating: -inf, count: 4), ru: [Double](repeating: 9, count: 4),
            c: [0, 0, 0, 0, 0, 0], xl: [0, 0, 0, 0, 1, 0], xu: [1, 2, 1, 1, 1, 1], integer: [0, 1, 3, 4, 5])
        var workspace = Self.workspace(lp)
        // Lengths 3, 2 and 3 of the binary columns 0, 3 and 5.
        #expect(workspace.probingOrder() == [0, 5, 3])
        workspace.deactivate(column: 3)
        #expect(workspace.probingOrder() == [0, 5])
        // Without row 1, column 0 has two active entries and column 5 three.
        workspace.rowActive[1] = false
        #expect(workspace.probingOrder() == [5, 0])
        // A column whose working bounds are no longer 0 and 1 is not binary.
        workspace.setBounds(column: 5, lower: 0, upper: 0)
        #expect(workspace.probingOrder() == [0])
    }

    /// A run without `.probing` among its rules is what it was before the group, bit for
    /// bit: over 420 models (40 planted LPs and 40 planted MILPs of `PresolveMILPTests`, 300
    /// seeded mixed models, the 40 `leavingInstance`s) and four runs (mode `.reduceMILP`
    /// under `Rules.milp` and under `Rules.all`, modes `.full` and `.boundsOnly` under
    /// `Rules.milp`), the fingerprint of everything a result shows hashes to the number a
    /// scratch test computed on the tree before the group's first step (1680 lines).
    @Test func aRunWithoutProbingIsWhatItWasBeforeTheGroup() {
        let runs: [(String, Presolve.Mode, Rules)] = [
            ("reduceMILP/milp", .reduceMILP, .milp), ("reduceMILP/all", .reduceMILP, .all),
            ("full/milp", .full, .milp), ("boundsOnly/milp", .boundsOnly, .milp),
        ]
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var lines = 0
        for (name, lp) in ReviewMPR01Support.fingerprintFamilies(lps: 40, mixed: 300) {
            for (label, mode, rules) in runs {
                // (PRE-23.5: `.integerRows` joined `Rules.all` after the number was recorded;
                // the runs keep the rule sets they were recorded with.)
                // (MPR-03.6: the same for `.doubletonEquations`, whose rule joined the pass of
                // mode `.reduceMILP` after the number was recorded; the number is unchanged.
                // With the member:
                // `PresolveMILPTests.theFingerprintOfProbingsFamiliesWithTheDoubletonRule`.)
                // (§13.17 item 106: the same for the reading of rule P8 for a near multiple
                // of a column, `.left` by default since 2026-12-25; the runs keep the reading
                // they were recorded with, and the number is unchanged. By the default:
                // the same twin.)
                let pre = Presolve.run(
                    lp, mode: mode,
                    options: .init(rules: rules.subtracting([.integerRows, .doubletonEquations]), nearDuplicateColumns: .acceptedInsideRange))
                ReviewMPR01Support.mix("\(name)\t\(label)\t\(Self.whole(pre))\n", into: &hash)
                lines += 1
            }
        }
        #expect(lines == 1680)
        // Repair of 2026-12-23 (`aChainOfFreeColumnSingletonsKeepsTheOptimum`): in mode
        // `.reduceMILP` M1 writes an end of a continuous column no further in than its row
        // gives it, a unit or two in the last place from where it wrote it before; with the
        // ends as before the number is the old one.
        // Before it the fingerprint was 1_706_415_927_732_343_413.
        // Repair of 2026-12-24 (§13.17 item 89, group findings of MPR-03): in mode `.reduceMILP` a
        // column that a rule fixes goes to the end as it was computed and not to that end moved
        // outward, and an end within the rounding of a column's own is no better than that one;
        // the runs of the other modes give the bits they gave.
        // Before it the fingerprint was 9_025_194_374_920_223_457.
        // Repair of 2026-12-24 (§13.17 item 100, `theDefaultSearchHasNoValueThatNoPointHas`): in
        // mode `.boundsOnly` the engine gets the end of a continuous column as it was computed and
        // no longer that end moved outward, and rule M1 reads the end of a column from the other
        // columns of its row at the ends they were moved out from, which in mode `.reduceMILP` is
        // where a rule puts a column that it fixes. Model by model over the planted, mixed and
        // leaving families (`fingerprintFamilies(lps: 50, mixed: 300)`): the runs of mode `.full`
        // give the bits they gave; in mode `.boundsOnly` bounds of continuous columns move, each
        // by no more than 1.5e-14 of the larger of 1 and its size, and nothing else; in mode
        // `.reduceMILP` a side, a cost or the constant of the objective and a few expanded values
        // move on up to three of the planted models, by no more than 1e-14. No outcome and no
        // structure changes, and with both changes taken out the number is the old one.
        // Before it the fingerprint was 3_899_836_065_656_823_685.
        // Repair of 2026-12-24 (finding C of the closing review of PRE-15): no column is recorded as
        // improving forever for a cost that is no more than what was rounded in its numbers.
        // The planted problems 15, 22 and 37 (LP and MILP) had such a record; every other line is what it was.
        // Before it the fingerprint was 4_044_908_616_406_142_516.
        // Repair of 2026-12-25 (§13.17 item 100 (g), `aReducedSearchHasNoValueThatNoPointHas`): in
        // mode `.reduceMILP` the reduced problem has the ends of its continuous columns as they
        // were computed, where they are known well enough (`handedOnEnd(column:atUpper:)`), and
        // no longer moved outward.
        // Before it the fingerprint was 6_100_282_471_823_076_657.
        #expect(hash == 15_309_957_819_030_651_793, "a run without .probing changed: \(hash)")
    }
}

// MARK: - PRB-01.2: one probe

extension ProbingTests {
    /// A problem with zero costs.
    static func model(
        _ rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double], integer: [Int32]
    ) -> CompiledLP {
        denseLP(
            rows: rows, rl: rl, ru: ru, c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu,
            integer: integer)
    }

    /// A propagator over `lp`, propagated to `.consistent`: the base a probe starts from.
    static func base(_ lp: CompiledLP) -> LinearPropagator {
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        return propagator
    }

    /// `x + y ≤ 1` over binaries.
    static func packing() -> CompiledLP {
        model([[1, 1]], rl: [-inf], ru: [1], xl: [0, 0], xu: [1, 1], integer: [0, 1])
    }

    /// `x + y ≤ 1` with `x − y ≤ 0` over binaries: x = 1 has no point.
    static func fixedAtZero() -> CompiledLP {
        model([[1, 1], [1, -1]], rl: [-inf, -inf], ru: [1, 0], xl: [0, 0], xu: [1, 1], integer: [0, 1])
    }

    static func bounds(_ column: Int, _ lower: Double, _ upper: Double) -> ProbeOutcome.Bounds {
        ProbeOutcome.Bounds(column: column, lower: lower, upper: upper)
    }

    /// What a probe has to leave as it was.
    struct Saved: Equatable {
        var lower: [Double]
        var upper: [Double]
        var activity: RowActivity
        var queue: [Int]
        var height: Int
    }

    static func saved(_ propagator: LinearPropagator) -> Saved {
        Saved(
            lower: propagator.lower, upper: propagator.upper, activity: propagator.activity,
            queue: propagator.queue.rows, height: propagator.trail.count)
    }

    /// The row's case: on `x + y ≤ 1` the probe x = 1 reports y in [0, 0] (and x itself, in
    /// column order), and afterwards the bounds and the activities equal their saved copies.
    @Test func aProbeLeavesThePropagatorAsItWas() {
        var propagator = Self.base(Self.packing())
        let lower = propagator.lower
        let upper = propagator.upper
        let activity = propagator.activity
        let height = propagator.trail.count

        let atOne = Probing.probe(column: 0, value: 1, on: &propagator, workLimit: .max)
        #expect(atOne == .bounds([Self.bounds(0, 1, 1), Self.bounds(1, 0, 0)]))
        #expect(propagator.lower == lower)
        #expect(propagator.upper == upper)
        #expect(propagator.activity == activity)
        #expect(propagator.queue.isEmpty)
        #expect(propagator.trail.count == height)

        let atZero = Probing.probe(column: 0, value: 0, on: &propagator, workLimit: .max)
        #expect(atZero == .bounds([Self.bounds(0, 0, 0)]))
        #expect(propagator.lower == lower)
        #expect(propagator.upper == upper)
        #expect(propagator.activity == activity)
        #expect(propagator.queue.isEmpty)
        #expect(propagator.trail.count == height)

        let other = Probing.probe(column: 1, value: 1, on: &propagator, workLimit: .max)
        #expect(other == .bounds([Self.bounds(0, 0, 0), Self.bounds(1, 1, 1)]))
    }

    /// A probe without a point says `.infeasible`, takes everything back, and the next
    /// probe from the same base works.
    @Test func aProbeWithoutAPointSaysInfeasibleAndLeavesThePropagatorAsItWas() {
        var propagator = Self.base(Self.fixedAtZero())
        let before = Self.saved(propagator)
        #expect(Probing.probe(column: 0, value: 1, on: &propagator, workLimit: .max) == .infeasible)
        #expect(Self.saved(propagator) == before)
        #expect(Probing.probe(column: 0, value: 0, on: &propagator, workLimit: .max) == .bounds([Self.bounds(0, 0, 0)]))
        #expect(Self.saved(propagator) == before)
    }

    /// A probe whose propagation passes its work limit says `.limit` and takes everything
    /// back; with work enough the same probe then reports its bounds.
    @Test func aProbeOutOfWorkSaysLimitAndLeavesThePropagatorAsItWas() {
        var propagator = Self.base(Self.packing())
        let before = Self.saved(propagator)
        #expect(Probing.probe(column: 0, value: 1, on: &propagator, workLimit: -1) == .limit)
        #expect(Self.saved(propagator) == before)
        #expect(
            Probing.probe(column: 0, value: 1, on: &propagator, workLimit: .max)
                == .bounds([Self.bounds(0, 1, 1), Self.bounds(1, 0, 0)]))
        #expect(Self.saved(propagator) == before)
    }

    /// The columns come from the trail, each once, in column order, with the bounds the
    /// probe ended with: `y − 2x ≥ 0` and `y + 2x ≤ 5` over y an integer in [0, 5] (column
    /// 0) and x binary (column 1). The probe x = 1 changes y twice, to [2, 5] and to [2, 3].
    @Test func aProbeReportsEachChangedColumnOnceInColumnOrder() {
        let lp = Self.model([[1, -2], [1, 2]], rl: [0, -inf], ru: [inf, 5], xl: [0, 0], xu: [5, 1], integer: [0, 1])
        var propagator = Self.base(lp)
        let before = Self.saved(propagator)
        #expect(before.lower == [0, 0] && before.upper == [5, 1])
        let atOne = Probing.probe(column: 1, value: 1, on: &propagator, workLimit: .max)
        #expect(atOne == .bounds([Self.bounds(0, 2, 3), Self.bounds(1, 1, 1)]))
        #expect(Self.saved(propagator) == before)
    }
}

// MARK: - PRB-01.3: both probes infeasible, one probe infeasible

extension ProbingTests {
    /// The two probes of `column`, at 1 and then at 0, and what `conclude` makes of them.
    static func probeAndConclude(
        _ column: Int, on propagator: inout LinearPropagator, workLimit: Int = .max
    ) -> ProbeConclusion {
        let atOne = Probing.probe(column: column, value: 1, on: &propagator, workLimit: .max)
        let atZero = Probing.probe(column: column, value: 0, on: &propagator, workLimit: .max)
        return Probing.conclude(
            column: column, atZero: atZero, atOne: atOne, on: &propagator,
            isInteger: propagator.lp.integerMask(), workLimit: workLimit)
    }

    /// The model of `fixedAtZero()` with `x + z ≥ 1` and `x − z ≥ 0`: x = 0 has no point
    /// either.
    static func bothInfeasible() -> CompiledLP {
        model(
            [[1, 1, 0], [1, -1, 0], [1, 0, 1], [1, 0, -1]], rl: [-inf, -inf, 1, 0], ru: [1, 0, inf, inf],
            xl: [0, 0, 0], xu: [1, 1, 1], integer: [0, 1, 2])
    }

    /// The row's first case: `x + y ≤ 1` with `x − y ≤ 0` fixes x at 0 (H3), in the
    /// propagator, which is consistent again afterwards.
    @Test func aColumnInfeasibleAtOneIsFixedAtZero() {
        var propagator = Self.base(Self.fixedAtZero())
        let conclusion = Self.probeAndConclude(0, on: &propagator)
        #expect(conclusion.state == .consistent)
        #expect(conclusion.fixedAt == 0)
        #expect(propagator.lower == [0, 0])
        #expect(propagator.upper == [0, 1])
        #expect(propagator.queue.isEmpty)
    }

    /// The mirror: `x + y ≥ 1` with `x − y ≥ 0` fixes x at 1, and the fixing is propagated:
    /// `x + w ≤ 1` then fixes w at 0.
    @Test func aColumnInfeasibleAtZeroIsFixedAtOneAndPropagated() {
        let lp = Self.model(
            [[1, 1, 0], [1, -1, 0], [1, 0, 1]], rl: [1, 0, -inf], ru: [inf, inf, 1],
            xl: [0, 0, 0], xu: [1, 1, 1], integer: [0, 1, 2])
        var propagator = Self.base(lp)
        let conclusion = Self.probeAndConclude(0, on: &propagator)
        #expect(conclusion.state == .consistent)
        #expect(conclusion.fixedAt == 1)
        #expect(propagator.lower == [1, 0, 0])
        #expect(propagator.upper == [1, 1, 0])
        #expect(propagator.queue.isEmpty)
    }

    /// The row's second case: with `x + z ≥ 1` and `x − z ≥ 0` added both probes are
    /// infeasible, which is infeasibility (H2); nothing is written into the propagator.
    @Test func aColumnInfeasibleAtBothValuesIsInfeasibility() {
        var propagator = Self.base(Self.bothInfeasible())
        let before = Self.saved(propagator)
        let atOne = Probing.probe(column: 0, value: 1, on: &propagator, workLimit: .max)
        let atZero = Probing.probe(column: 0, value: 0, on: &propagator, workLimit: .max)
        #expect(atOne == .infeasible)
        #expect(atZero == .infeasible)
        let conclusion = Probing.conclude(
            column: 0, atZero: atZero, atOne: atOne, on: &propagator,
            isInteger: propagator.lp.integerMask(), workLimit: .max)
        #expect(conclusion.state == .infeasible)
        #expect(conclusion.fixedAt == nil)
        #expect(Self.saved(propagator) == before)
    }

    /// One probe infeasible and the other out of work: the column is still fixed (H3 asks
    /// nothing of the other probe).
    @Test func oneProbeInfeasibleAndTheOtherOutOfWorkStillFixes() {
        var propagator = Self.base(Self.fixedAtZero())
        let conclusion = Probing.conclude(
            column: 0, atZero: .limit, atOne: .infeasible, on: &propagator,
            isInteger: propagator.lp.integerMask(), workLimit: .max)
        #expect(conclusion.state == .consistent)
        #expect(conclusion.fixedAt == 0)
        #expect(propagator.upper == [0, 1])
    }

    /// The same on the model where the other value has no point either: the propagation
    /// of the fixing finds it, and that is infeasibility.
    @Test func aFixingWhosePropagationFindsNoPointIsInfeasibility() {
        var propagator = Self.base(Self.bothInfeasible())
        let conclusion = Probing.conclude(
            column: 0, atZero: .limit, atOne: .infeasible, on: &propagator,
            isInteger: propagator.lp.integerMask(), workLimit: .max)
        #expect(conclusion.state == .infeasible)
    }

    /// The propagation of a fixing that passes its work limit: the column stays fixed, and
    /// the conclusion says `.limit`, on which probing stops (rows are still queued).
    @Test func aFixingWhosePropagationRunsOutOfWorkStopsProbing() {
        var propagator = Self.base(Self.fixedAtZero())
        let conclusion = Self.probeAndConclude(0, on: &propagator, workLimit: -1)
        #expect(conclusion.state == .limit)
        #expect(conclusion.fixedAt == 0)
        #expect(propagator.lower[0] == 0 && propagator.upper[0] == 0)
        #expect(!propagator.queue.isEmpty)
    }

    /// A probe that ended at its limit concludes nothing by itself: with no probe
    /// infeasible the propagator stays as it was.
    @Test func aProbeOutOfWorkConcludesNothingByItself() {
        var propagator = Self.base(Self.fixedAtZero())
        let before = Self.saved(propagator)
        let cases: [(ProbeOutcome, ProbeOutcome)] = [
            (.limit, .limit), (.limit, .bounds([Self.bounds(0, 1, 1)])), (.bounds([Self.bounds(0, 0, 0)]), .limit),
        ]
        for (atZero, atOne) in cases {
            let conclusion = Probing.conclude(
                column: 0, atZero: atZero, atOne: atOne, on: &propagator,
                isInteger: propagator.lp.integerMask(), workLimit: .max)
            #expect(conclusion.state == .consistent)
            #expect(conclusion.fixedAt == nil)
            #expect(Self.saved(propagator) == before)
        }
    }

    /// Only a binary column is concluded on (`Probing.lean`, H7 (b) and (c)).
    /// (b) `2x + y = 1` with x continuous in [0, 1] and y in [−0.9995, 0.9995]: both probes
    /// are infeasible and (0.5, 0) is a point. (c) `x + y ≥ 2` with `x − y ≥ 1`, x an integer
    /// in [0, 2] and y binary: x = 0 and x = 1 have no point, (2, 0) is one.
    @Test func onlyABinaryColumnIsConcludedOn() {
        let continuous = Self.model([[2, 1]], rl: [1], ru: [1], xl: [0, -0.9995], xu: [1, 0.9995], integer: [])
        let wide = Self.model([[1, 1], [1, -1]], rl: [2, 1], ru: [inf, inf], xl: [0, 0], xu: [2, 1], integer: [0, 1])
        for lp in [continuous, wide] {
            var propagator = Self.base(lp)
            let before = Self.saved(propagator)
            let atOne = Probing.probe(column: 0, value: 1, on: &propagator, workLimit: .max)
            let atZero = Probing.probe(column: 0, value: 0, on: &propagator, workLimit: .max)
            #expect(atOne == .infeasible)
            #expect(atZero == .infeasible)
            let conclusion = Probing.conclude(
                column: 0, atZero: atZero, atOne: atOne, on: &propagator,
                isInteger: lp.integerMask(), workLimit: .max)
            #expect(conclusion.state == .consistent)
            #expect(conclusion.fixedAt == nil)
            #expect(Self.saved(propagator) == before)
        }
    }
}

// MARK: - PRB-01.4: the hull of the two branches

extension ProbingTests {
    /// `z − 2x ≤ 3` and `z + 6x ≤ 10` over x binary (column 0) and z in [0, 10] (column 1).
    /// The base propagation leaves z ≤ 5, the probe x = 1 z ≤ 4, the probe x = 0 z ≤ 3.
    static func hullModel(integerZ: Bool) -> CompiledLP {
        model(
            [[-2, 1], [6, 1]], rl: [-inf, -inf], ru: [3, 10], xl: [0, 0], xu: [1, 10],
            integer: integerZ ? [0, 1] : [0])
    }

    /// The row's case, and the case in which the hull is what tightens.
    ///
    /// On the row's model, `z − 2x ≤ 3` with z in [0, 10], z ≤ 5 holds after probing, but
    /// it is the base propagation that finds it (the row's own bound over x ≤ 1, rule M1):
    /// the probe x = 1 then changes nothing on z, the probe x = 0 gives z ≤ 3, and a column
    /// changed in one probe only keeps its bounds. With `z + 6x ≤ 10` beside it both probes
    /// tighten z (to 4 and to 3) and the hull, z ≤ 4, is tighter than the base's 5.
    @Test func theHullOfTwoBranchesTightensAThirdColumn() {
        var single = Self.base(
            Self.model([[-2, 1]], rl: [-inf], ru: [3], xl: [0, 0], xu: [1, 10], integer: [0, 1]))
        #expect(single.upper == [1, 5])
        let nothing = Self.probeAndConclude(0, on: &single)
        #expect(nothing.hullSides == 0)
        #expect(single.lower == [0, 0])
        #expect(single.upper == [1, 5])

        var propagator = Self.base(Self.hullModel(integerZ: true))
        #expect(propagator.upper == [1, 5])
        let conclusion = Self.probeAndConclude(0, on: &propagator)
        #expect(conclusion.state == .consistent)
        #expect(conclusion.fixedAt == nil)
        #expect(conclusion.hullSides == 1)
        #expect(propagator.lower == [0, 0])
        #expect(propagator.upper == [1, 4])
        #expect(propagator.queue.isEmpty)

        // A continuous z: the same hull, with the allowance of the rows on it.
        var continuous = Self.base(Self.hullModel(integerZ: false))
        let relaxed = Self.probeAndConclude(0, on: &continuous)
        #expect(relaxed.hullSides == 1)
        #expect(continuous.upper[1] >= 4 && continuous.upper[1] <= 4 + 1e-6)
        #expect(continuous.upper[0] == 1)
        #expect(continuous.lower == [0, 0])
    }

    /// `z + 7x ≤ 10`: the probe x = 1 gives z ≤ 3, the probe x = 0 leaves z as it is. A
    /// column changed in one probe only keeps its bounds (its hull is the base's bound).
    @Test func aColumnChangedInOneProbeOnlyKeepsItsBounds() {
        var propagator = Self.base(
            Self.model([[7, 1]], rl: [-inf], ru: [10], xl: [0, 0], xu: [1, 10], integer: [0, 1]))
        let before = Self.saved(propagator)
        #expect(before.upper == [1, 10])
        let conclusion = Self.probeAndConclude(0, on: &propagator)
        #expect(conclusion.state == .consistent)
        #expect(conclusion.hullSides == 0)
        #expect(Self.saved(propagator) == before)
    }

    /// A probe that ended at its limit contributes nothing: the other probe's bounds are
    /// not a hull.
    @Test func aProbeOutOfWorkContributesNothingToTheHull() {
        var propagator = Self.base(Self.hullModel(integerZ: true))
        let before = Self.saved(propagator)
        let atOne = Probing.probe(column: 0, value: 1, on: &propagator, workLimit: .max)
        let atZero = Probing.probe(column: 0, value: 0, on: &propagator, workLimit: .max)
        #expect(atOne == .bounds([Self.bounds(0, 1, 1), Self.bounds(1, 0, 4)]))
        #expect(atZero == .bounds([Self.bounds(0, 0, 0), Self.bounds(1, 0, 3)]))
        for (zero, one) in [(atZero, ProbeOutcome.limit), (ProbeOutcome.limit, atOne)] {
            let conclusion = Probing.conclude(
                column: 0, atZero: zero, atOne: one, on: &propagator,
                isInteger: propagator.lp.integerMask(), workLimit: .max)
            #expect(conclusion.state == .consistent)
            #expect(conclusion.hullSides == 0)
            #expect(Self.saved(propagator) == before)
        }
    }

    /// Both sides of one column: `1 ≤ z − 2x ≤ 3`, `z + 6x ≤ 10`, `z + 3x ≥ 2`. The base
    /// leaves z in [1, 5], x = 1 gives [3, 4], x = 0 gives [2, 3]; the hull is [2, 4].
    @Test func theHullTakesBothSidesOfAColumn() {
        let lp = Self.model(
            [[-2, 1], [6, 1], [3, 1]], rl: [1, -inf, 2], ru: [3, 10, inf], xl: [0, 0], xu: [1, 10],
            integer: [0, 1])
        var propagator = Self.base(lp)
        #expect(propagator.lower == [0, 1])
        #expect(propagator.upper == [1, 5])
        let conclusion = Self.probeAndConclude(0, on: &propagator)
        #expect(conclusion.state == .consistent)
        #expect(conclusion.hullSides == 2)
        #expect(propagator.lower == [0, 2])
        #expect(propagator.upper == [1, 4])
        #expect(propagator.queue.isEmpty)
    }

    /// A hull that is no tighter than the bound in place is not written
    /// (`hull_loosening_counterexample`: both probes leave z ≤ 100 where z ≤ 5 stands; the
    /// outcomes are made by hand, a propagator's probe never reports a looser bound).
    @Test func aHullThatIsNoTighterIsNotWritten() {
        var propagator = Self.base(Self.hullModel(integerZ: true))
        let before = Self.saved(propagator)
        let conclusion = Probing.conclude(
            column: 0, atZero: .bounds([Self.bounds(0, 0, 0), Self.bounds(1, -3, 100)]),
            atOne: .bounds([Self.bounds(0, 1, 1), Self.bounds(1, -7, 100)]), on: &propagator,
            isInteger: propagator.lp.integerMask(), workLimit: .max)
        #expect(conclusion.state == .consistent)
        #expect(conclusion.hullSides == 0)
        #expect(Self.saved(propagator) == before)
    }

    /// The hull is propagated, and a propagation that finds no point is infeasibility:
    /// `z + w ≥ 12` over integers in [0, 10], with outcomes made by hand that leave z ≤ 5
    /// and w ≤ 5 in both branches of x.
    @Test func aHullWhosePropagationFindsNoPointIsInfeasibility() {
        let lp = Self.model(
            [[0, 1, 1]], rl: [12], ru: [inf], xl: [0, 0, 0], xu: [1, 10, 10], integer: [0, 1, 2])
        var propagator = Self.base(lp)
        #expect(propagator.lower == [0, 2, 2])
        let conclusion = Probing.conclude(
            column: 0, atZero: .bounds([Self.bounds(0, 0, 0), Self.bounds(1, 2, 5), Self.bounds(2, 2, 5)]),
            atOne: .bounds([Self.bounds(0, 1, 1), Self.bounds(1, 2, 5), Self.bounds(2, 2, 5)]), on: &propagator,
            isInteger: propagator.lp.integerMask(), workLimit: .max)
        #expect(conclusion.hullSides == 2)
        #expect(conclusion.state == .infeasible)
    }
}

// MARK: - PRB-01.5: implications as edges

extension ProbingTests {
    static func pairs(_ edges: [(Literal, Literal)]) -> [[Literal]] { edges.map { [$0.0, $0.1] } }

    /// One row over the binaries x (column 0) and y (column 1).
    static func twoBinaries(_ row: [Double], rl: Double, ru: Double) -> CompiledLP {
        model([row], rl: [rl], ru: [ru], xl: [0, 0], xu: [1, 1], integer: [0, 1])
    }

    /// The row's three cases and the fourth of the table: `x + y ≤ 1` gives (x, y);
    /// `x − y ≤ 0` gives (x, ȳ); `x + y ≥ 1` gives (x̄, ȳ); `x − y ≥ 0` gives (x̄, y)
    /// (`edge_one_zero`, `edge_one_one`, `edge_zero_one`, `edge_zero_zero`). An edge is a
    /// pair of literals that are not both 1; it writes nothing into the propagator.
    @Test func implicationsBecomeEdges() {
        let x = Literal(column: 0, complemented: false)
        let notX = Literal(column: 0, complemented: true)
        let y = Literal(column: 1, complemented: false)
        let notY = Literal(column: 1, complemented: true)
        let cases: [(CompiledLP, [[Literal]])] = [
            (Self.twoBinaries([1, 1], rl: -inf, ru: 1), [[x, y]]),
            (Self.twoBinaries([1, -1], rl: -inf, ru: 0), [[x, notY]]),
            (Self.twoBinaries([1, 1], rl: 1, ru: inf), [[notX, notY]]),
            (Self.twoBinaries([1, -1], rl: 0, ru: inf), [[notX, y]]),
        ]
        for (index, (lp, expected)) in cases.enumerated() {
            var propagator = Self.base(lp)
            let before = Self.saved(propagator)
            let conclusion = Self.probeAndConclude(0, on: &propagator)
            #expect(Self.pairs(conclusion.edges) == expected, "case \(index)")
            #expect(conclusion.state == .consistent, "case \(index)")
            #expect(conclusion.fixedAt == nil && conclusion.hullSides == 0, "case \(index)")
            #expect(Self.saved(propagator) == before, "case \(index)")
        }
        // The probed column's literal comes first: probing y on `x + y ≤ 1` gives (y, x).
        var propagator = Self.base(Self.packing())
        #expect(Self.pairs(Self.probeAndConclude(1, on: &propagator).edges) == [[y, x]])
        // The workspace has the list they collect in, empty before probing has run.
        #expect(Self.workspace(Self.packing()).probingEdges.isEmpty)
    }

    /// An edge goes to a binary column only: `2x + w ≤ 2` with w an integer in [0, 2] fixes
    /// w at 0 in the probe x = 1, and no edge is made; nor to a continuous column that an
    /// outcome (made by hand) fixes at 0.
    @Test func noEdgeGoesToAColumnThatIsNotBinary() {
        let lp = Self.model(
            [[2, 1, 0], [1, 0, 1]], rl: [-inf, -inf], ru: [2, 1], xl: [0, 0, 0], xu: [1, 2, 1], integer: [0, 1])
        var propagator = Self.base(lp)
        #expect(propagator.upper == [1, 2, 1])
        let atOne = Probing.probe(column: 0, value: 1, on: &propagator, workLimit: .max)
        guard case .bounds(let list) = atOne else {
            Issue.record("the probe x = 1 ended \(atOne)")
            return
        }
        #expect(list.contains(Self.bounds(1, 0, 0)))
        #expect(Self.probeAndConclude(0, on: &propagator).edges.isEmpty)
        let byHand = Probing.conclude(
            column: 0, atZero: .bounds([Self.bounds(0, 0, 0)]),
            atOne: .bounds([Self.bounds(0, 1, 1), Self.bounds(1, 0, 0), Self.bounds(2, 0, 0)]), on: &propagator,
            isInteger: lp.integerMask(), workLimit: .max)
        #expect(byHand.edges.isEmpty)
    }

    /// `x + y ≤ 1` with `y − x ≤ 0`: both probes fix y at 0, so the hull fixes it, and a
    /// column that is fixed in the base gets no edge.
    @Test func noEdgeGoesToAColumnTheHullFixed() {
        let lp = Self.model([[1, 1], [-1, 1]], rl: [-inf, -inf], ru: [1, 0], xl: [0, 0], xu: [1, 1], integer: [0, 1])
        var propagator = Self.base(lp)
        #expect(propagator.upper == [1, 1])
        let conclusion = Self.probeAndConclude(0, on: &propagator)
        #expect(conclusion.hullSides == 1)
        #expect(conclusion.edges.isEmpty)
        #expect(propagator.upper == [1, 0])
    }

    /// A probe that ended at its limit gives no edge; the other probe's implications are
    /// edges all the same.
    @Test func aProbeOutOfWorkGivesNoEdgeAndTheOtherProbeKeepsIts() {
        let x = Literal(column: 0, complemented: false)
        let notX = Literal(column: 0, complemented: true)
        let y = Literal(column: 1, complemented: false)
        let notY = Literal(column: 1, complemented: true)
        var covering = Self.base(Self.twoBinaries([1, 1], rl: 1, ru: inf))
        let atZero = Probing.probe(column: 0, value: 0, on: &covering, workLimit: .max)
        let atOne = Probing.probe(column: 0, value: 1, on: &covering, workLimit: .max)
        let mask = covering.lp.integerMask()
        let fromZero = Probing.conclude(
            column: 0, atZero: atZero, atOne: .limit, on: &covering, isInteger: mask, workLimit: .max)
        #expect(Self.pairs(fromZero.edges) == [[notX, notY]])
        let fromOne = Probing.conclude(
            column: 0, atZero: .limit, atOne: atOne, on: &covering, isInteger: mask, workLimit: .max)
        #expect(fromOne.edges.isEmpty)

        var implying = Self.base(Self.twoBinaries([1, -1], rl: -inf, ru: 0))
        let implied = Probing.probe(column: 0, value: 1, on: &implying, workLimit: .max)
        let kept = Probing.conclude(
            column: 0, atZero: .limit, atOne: implied, on: &implying, isInteger: mask, workLimit: .max)
        #expect(Self.pairs(kept.edges) == [[x, notY]])
        _ = y
    }

    /// A column that is fixed gives no edge: on `x + y ≥ 1`, `x + w ≤ 1`, `x − w ≤ 0` the
    /// probe x = 1 is infeasible and the probe x = 0 fixes y at 1. x is fixed at 0, the
    /// propagation fixes y at 1 in the base, and there is nothing left to say with x̄.
    @Test func aColumnThatIsFixedGivesNoEdge() {
        let lp = Self.model(
            [[1, 1, 0], [1, 0, 1], [1, 0, -1]], rl: [1, -inf, -inf], ru: [inf, 1, 0],
            xl: [0, 0, 0], xu: [1, 1, 1], integer: [0, 1, 2])
        var propagator = Self.base(lp)
        let conclusion = Self.probeAndConclude(0, on: &propagator)
        #expect(conclusion.fixedAt == 0)
        #expect(conclusion.edges.isEmpty)
        #expect(propagator.lower == [0, 1, 0])
        #expect(propagator.upper == [0, 1, 1])
    }
}

// MARK: - PRB-01.6: probing in the presolve

extension ProbingTests {
    /// One run of the passes on a workspace of mode `.reduceMILP`, as `Presolve.run` makes
    /// its first, with the work factor of probing set when one is given. The result is
    /// `nil` for a run that ended infeasible.
    static func passes(
        _ lp: CompiledLP, rules: Rules, factor: Int? = nil
    ) -> (result: Presolve?, workspace: PresolveWorkspace) {
        var workspace = Self.workspace(lp, rules: rules)
        if let factor { workspace.probingWorkFactor = factor }
        if workspace.runPasses(stop: { false }) != nil { return (nil, workspace) }
        return (workspace.assemble(), workspace)
    }

    /// `min −x` over `x + y ≤ 1` and `x − y ≤ 0`, binaries: the column of PRB-01.3, with a
    /// cost that keeps the dominated-columns rule from fixing it.
    static func planted() -> CompiledLP {
        denseLP(
            rows: [[1, 1], [1, -1]], rl: [-inf, -inf], ru: [1, 0], c: [-1, 0], xl: [0, 0], xu: [1, 1],
            integer: [0, 1])
    }

    /// Two copies of `planted()` side by side: columns 0 and 2 are fixed at 0 by probing.
    static func twoBlocks() -> CompiledLP {
        denseLP(
            rows: [[1, 1, 0, 0], [1, -1, 0, 0], [0, 0, 1, 1], [0, 0, 1, -1]],
            rl: [-inf, -inf, -inf, -inf], ru: [1, 0, 1, 0], c: [-1, 0, -1, 0],
            xl: [0, 0, 0, 0], xu: [1, 1, 1, 1], integer: [0, 1, 2, 3])
    }

    /// A model on which P8 merges two columns before probing runs. x binary (column 0);
    /// z1 in [0, 4] and z2 in [1, 4], continuous duplicates (columns 1, 2); w in [0, 6]
    /// (column 3); p, q binaries (columns 4, 5) with the planted fixing of p.
    /// `z1 + z2 + 6.5x ≤ 8`, `z1 + z2 − w ≥ 0`, `p + q ≤ 1`, `p − q ≤ 0`;
    /// `min −10x + z1 + z2 − 3w − p`. The optimum is −13 at x = 1, z1 + z2 = w = 1.5.
    static func merged() -> CompiledLP {
        denseLP(
            rows: [[6.5, 1, 1, 0, 0, 0], [0, 1, 1, -1, 0, 0], [0, 0, 0, 0, 1, 1], [0, 0, 0, 0, 1, -1]],
            rl: [-inf, 0, -inf, -inf], ru: [8, inf, 1, 0],
            c: [-10, 1, 1, -3, -1, 0], xl: [0, 0, 1, 0, 0, 0], xu: [1, 4, 4, 6, 1, 1], integer: [0, 4, 5])
    }

    /// `x + y ≥ 3` over binaries: no point, and only P1's test or a propagation sees it.
    static func three() -> CompiledLP {
        model([[1, 1]], rl: [3], ru: [inf], xl: [0, 0], xu: [1, 1], integer: [0, 1])
    }

    /// The row's single model of PRB-01.4, `z − 2x ≤ 3` with z in [0, 10].
    static func singleRow() -> CompiledLP {
        model([[-2, 1]], rl: [-inf], ru: [3], xl: [0, 0], xu: [1, 10], integer: [0, 1])
    }

    static func models() -> [CompiledLP] {
        var models = [planted(), twoBlocks(), merged(), hullModel(integerZ: true), singleRow(), bothInfeasible(), three()]
        for seed in UInt64(0)..<60 { models.append(ReviewMPR01Support.mixedModel(seed)) }
        return models
    }

    /// The row's first case: the column of PRB-01.3 leaves the reduced problem at 0, and
    /// the statistics count the firing.
    @Test func aPlantedImpliedFixingIsFound() {
        let lp = Self.planted()
        let without = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.fixedColumns]))
        #expect(without.columnOrigin == [0, 1])
        #expect(without.statistics.fired(.probing) == 0)

        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.fixedColumns, .probing]))
        #expect(pre.outcome == .reduced)
        #expect(pre.columnOrigin == [1])
        #expect(pre.statistics.fired(.probing) == 1)
        #expect(pre.statistics.boundsTightened == 1)
        #expect(pre.statistics.fired(.fixedColumns) == 1)
        #expect(pre.expandPrimal([1]) == [0, 1])
        #expect(pre.expandPrimal([0]) == [0, 0])
        #expect(pre.usedRulesBeyondV01)
        #expect(!pre.hasDualPostsolve)

        // Under the rules of the mode it is probing that finds it.
        let milp = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(milp.columnOrigin == [0, 1])
        let both = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Rules.milp.union(.probing)))
        #expect(!both.columnOrigin.contains(0))
        #expect(both.statistics.fired(.probing) == 1)
        #expect(both.expandPrimal(both.reduced.xl)[0] == 0)
        #expect(ReviewMPR01Support.disagreement(lp, both, tolerance: 1e-9) == nil)
    }

    /// The row's second case: with the factor 0 no probe runs, and the result, whole, is
    /// the one without the rule, under `Rules.milp` and under a rule of v0.1 alone, on the
    /// models of this file and 60 seeded mixed models. With its own factor, 50, the rule
    /// finds the planted fixing that the factor 0 does not.
    @Test func probingStopsAtItsWorkLimit() {
        for (index, lp) in Self.models().enumerated() {
            for rules in [Rules.milp, [.fixedColumns]] {
                let without = Self.passes(lp, rules: rules)
                let stopped = Self.passes(lp, rules: rules.union(.probing), factor: 0)
                #expect((without.result == nil) == (stopped.result == nil), "model \(index)")
                if let a = without.result, let b = stopped.result {
                    #expect(Self.whole(a) == Self.whole(b), "model \(index)")
                }
                #expect(stopped.workspace.probingEdges.isEmpty, "model \(index)")
            }
        }
        #expect(CoreConstants.probingWorkFactor == 50)
        #expect(Self.workspace(Self.planted()).probingWorkFactor == 50)
        #expect(Self.passes(Self.planted(), rules: [.fixedColumns, .probing]).result?.columnOrigin == [1])
        #expect(Self.passes(Self.planted(), rules: [.fixedColumns, .probing], factor: 0).result?.columnOrigin == [0, 1])
    }

    /// Wherever the work limit stops probing, what it has concluded stays and is sound: on
    /// the two blocks, for every factor from 0 to 50, a column that left the problem left
    /// at 0, the reduced optimum expands to the model's, and more work never concludes
    /// less (no column fixed at the factor 0, both at 50).
    @Test func whatProbingConcludedBeforeItsLimitStays() {
        let lp = Self.twoBlocks()
        var profile: [Int] = []
        for factor in 0...50 {
            let run = Self.passes(lp, rules: [.fixedColumns, .probing], factor: factor)
            guard let pre = run.result else {
                Issue.record("factor \(factor): the run ended infeasible")
                continue
            }
            let fixed = lp.n - pre.columnOrigin.count
            profile.append(fixed)
            let expanded = pre.expandPrimal(pre.reduced.xl)
            for j in 0..<lp.n where !pre.columnOrigin.contains(Int32(j)) {
                #expect((j == 0 || j == 2) && expanded[j] == 0, "factor \(factor), column \(j)")
            }
            #expect(pre.statistics.fired(.probing) >= fixed, "factor \(factor)")
            #expect(ReviewMPR01Support.disagreement(lp, pre, tolerance: 1e-9) == nil, "factor \(factor)")
        }
        print("PRB-01.6: columns fixed on the two blocks by work factor 0...50: \(profile)")
        #expect(profile.first == 0)
        #expect(profile.last == 2)
        #expect(profile == profile.sorted())
    }

    /// Probing stands on the working problem, not on the problem as given (brief point 1;
    /// §13.17 item 58 (a)). On `merged()` P8 merges z2 into z1, which then stands for
    /// z1 + z2 in [1, 8]. A propagator over the problem as given, fed the working bounds
    /// as M1's reading `.row` feeds them, counts z2 twice: it fixes x at 0 and calls x = 1
    /// infeasible, and x = 1 is the optimum. Probing through the presolve fixes p, leaves
    /// x alone, and the reduced optimum expands to the model's, −13 at x = 1.
    @Test func probingStandsOnTheWorkingProblemAndNotOnTheProblemAsGiven() {
        let lp = Self.merged()
        var workspace = Self.workspace(lp, rules: .milp)
        #expect(workspace.runPasses(stop: { false }) == nil)
        #expect(workspace.statistics.fired(.duplicateColumns) == 1)
        var given = LinearPropagator(lp)
        for j in 0..<lp.n where workspace.columnActive[j] {
            given.setBounds(column: j, lower: workspace.xl[j], upper: workspace.xu[j])
        }
        #expect(given.propagate(workLimit: .max) == .consistent)
        #expect(given.upper[0] == 0)
        #expect(Probing.probe(column: 0, value: 1, on: &given, workLimit: .max) == .infeasible)

        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Rules.milp.union(.probing)))
        #expect(pre.statistics.fired(.duplicateColumns) == 1)
        #expect(pre.statistics.fired(.probing) == 1)
        #expect(pre.columnOrigin.contains(0))
        #expect(!pre.columnOrigin.contains(4))
        #expect(ReviewMPR01Support.disagreement(lp, pre, tolerance: 1e-9) == nil)
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
            Issue.record("the reduced problem has no optimum")
            return
        }
        let x = pre.expandPrimal(point)
        #expect(x[0] == 1)
        #expect(x[4] == 0)
        #expect(abs(lp.objective(at: x) + 13) <= 1e-9)
    }

    /// A hull reaches the working bounds, counted as one firing and one bound; what the
    /// base propagation found before the first probe is not probing's conclusion and is
    /// not written. Under `[.fixedColumns, .probing]`, where no other rule tightens:
    /// `hullModel` ends with z ≤ 4 (the hull; the base propagation's 5 is never written);
    /// the row's single model keeps z ≤ 10 and is the run without the rule.
    @Test func aHullReachesTheWorkingBoundsAndTheBasePropagationDoesNot() {
        let hull = Self.passes(Self.hullModel(integerZ: true), rules: [.fixedColumns, .probing]).result
        #expect(hull?.reduced.xl == [0, 0])
        #expect(hull?.reduced.xu == [1, 4])
        #expect(hull?.statistics.fired(.probing) == 1)
        #expect(hull?.statistics.boundsTightened == 1)

        let single = Self.passes(Self.singleRow(), rules: [.fixedColumns, .probing]).result
        let without = Self.passes(Self.singleRow(), rules: [.fixedColumns]).result
        #expect(single?.reduced.xu == [1, 10])
        #expect(single?.statistics.fired(.probing) == 0)
        #expect(single.map(Self.whole) == without.map(Self.whole))
    }

    /// Edges collect in the workspace in its column indices, which are the given
    /// problem's: `c + x + y ≤ 2` with c fixed at 1 (column 0, removed by the pass loop) and
    /// x, y binary (columns 1, 2; 0 and 1 in the problem probing stands on). An edge is a
    /// firing and tightens no bound; the same run twice gives the same edges and result.
    @Test func edgesCollectInTheWorkspaceInItsColumnIndices() {
        let lp = denseLP(
            rows: [[1, 1, 1]], rl: [-inf], ru: [2], c: [0, 0, 0], xl: [1, 0, 0], xu: [1, 1, 1], integer: [1, 2])
        let x = Literal(column: 1, complemented: false)
        let y = Literal(column: 2, complemented: false)
        let run = Self.passes(lp, rules: [.fixedColumns, .probing])
        #expect(Self.pairs(run.workspace.probingEdges) == [[x, y], [y, x]])
        #expect(run.result?.columnOrigin == [1, 2])
        #expect(run.result?.reduced.xu == [1, 1])
        #expect(run.result?.statistics.fired(.probing) == 2)
        #expect(run.result?.statistics.boundsTightened == 0)
        let again = Self.passes(lp, rules: [.fixedColumns, .probing])
        #expect(Self.pairs(again.workspace.probingEdges) == Self.pairs(run.workspace.probingEdges))
        #expect(again.result.map(Self.whole) == run.result.map(Self.whole))
    }

    /// In modes `.boundsOnly` and `.full` the bit does nothing: with it and without it the
    /// result is the same, whole, under `Rules.milp`, under `Rules.v01` and under one rule
    /// of v0.1 (where the bit must not switch P1's test on either: `three()`).
    @Test func inModesBoundsOnlyAndFullTheBitDoesNothing() {
        for (index, lp) in Self.models().enumerated() {
            for mode in [Presolve.Mode.boundsOnly, .full] {
                for rules in [Rules.milp, Rules.v01, [.fixedColumns]] {
                    let without = Presolve.run(lp, mode: mode, options: .init(rules: rules))
                    let with = Presolve.run(lp, mode: mode, options: .init(rules: rules.union(.probing)))
                    #expect(Self.whole(with) == Self.whole(without), "model \(index), \(mode), rules \(rules.rawValue)")
                    #expect(with.outcome == without.outcome, "model \(index), \(mode), rules \(rules.rawValue)")
                }
            }
        }
    }

    /// Infeasibility that probing finds ends the presolve: both values of a column (the
    /// reason names the column), and a base propagation that finds no point before the
    /// first probe (the reason names the row, as M1's reading `.row` does).
    @Test func infeasibilityFoundByProbingEndsThePresolve() {
        let rules: Rules = [.fixedColumns, .probing]
        let both = Self.bothInfeasible()
        #expect(Presolve.run(both, mode: .reduceMILP, options: .init(rules: [.fixedColumns])).outcome == .reduced)
        let pre = Presolve.run(both, mode: .reduceMILP, options: .init(rules: rules))
        if case .infeasible(let reason) = pre.outcome {
            #expect(reason.contains(both.names.column(0)), "\(reason)")
            #expect(reason.contains("probing"), "\(reason)")
        } else {
            Issue.record("both values infeasible: \(pre.outcome)")
        }
        #expect(!pre.hasDualPostsolve)

        // `x − y ≥ 1` with the row `y ≥ 0.5`: y ≥ 1 and then x ≥ 2.
        let base = Self.model([[1, -1], [0, 1]], rl: [1, 0.5], ru: [inf, inf], xl: [0, 0], xu: [1, 1], integer: [0, 1])
        #expect(Presolve.run(base, mode: .reduceMILP, options: .init(rules: [.fixedColumns])).outcome == .reduced)
        for (lp, row) in [(base, 1), (Self.three(), 0)] {
            let outcome = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules)).outcome
            if case .infeasible(let reason) = outcome {
                #expect(reason.contains(lp.names.row(row)), "\(reason)")
                #expect(reason.contains("probing"), "\(reason)")
            } else {
                Issue.record("base propagation infeasible: \(outcome)")
            }
        }
    }

    /// Brief point 9: the model of §13.17 item 58 (g) with a binary b tied to x0, so that
    /// a probe meets the crossing. `min −x1 + y + z − 5b`; R0: `1e6·x0 + x1 ≤ 1e6 + 1`;
    /// R1: `x0 + y − (1 + 5e-8)·b ≥ 0`; R2: `z ≥ 0.5`; x0, x1 in [0, 1], y in [−1, 0], z an
    /// integer in [0, 3]. At b = 1, R1 asks x0 + y ≥ 1 + 5e-8 against x0 ≤ 1 and y ≤ 0: no
    /// point in exact arithmetic, and (1, 1, 0, 1, 1), objective −5, within the tolerance
    /// (R1 missed by 5e-8). The pass loop leaves y and b with `y − (1 + 5e-8)·b ≥ −1`; the
    /// probe b = 1 reads y ≥ 5e-8 less the row's allowance, which is no crossing for the
    /// propagator, and concludes nothing. So the run with `.probing` is the run without
    /// it, whole. The expanded optimum of each, by the oracle that holds rows to 1e-9, is
    /// (1, 1, −1, 1, 0), objective −1, the optimum in exact arithmetic; a solver that
    /// admits points within 1e-7 has b = 1 at −5 on both reduced problems alike.
    @Test func aProbeThatMeetsACrossingInsideTheToleranceConcludesNothing() {
        let lp = denseLP(
            rows: [[1e6, 1, 0, 0, 0], [1, 0, 1, 0, -(1 + 5e-8)], [0, 0, 0, 1, 0]],
            rl: [-inf, 0, 0.5], ru: [1e6 + 1, inf, inf],
            c: [0, -1, 1, 1, -5], xl: [0, 0, -1, 0, 0], xu: [1, 1, 0, 3, 1], integer: [3, 4])
        let without = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        let with = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Rules.milp.union(.probing)))
        #expect(without.columnOrigin == [2, 4])
        #expect(with.statistics.fired(.probing) == 0)
        #expect(Self.whole(with) == Self.whole(without))
        for (label, pre) in [("without", without), ("with", with)] {
            guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
                Issue.record("\(label): the reduced problem has no optimum")
                continue
            }
            let x = pre.expandPrimal(point)
            print("PRB-01 item 58 (g) with a binary, \(label) .probing: expanded \(x), objective \(lp.objective(at: x))")
            #expect(x == [1, 1, -1, 1, 0], "\(label): \(x)")
            #expect(lp.objective(at: x) == -1, "\(label)")
        }
        // The probe itself, on the reduced problem (y is column 0, b column 1).
        var propagator = Self.base(without.reduced)
        let atOne = Probing.probe(column: 1, value: 1, on: &propagator, workLimit: .max)
        if case .bounds(let list) = atOne, list.count == 2 {
            #expect(list[0].column == 0 && list[0].upper == 0)
            #expect(list[0].lower < 0 && list[0].lower > -1e-7, "\(list[0].lower)")
        } else {
            Issue.record("the probe b = 1 ended \(atOne)")
        }
    }
}

// MARK: - PRB-01.7: probing by enumeration

extension ProbingTests {
    /// How many models the row asks for: 40 in a debug build, 200 else.
    #if DEBUG
    static let enumerationCount = 40
    #else
    static let enumerationCount = 200
    #endif

    /// The `seed`-th small pure-integer model with integral data: 4 to 8 columns, each a binary
    /// (four in five) or an integer in [0, 2] or [0, 3]; 3 to 6 rows, each one of the shapes
    /// probing finds something in (a packing row `x + y ≤ 1`, an implication `x − y ≤ 0`, a
    /// cover `x + y ≥ 1`, a tie `z − k·x ≤ r`, `x + y = 1`, the pair `x − y ≤ 0`, `x + y ≤ 1`
    /// that forces x to 0) or a small row of coefficients ±1, ±2; a random cost and sense. Some
    /// seeds have no point.
    static func enumerationInstance(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &+ 0x5B01_0107)
        let n = rng.integer(in: 4...8)
        var xu = [Double](repeating: 1, count: n)
        for j in 0..<n where rng.chance(0.2) { xu[j] = Double(rng.integer(in: 2...3)) }
        let binaries = (0..<n).filter { xu[$0] == 1 }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        /// `count` distinct columns, binaries first where there are enough of them.
        func pick(_ count: Int, from pool: [Int]) -> [Int] {
            var source = pool.count >= count ? pool : Array(0..<n)
            var chosen: [Int] = []
            for _ in 0..<count {
                let k = rng.integer(in: 0...(source.count - 1))
                chosen.append(source.remove(at: k))
            }
            return chosen
        }
        func add(_ entries: [(Int, Double)], _ lower: Double, _ upper: Double) {
            var row = [Double](repeating: 0, count: n)
            for (j, v) in entries { row[j] = v }
            rows.append(row)
            rl.append(lower)
            ru.append(upper)
        }
        let wanted = rng.integer(in: 3...6)
        while rows.count < wanted {
            switch rng.integer(in: 0...7) {
            case 0:  // packing
                add(pick(rng.integer(in: 2...3), from: binaries).map { ($0, 1) }, -inf, 1)
            case 1:  // implication x ≤ y
                let c = pick(2, from: binaries)
                add([(c[0], 1), (c[1], -1)], -inf, 0)
            case 2:  // cover
                add(pick(rng.integer(in: 2...3), from: binaries).map { ($0, 1) }, 1, inf)
            case 3:  // a tie: z − k·x ≤ r
                let x = pick(1, from: binaries)[0]
                var z = rng.integer(in: 0...(n - 1))
                if z == x { z = (z + 1) % n }
                add([(z, 1), (x, -Double(rng.integer(in: 1...2)))], -inf, Double(rng.integer(in: 0...1)))
            case 4:  // exactly one
                let c = pick(2, from: binaries)
                add([(c[0], 1), (c[1], 1)], 1, 1)
            case 5:  // x ≤ y and x + y ≤ 1: x is 0
                let c = pick(2, from: binaries)
                add([(c[0], 1), (c[1], -1)], -inf, 0)
                add([(c[0], 1), (c[1], 1)], -inf, 1)
            default:  // a small row
                let c = pick(rng.integer(in: 2...4), from: Array(0..<n))
                let entries = c.map { ($0, Double(rng.chance(0.5) ? rng.integer(in: 1...2) : -rng.integer(in: 1...2))) }
                let reach = entries.reduce(0.0) { $0 + abs($1.1) * xu[$1.0] }
                let bound = Double(rng.integer(in: 0...Int(reach)))
                if rng.chance(0.5) { add(entries, -inf, bound) } else { add(entries, -bound / 2, inf) }
            }
        }
        let cost = (0..<n).map { _ in Double(rng.integer(in: -3...3)) }
        return denseLP(
            rows: rows, rl: rl, ru: ru, c: cost, xl: [Double](repeating: 0, count: n), xu: xu,
            sense: rng.chance(0.5) ? .minimize : .maximize, integer: (0..<n).map { Int32($0) })
    }

    /// The row: on 200 small models (40 in debug) with at most 8 columns, binaries and
    /// integers in [0, 3], planted so that probing has something to find:
    /// 1. under `[.fixedColumns, .probing]` in mode `.reduceMILP`, a run that ends `.infeasible`
    ///    is one where the enumeration of the original has no point; otherwise every enumerated
    ///    feasible point, restricted to the columns the result keeps, satisfies the reduced
    ///    problem's bounds and rows exactly, `expandPrimal` of it gives the point back (the
    ///    removed columns at the values they have in it), and no point has both literals of an
    ///    edge of probing at 1;
    /// 2. under `Rules.milp.union(.probing)` a run that ends `.infeasible` is one where the
    ///    enumeration has no point, and else `expandPrimal` of the enumerated optimum of the
    ///    reduced problem (`[]` where `.solved`) is integral, has `maxViolation` at most 1e-9
    ///    on the original and the original's optimal objective to 1e-9.
    @Test func probingKeepsEveryFeasiblePoint() {
        let tolerance = 1e-9
        func literal(_ l: Literal, _ point: [Double]) -> Double {
            l.complemented ? 1 - point[Int(l.column)] : point[Int(l.column)]
        }

        // Part 1.
        var infeasible1 = 0, reduced1 = 0, solved1 = 0, fired1 = 0, firings1 = 0, changed = 0, extraColumns = 0
        var withEdges = 0, edgeCount = 0, edgePointsChecked = 0, points = 0, removedChecked = 0, failed1 = 0
        for seed in 0..<UInt64(Self.enumerationCount) {
            let lp = Self.enumerationInstance(seed)
            let size = "\(lp.m) rows, \(lp.n) columns"
            guard let truth = IntegerEnumeration.feasiblePoints(of: lp) else {
                Issue.record("part 1, seed \(seed) (\(size)): no enumeration of the original")
                failed1 += 1
                continue
            }
            let rules: Rules = [.fixedColumns, .probing]
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
            let without = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .fixedColumns))
            let fired = pre.statistics.fired(.probing)
            if fired > 0 { fired1 += 1 }
            firings1 += fired
            if Self.whole(pre) != Self.whole(without) { changed += 1 }
            if case .infeasible = pre.outcome {} else if case .infeasible = without.outcome {} else {
                extraColumns += without.reduced.n - pre.reduced.n
            }
            // The edges, in the given problem's columns (the workspace carries them).
            let run = Self.passes(lp, rules: rules)
            if !run.workspace.probingEdges.isEmpty { withEdges += 1 }
            edgeCount += run.workspace.probingEdges.count
            var bad = false
            for (a, b) in run.workspace.probingEdges {
                for point in truth {
                    edgePointsChecked += 1
                    if literal(a, point) == 1 && literal(b, point) == 1 {
                        bad = true
                        #expect(Bool(false), "part 1, seed \(seed) (\(size)): the point \(point) has both literals of the edge \(a), \(b) at 1")
                    }
                }
            }
            switch pre.outcome {
            case .infeasible(let reason):
                infeasible1 += 1
                if !truth.isEmpty {
                    bad = true
                    #expect(Bool(false), "part 1, seed \(seed) (\(size)): the run says infeasible (\(reason)), the enumeration has \(truth.count) points, the first \(truth[0])")
                }
            case .reduced, .solved:
                if pre.outcome == .solved { solved1 += 1 } else { reduced1 += 1 }
                let reduced = pre.reduced
                for point in truth {
                    points += 1
                    let kept = pre.columnOrigin.map { point[Int($0)] }
                    var ok = true
                    for k in 0..<reduced.n where !(reduced.xl[k] <= kept[k] && kept[k] <= reduced.xu[k]) {
                        ok = false
                        #expect(Bool(false), "part 1, seed \(seed) (\(size)): the point \(point), kept as \(kept), is outside the bounds of reduced column \(k): [\(reduced.xl[k]), \(reduced.xu[k])]")
                    }
                    let activity = reduced.rowActivity(kept)
                    for i in 0..<reduced.m where !(reduced.rl[i] <= activity[i] && activity[i] <= reduced.ru[i]) {
                        ok = false
                        #expect(Bool(false), "part 1, seed \(seed) (\(size)): the point \(point), kept as \(kept), has activity \(activity[i]) in reduced row \(i): [\(reduced.rl[i]), \(reduced.ru[i])]")
                    }
                    let expanded = pre.expandPrimal(kept)
                    let origin = Set(pre.columnOrigin.map { Int($0) })
                    for j in 0..<lp.n {
                        if !origin.contains(j) { removedChecked += 1 }
                        if expanded[j] != point[j] {
                            ok = false
                            #expect(Bool(false), "part 1, seed \(seed) (\(size)): column \(j) of the point \(point) is \(point[j]), expandPrimal gives \(expanded[j])")
                        }
                    }
                    if !ok { bad = true }
                }
            }
            if bad { failed1 += 1 }
        }
        print("PRB-01.7 part 1 [.fixedColumns, .probing]: \(Self.enumerationCount) models: \(reduced1) reduced, \(solved1) solved, \(infeasible1) infeasible; probing fired on \(fired1) (\(firings1) firings in all), changed the result on \(changed), removed \(extraColumns) more columns in all; edges on \(withEdges) models (\(edgeCount) edges, \(edgePointsChecked) edge-point pairs checked); \(points) points compared, \(removedChecked) removed-column values compared; \(failed1) failed")
        #expect(points > 0 && fired1 * 4 >= Self.enumerationCount, "part 1: \(points) points compared, probing fired on \(fired1)")

        // Part 2.
        var infeasible2 = 0, reduced2 = 0, solved2 = 0, fired2 = 0, firings2 = 0, optima = 0, agreeInfeasible = 0, failed2 = 0
        for seed in 0..<UInt64(Self.enumerationCount) {
            let lp = Self.enumerationInstance(seed)
            let size = "\(lp.m) rows, \(lp.n) columns"
            let truth = IntegerEnumeration.optimum(of: lp)
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Rules.milp.union(.probing)))
            let fired = pre.statistics.fired(.probing)
            if fired > 0 { fired2 += 1 }
            firings2 += fired
            let point: [Double]
            switch pre.outcome {
            case .infeasible(let reason):
                infeasible2 += 1
                #expect(truth == nil, "part 2, seed \(seed) (\(size)): the run says infeasible (\(reason)), the enumeration has the optimum \(truth?.objective ?? .nan)")
                if truth != nil { failed2 += 1 }
                continue
            case .solved:
                solved2 += 1
                point = pre.expandPrimal([])
            case .reduced:
                reduced2 += 1
                guard let inner = IntegerEnumeration.optimum(of: pre.reduced) else {
                    if truth == nil, IntegerEnumeration.feasiblePoints(of: pre.reduced)?.isEmpty == true {
                        agreeInfeasible += 1  // neither has a point: the engine would say so
                    } else {
                        #expect(Bool(false), "part 2, seed \(seed) (\(size)): the reduced problem (\(pre.reduced.m) rows, \(pre.reduced.n) columns) has no enumerated optimum, the original has \(truth?.objective ?? .nan)")
                        failed2 += 1
                    }
                    continue
                }
                point = pre.expandPrimal(inner.point)
            }
            guard let truth else {
                #expect(Bool(false), "part 2, seed \(seed) (\(size)): the original has no enumerated optimum, the run is \(pre.outcome)")
                failed2 += 1
                continue
            }
            optima += 1
            var ok = true
            let objective = lp.objective(at: point)
            if !(abs(objective - truth.objective) <= tolerance) {
                ok = false
                #expect(Bool(false), "part 2, seed \(seed) (\(size)): objective \(objective) at \(point), the optimum is \(truth.objective), off by \(objective - truth.objective)")
            }
            if let j = point.indices.first(where: { point[$0] != point[$0].rounded() }) {
                ok = false
                #expect(Bool(false), "part 2, seed \(seed) (\(size)): column \(j) of the expanded point is \(point[j])")
            }
            let violation = lp.maxViolation(at: point)
            if !(violation.bounds <= tolerance && violation.rows <= tolerance) {
                ok = false
                #expect(Bool(false), "part 2, seed \(seed) (\(size)): maxViolation \(violation) at \(point)")
            }
            if !ok { failed2 += 1 }
        }
        print("PRB-01.7 part 2 [Rules.milp + .probing]: \(Self.enumerationCount) models: \(reduced2) reduced, \(solved2) solved, \(infeasible2) infeasible (\(agreeInfeasible) reduced with no point on both sides); probing fired on \(fired2) (\(firings2) firings in all); \(optima) optima compared; \(failed2) failed")
        #expect(optima > 0, "part 2: no optimum was compared")
    }
}
