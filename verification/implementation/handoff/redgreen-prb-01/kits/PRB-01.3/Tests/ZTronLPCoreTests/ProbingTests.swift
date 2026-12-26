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
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules))
                ReviewMPR01Support.mix("\(name)\t\(label)\t\(Self.whole(pre))\n", into: &hash)
                lines += 1
            }
        }
        #expect(lines == 1680)
        #expect(hash == 1_706_415_927_732_343_413, "a run without .probing changed: \(hash)")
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
