// The repair of rule M1 (bound tightening by activity, specification v0.2 §7.3, group PRE-21)
// of 2026-12-20, on the owner's word ("There were 4 problems from MIPS failing. If that can be
// fixed now … it should be"): specification §13.17 item 42 (a) and (b).
//
// (a) An integer column's implied bound is rounded inward with the run's feasibility tolerance
//     as the snap, as HiGHS does (`floor(value + feastol)` in `HPresolve.cpp` and
//     `HighsDomain.cpp`), together with the relative term of rule 6 and two units in the last
//     place of the value: `boundTighteningSnap(_:)`. The row's absolute 1e-9 was tighter than
//     the tolerance the search admits points at, and smaller than the rounding of the quotient
//     from about 1e7 on.
// (b) The pass of M1 leaves a row of one column to the singleton-row rule where that rule
//     runs, so that the pick of 2026-12-14 for a row against a bound stands.
//
// Written before the code and seen red against the rule as rows 21.2 and 21.4 had it
// (`handoff/redgreen-pre21/repair-2026-12-20/`). The statements:
// `verification/lean/BoundTightening.lean`, section 8.

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal
import ZTronLPTestSupport

@Suite("Presolve: bound tightening by activity (M1), the repair of 2026-12-20")
struct BoundTighteningRepairTests {
    typealias Rules = Presolve.Options.Rules
    static let withM1 = Rules.all.union(.boundTightening)
    static let withoutM1 = Rules.all.subtracting(.boundTightening)

    /// One integer column x in [0, 10] under `x ≤ ru` or `x ≥ rl`, after one call of M1 on the
    /// entry, at the tolerances given.
    static func oneRow(rl: Double = -inf, ru: Double = inf, tolerances: Tolerances = .default) -> (lower: Double, upper: Double) {
        let lp = denseLP(rows: [[1]], rl: [rl], ru: [ru], c: [0], xl: [0], xu: [10], integer: [0])
        var ws = PresolveWorkspace(lp, tolerances: tolerances, mode: .boundsOnly, options: .init(rules: withM1))
        ws.tighten(row: 0, column: 0)
        return (ws.xl[0], ws.xu[0])
    }

    // MARK: - (a) the snap

    /// The snap is the feasibility tolerance of the run (1e-7 by default): a value within it
    /// of an integer is read as that integer, one beyond it is rounded inward.
    /// (`BoundTightening.lean`: `snap_keeps_point_within_tolerance`,
    /// `floor_round_at_most_snap_above`.)
    @Test func theSnapIsTheFeasibilityToleranceOfTheRun() {
        #expect(Tolerances.default.primalFeasibility == 1e-7)
        #expect(Self.oneRow(ru: 3 - 5e-8) == (0, 3))
        #expect(Self.oneRow(ru: 3 - 2e-7) == (0, 2))
        #expect(Self.oneRow(rl: 2 + 5e-8) == (2, 10))
        #expect(Self.oneRow(rl: 2 + 2e-7) == (3, 10))
        // It follows the run's tolerances: ten times them, ten times the snap.
        let scaled = Tolerances().scaled(by: 10)
        #expect(scaled.primalFeasibility == 1e-6)
        #expect(Self.oneRow(ru: 3 - 5e-7, tolerances: scaled) == (0, 3))
        #expect(Self.oneRow(ru: 3 - 2e-6, tolerances: scaled) == (0, 2))
        #expect(Self.oneRow(rl: 2 + 5e-7, tolerances: scaled) == (2, 10))
        #expect(Self.oneRow(rl: 2 + 2e-6, tolerances: scaled) == (3, 10))
    }

    /// The three terms of the snap, each where it is the largest: the tolerance for small
    /// values, the relative term of rule 6 (1e-9 of the value, at most the integrality
    /// tolerance) from 100 to about 2.3e9, two units in the last place beyond.
    @Test func theSnapHasThreeTerms() {
        let lp = denseLP(rows: [[1]], rl: [-inf], ru: [1], c: [0], xl: [0], xu: [10], integer: [0])
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: Self.withM1))
        #expect(ws.boundTighteningSnap(0) == 1e-7)
        #expect(ws.boundTighteningSnap(-50) == 1e-7)
        #expect(ws.boundTighteningSnap(500) == 1e-9 * 500)
        #expect(ws.boundTighteningSnap(-1e6) == Tolerances.default.integrality)
        #expect(ws.boundTighteningSnap(6e10) == 2 * (6e10).ulp)
        #expect(ws.boundTighteningSnap(-6e10) == 2 * (6e10).ulp)
        // Never below the tolerance, the relative term or the rounding of the value itself.
        for value in [0, 1, 99, 1e3, 1e5, 1e8, 1e9, 1e10, 1e12, 1e15] {
            let snap = ws.boundTighteningSnap(value)
            #expect(snap >= 1e-7 && snap >= ws.integerSnap(value) && snap >= 2 * value.ulp, "\(value)")
        }
    }

    /// An integer point at the implied bound, at a magnitude where the quotient's own rounding
    /// is larger than the tolerance and than the integrality tolerance. Maximize x subject to
    /// `a·x + y ≤ ru`, x integer, y ≥ yl: in exact arithmetic `a·K + yl ≤ ru` with
    /// K = 59 599 268 380, and the quotient in doubles is 59599268379.99999, one unit in the
    /// last place (7.6e-6) below. Found by `handoff/redgreen-pre21/repair-2026-12-20/snap-probe.py`
    /// (fractions): with the tolerance and rule 6's term alone 41 of 20 000 such models in
    /// [1e10, 1e11) lose the point, with the third term none.
    /// (`BoundTightening.lean`: `snap_keeps_exact_point_under_rounding`.)
    @Test func anIntegerPointAtALargeMagnitudeIsKept() {
        let (k, a, yl, ru) = (59_599_268_380.0, 2.3099226869211105, 0.9582384366638186, 137669702155.82022)
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, a), (0, 1, 1.0)]), c: [-1, 0],
            sense: .maximize, xl: [0, yl], xu: [1e12, 10], rl: [-inf], ru: [ru], integerColumns: [0])
        #expect((ru - yl) / a < k, "the quotient in doubles is below K: the premise of the test")
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withM1))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xu[0] >= k, "the presolve leaves x ≤ \(pre.reduced.xu[0]), which cuts off x = \(k)")
        #expect(pre.reduced.xu[0] <= k + 1, "the bound is still a bound: \(pre.reduced.xu[0])")
    }

    // MARK: - (b) a row of one column

    /// Where the singleton-row rule runs, the pass of M1 does not take a row of one column:
    /// `2x ≤ 7` over an integer x is turned into x ≤ 3 by that rule (and rule 6), and M1
    /// fires on nothing. The answer is the one without M1.
    ///
    /// (Brought up to date in PRE-22.5, 2026-12-20: since then P4 fixes through the bounds
    /// in this mode, M2 of §7.3, and x, which has no cost and which the row does not keep
    /// from falling, is fixed at 0 after the singleton row has written x ≤ 3. The bound 3
    /// is read from the runs without `.dominatedColumns`; the runs with it follow.)
    @Test func thePassLeavesARowOfOneColumnToTheSingletonRowRule() {
        let lp = denseLP(rows: [[2]], rl: [-inf], ru: [7], c: [0], xl: [0], xu: [10], integer: [0])
        let with = Presolve.run(
            lp, mode: .boundsOnly, options: .init(rules: Self.withM1.subtracting(.dominatedColumns)))
        let without = Presolve.run(
            lp, mode: .boundsOnly, options: .init(rules: Self.withoutM1.subtracting(.dominatedColumns)))
        #expect(with.outcome == .reduced && without.outcome == .reduced)
        #expect(with.reduced.xu == [3] && with.reduced == without.reduced)
        #expect(with.statistics.fired(.boundTightening) == 0, "M1 fired \(with.statistics.fired(.boundTightening)) times")
        // With P4: x ≤ 3 by the singleton row, then x = 0; M1 still fires on nothing.
        let withP4 = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withM1))
        let withoutM1WithP4 = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withoutM1))
        #expect(withP4.outcome == .reduced && withP4.reduced.xl == [0] && withP4.reduced.xu == [0])
        #expect(withP4.reduced == withoutM1WithP4.reduced && withP4.statistics.fired(.boundTightening) == 0)
        #expect(withP4.statistics.fired(.dominatedColumns) == 1)
    }

    /// Where the singleton-row rule does not run, nobody else reads the row: M1 takes it.
    @Test func withoutTheSingletonRowRuleM1TakesTheRow() {
        let lp = denseLP(rows: [[2]], rl: [-inf], ru: [7], c: [0], xl: [0], xu: [10], integer: [0])
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: [.boundTightening]))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xu == [3])
        #expect(pre.statistics.fired(.boundTightening) == 1)
    }

    /// The models of `RowAgainstABoundEngineTests` at the level of the presolve: a row of one
    /// column that asks for a value outside the column's bound by less than the tolerance.
    /// With M1 named the run is what it is without it: the column takes the row's value (the
    /// pick of 2026-12-14).
    @Test(arguments: [
        (1000.0, 1000.000001, 1.0), (1.0, 1 + 5e-8, 1.0), (0.7, 7e11, 1e12), (250.0, 250.00001, 1.0),
    ])
    func aRowOfOneColumnAgainstABoundIsJudgedAsWithoutM1(_ model: (a: Double, rl: Double, xu: Double)) {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, model.a)]), c: [1],
            xl: [0], xu: [model.xu], rl: [model.rl], ru: [inf])
        let with = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withM1))
        let without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withoutM1))
        #expect(with.outcome == without.outcome, "with M1 \(with.outcome), without \(without.outcome)")
        #expect(with.reduced == without.reduced)
        #expect(with.statistics.fired(.boundTightening) == 0)
    }

    // MARK: - A crossing within the tolerance (review of the group, finding 1)

    /// `a·z + f` against a row end, f fixed at 1, z in [0, 1]: a row of two stored entries, so
    /// the pass of M1 takes it (in mode `.boundsOnly` a fixed column stays in the row).
    static func fixedNeighbour(
        _ a: Double, rl: Double = -Double.infinity, ru: Double = .infinity, integer: Bool = false,
        z: ClosedRange<Double> = 0...1
    ) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, a), (0, 1, 1.0)]), c: [1, 0],
            xl: [z.lowerBound, 1], xu: [z.upperBound, 1], rl: [rl], ru: [ru], integerColumns: integer ? [0] : [])
    }

    /// Where the bound a row implies lies beyond the column's other bound by no more than the
    /// feasibility tolerance, the column takes the row's value, as it does by the
    /// singleton-row rule since 2026-12-14 (the pick of HiGHS for a row of one column).
    /// `1000·z + f ≥ 1001.000001` asks for z ≥ 1.000000001 against z ≤ 1, a crossing of 1e-9.
    /// Until the repair of 2026-12-20 the crossed bounds were collapsed to the midpoint, where
    /// the row is missed by 5e-7, more than the search admits, and the default search gave up
    /// (`BoundTighteningFixedNeighbourFindingTests`). At the row's value the row holds and
    /// the column's bound is missed by 1e-9 (`BoundTightening.lean`, section 9).
    @Test func aCrossingWithinTheToleranceTakesTheRowsValue() {
        let lp = Self.fixedNeighbour(1000, rl: 1001.000001)
        let value = (1001.000001 - 1) / 1000
        #expect(value > 1 && value - 1 <= 1e-7)
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withM1))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl[0] == value && pre.reduced.xu[0] == value, "z in [\(pre.reduced.xl[0]), \(pre.reduced.xu[0])]")
        #expect(pre.statistics.fired(.boundTightening) == 1)
        // The row holds there within its tolerance; at the midpoint it does not.
        #expect(lp.maxViolation(at: [value, 1]).rows <= 1e-7)
        #expect(lp.maxViolation(at: [(1 + value) / 2, 1]).rows > 1e-7)

        // The other side, the upper bound replaced: z in [1, 2] and `1000·z + f ≤ 1000.999999`
        // ask for z ≤ 0.999999999 against z ≥ 1. (The row is the first one's size, 1001, so
        // the activity test P1 lets it through as it does the first.)
        let below = Self.fixedNeighbour(1000, ru: 1000.999999, z: 1...2)
        let low = (1000.999999 - 1) / 1000
        #expect(low < 1 && 1 - low <= 1e-7)
        let mirrored = Presolve.run(below, mode: .boundsOnly, options: .init(rules: Self.withM1))
        #expect(mirrored.outcome == .reduced)
        #expect(mirrored.reduced.xl[0] == low && mirrored.reduced.xu[0] == low, "z in [\(mirrored.reduced.xl[0]), \(mirrored.reduced.xu[0])]")
        #expect(mirrored.statistics.fired(.boundTightening) == 1)
        #expect(below.maxViolation(at: [low, 1]).rows <= 1e-7)
    }

    /// The same crossing on a row of size 1 never reaches M1: `1000·z + f ≤ 0.999999` with z in
    /// [0, 1] and f fixed at 1 has a least activity of 1, above the row's bound by 1e-6, and
    /// the activity test P1 (group PRE-11) ends the run, with M1 and without it. So M1 changes
    /// nothing on it. (The first version of the test above took this model for the mirror of
    /// its first one and failed on it in the whole suite of 2026-12-20; the mistake was the
    /// test's.) Whether P1 should let such a row through is not M1's question: at z = −1e-9
    /// the row holds and the column's bound is missed by 1e-9.
    @Test func aRowTheActivityTestRefusesIsRefusedWithoutM1Too() {
        let small = Self.fixedNeighbour(1000, ru: 0.999999)
        let with = Presolve.run(small, mode: .boundsOnly, options: .init(rules: Self.withM1))
        let without = Presolve.run(small, mode: .boundsOnly, options: .init(rules: Self.withoutM1))
        #expect(with.outcome == without.outcome, "with M1 \(with.outcome), without \(without.outcome)")
        guard case .infeasible = with.outcome else {
            Issue.record("the run with M1: \(with.outcome)")
            return
        }
        #expect(with.statistics.fired(.boundTightening) == 0)
    }

    /// Beyond the tolerance the run is infeasible as before, and an integer column's rounded
    /// bounds that cross are infeasible whatever the distance.
    @Test func aCrossingBeyondTheToleranceIsStillInfeasible() {
        let beyond = Self.fixedNeighbour(1000, rl: 1001.001)          // z ≥ 1.000001: 1e-6 beyond z ≤ 1
        if case .infeasible = Presolve.run(beyond, mode: .boundsOnly, options: .init(rules: Self.withM1)).outcome {} else {
            Issue.record("a crossing of 1e-6 is not infeasible")
        }
        let whole = Self.fixedNeighbour(2, rl: 4, integer: true)     // z ≥ 1.5, rounded to 2, against z ≤ 1
        if case .infeasible = Presolve.run(whole, mode: .boundsOnly, options: .init(rules: Self.withM1)).outcome {} else {
            Issue.record("an integer column's crossing is not infeasible")
        }
    }
}
