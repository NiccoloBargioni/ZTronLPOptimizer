// The empty-row check as revised on 2026-12-12 (specification v0.2 §4.3, §13.17 item 27;
// finding G1 of the closing review of group PRE-10; the owner: "Yes, make the empty-row check
// stricter"). A row with no column left says `rl ≤ 0 ≤ ru`; a side may miss 0 by
//
//     min( feasibility·(1 + shift),  max(feasibility, 4·ulp(shift)) + E )
//
// with shift what was moved into that bound and E the accounted rounding of that bound; the
// first number alone where the second is not known. Proof: `verification/lean/EmptyRowCheck.lean`.
// The tests here are of the rule; the failing tests it was built against are in
// PresolveReviewFindingTests.swift and SlackColumnsReviewFindingTests.swift.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCore

extension PresolveTests {
    struct EmptyRowMix {
        var state: UInt64
        init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
        mutating func next() -> UInt64 {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func pick<T>(_ xs: [T]) -> T { xs[Int(next() % UInt64(xs.count))] }
        /// An integer in [−limit, limit].
        mutating func integer(_ limit: Int64) -> Int64 { Int64(next() % UInt64(2 * limit + 1)) - limit }
    }

    /// One generated row whose columns all leave with a value: 2 to 5 columns with equal
    /// bounds and, in half of the rows, a slack that is widened away.
    struct EmptiedRow {
        var coefficients: [Double] = []
        var values: [Double] = []
        /// Integer data (times a power of two): the activity is known exactly, by `Int64`.
        var exact = false
        /// A double at or below the exact activity of the fixed columns, and one at or above.
        var below = 0.0
        var above = 0.0
        /// The compensated activity of the fixed columns and the sum of their term magnitudes,
        /// added in column order as `substitute` adds `rowShift`.
        var activity = 0.0
        var magnitude = 0.0
        var slack: (a: Double, lower: Double, upper: Double)? = nil
        /// With a slack: whether the lower side of the row is the tight one.
        var lowerTight = true

        /// The problem: the fixed columns (cost 1), then the slack (no cost), one row.
        func lp(rl: Double, ru: Double) -> CompiledLP {
            var row = coefficients, xl = values, xu = values
            var c = [Double](repeating: 1, count: values.count)
            if let slack { row.append(slack.a); xl.append(slack.lower); xu.append(slack.upper); c.append(0) }
            return denseLP(rows: [row], rl: [rl], ru: [ru], c: c, xl: xl, xu: xu)
        }

        /// The row's bounds that hold in exact arithmetic on the stored data, as tight as the
        /// construction knows them. Without a slack: `below ≤ Σ a·v ≤ above`. With a slack whose
        /// term ranges over [lo, hi] (its products are exact by construction): the tight side
        /// is the lower one, `down(below + hi) ≤ Σ a·v + a_s·s`, met with the term at hi, or
        /// the upper one, `Σ a·v + a_s·s ≤ up(above + lo)`, met with the term at lo; the other
        /// side is the same sum with the other bound of the pair, which that term meets too.
        var holdingBounds: (rl: Double, ru: Double) {
            guard let slack else { return (below, above) }
            let lo = Swift.min(slack.a * slack.lower, slack.a * slack.upper)
            let hi = Swift.max(slack.a * slack.lower, slack.a * slack.upper)
            let term = lowerTight ? hi : lo
            return (PresolveTests.sumRoundedDown(below, term), PresolveTests.sumRoundedUp(above, term))
        }
    }

    /// `fl(a + b)` or the double below it: never above the exact sum (two-sum gives the sign
    /// of what the addition rounded away).
    static func sumRoundedDown(_ a: Double, _ b: Double) -> Double {
        let s = a + b
        let bb = s - a
        let error = (a - (s - bb)) + (b - bb)
        return error < 0 ? s.nextDown : s
    }

    /// `fl(a + b)` or the double above it: never below the exact sum.
    static func sumRoundedUp(_ a: Double, _ b: Double) -> Double {
        let s = a + b
        let bb = s - a
        let error = (a - (s - bb)) + (b - bb)
        return error > 0 ? s.nextUp : s
    }

    /// Row `seed` of the family. Two kinds of data, five sizes each:
    ///
    /// - exact: integer coefficients and integer values, times a power of two for the small
    ///   sizes. The activity is an `Int64` (at most 5·1e6·1e12 = 5e18 < 2⁶³), so the doubles
    ///   next to it on either side are known. In the largest size the products exceed 2⁵³
    ///   and round in doubles.
    /// - decimal: coefficients in tenths and values in thousandths times a power of ten.
    ///   Nothing is exact; the bounds are the compensated activity moved outward by the row's
    ///   rounding floor, 4·ulp of the sum of the term magnitudes. `compensatedRowActivity` is
    ///   right to half that floor (its doc comment), so each bound holds with at least half
    ///   a floor to spare and at most a floor and a half.
    ///
    /// Terms from about 1e-6 to 1e12 (1e18 in the largest exact size). The slack has an entry
    /// of ±1, 2 or −0.5 and integer bounds times 1, 2¹⁰ or 2³³, so its products are exact.
    static func emptiedRow(_ seed: UInt64) -> EmptiedRow {
        var g = EmptyRowMix(seed)
        var row = EmptiedRow()
        let k = 2 + Int(g.next() % 4)
        row.exact = g.next() % 2 == 0
        let size = Int(g.next() % 5)
        if row.exact {
            let limits: [(a: Int64, v: Int64, exponent: Int)] = [
                (1000, 1000, -40), (1000, 1000, -20), (1000, 1000, 0), (1000, 1_000_000_000, 0),
                (1_000_000, 1_000_000_000_000, 0),
            ]
            let (aLimit, vLimit, exponent) = limits[size]
            let unit = Double(sign: .plus, exponent: exponent, significand: 1)
            var sum: Int64 = 0
            for _ in 0..<k {
                var a = g.integer(aLimit)
                if a == 0 { a = 7 }
                let v = g.integer(vLimit)
                sum += a * v
                row.coefficients.append(Double(a))
                row.values.append(Double(v) * unit)
            }
            let nearest = Double(sum)
            // `nearest` is an integer below 2⁶³, so it converts back exactly.
            row.below = (Int64(nearest) <= sum ? nearest : nearest.nextDown) * unit
            row.above = (Int64(nearest) >= sum ? nearest : nearest.nextUp) * unit
        } else {
            let power: Double = [1e-9, 1e-6, 1e-3, 1e3, 1e8][size]
            for _ in 0..<k {
                var a = g.integer(99)
                if a == 0 { a = 3 }
                row.coefficients.append(Double(a) / 10)
                row.values.append(Double(g.integer(1_000_000)) / 1000 * power)
            }
        }
        for j in 0..<k { row.magnitude += Swift.abs(row.coefficients[j] * row.values[j]) }
        row.activity = row.lp(rl: -inf, ru: inf).compensatedRowActivity(at: row.values)[0]
        if !row.exact {
            let floor = CompiledLP.roundingFloorUnits * row.magnitude.ulp
            row.below = row.activity - floor
            row.above = row.activity + floor
        }
        if g.next() % 2 == 0 {
            let unit: Double = g.pick([1, 1024, 8_589_934_592])
            let lower = Double(g.integer(5)) * unit
            row.slack = (g.pick([1, -1, 2, -0.5]), lower, lower + Double(1 + g.next() % 4) * unit)
            row.lowerTight = g.next() % 2 == 0
        }
        return row
    }

    /// The row with every column gone, as the rules leave it: the slack by P5's widening
    /// first (while the row still has its columns), then the fixed columns by rule 1.
    static func emptied(_ row: EmptiedRow, rl: Double, ru: Double) -> PresolveWorkspace? {
        var workspace = PresolveWorkspace(
            row.lp(rl: rl, ru: ru), tolerances: .default, mode: .full,
            options: .init(rules: [.fixedColumns, .emptyRows, .slackColumns]))
        guard workspace.slackColumns() == nil, workspace.fixedColumns() == nil, workspace.rowCount == [0] else { return nil }
        return workspace
    }

    static let emptyRowSides: [PresolveWorkspace.RowSide] = [.lower, .upper]

    /// 1. Never laxer. On 2,000 generated rows, with the bounds that hold and with the lower
    /// bound moved up by 1e-9 of the terms and no upper bound, the tolerance of each side is at most the
    /// relative one (`stricter_or_equal` in `EmptyRowCheck.lean`), and it is the smaller of
    /// the two numbers.
    ///
    /// Where the rounding is not known the relative number stands alone: a product that
    /// overflows (1e200·1e200) leaves the bounds at −∞ and their rounding numbers at +∞.
    ///
    /// The model of the review, by hand: what was moved is 100 + 4 + 1e10 + 1e8 =
    /// 10100000104, between 2³³ and 2³⁴, so its ulp is 2⁻¹⁹ and the floor 4·2⁻¹⁹ = 2⁻¹⁷ =
    /// 7.6e-6, above the feasibility tolerance 1e-7. Every term is an integer: nothing was
    /// rounded. The tolerance is 2⁻¹⁷, where the relative one is 1e-7·(1 + 10100000104).
    @Test func theEmptyRowToleranceIsNeverAboveTheRelativeOne() {
        var sides = 0, smaller = 0
        for seed in UInt64(0)..<2000 {
            let row = Self.emptiedRow(seed)
            let (rl, ru) = row.holdingBounds
            for missed in [false, true] {
                // The missed row has no upper bound, so that its own bounds do not cross.
                guard let workspace = Self.emptied(row, rl: missed ? rl + 1e-9 * row.magnitude : rl, ru: missed ? inf : ru) else {
                    Issue.record("seed \(seed): the row did not empty")
                    continue
                }
                for side in Self.emptyRowSides {
                    let tolerance = workspace.emptyRowTolerance(row: 0, side: side)
                    let relative = workspace.relativeEmptyRowTolerance(row: 0, side: side)
                    let explained = workspace.roundingEmptyRowTolerance(row: 0, side: side)
                    sides += 1
                    #expect(tolerance <= relative, "seed \(seed) \(side): \(tolerance) above \(relative)")
                    #expect(tolerance == Swift.min(relative, explained ?? relative), "seed \(seed) \(side)")
                    if tolerance < relative { smaller += 1 }
                }
            }
        }
        #expect(sides == 8000 && smaller > 0, "\(sides) sides, \(smaller) with a smaller tolerance")

        let lp = denseLP(rows: [[1, 1]], rl: [0], ru: [5], c: [1, 1], xl: [1e200, 3], xu: [1e200, 3])
        var unknown = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: .v01))
        unknown.substitute(row: 0, coefficient: 1e200, value: 1e200)
        #expect(unknown.rlRounding == [inf] && unknown.ruRounding == [inf])
        for side in Self.emptyRowSides {
            #expect(unknown.roundingEmptyRowTolerance(row: 0, side: side) == nil)
            #expect(unknown.emptyRowTolerance(row: 0, side: side) == unknown.relativeEmptyRowTolerance(row: 0, side: side))
        }

        let review = denseLP(
            rows: [[-1, 1, 1, -1]], rl: [10_100_000_304], ru: [10_100_000_305], c: [1, -1, 1, 0],
            xl: [-100, 4, 1e10, -1e8], xu: [-100, 4, 1e10, -1e8])
        var workspace = PresolveWorkspace(review, tolerances: .default, mode: .full, options: .init(rules: .v01))
        #expect(workspace.fixedColumns() == nil && workspace.rowCount == [0])
        #expect(workspace.rl == [200] && workspace.rlRounding == [0] && workspace.rowShift == [10_100_000_104])
        #expect(workspace.relativeEmptyRowTolerance(row: 0, side: .lower) == 1e-7 * (1 + 10_100_000_104))
        #expect(workspace.roundingEmptyRowTolerance(row: 0, side: .lower) == 0x1p-17)
        #expect(workspace.emptyRowTolerance(row: 0, side: .lower) == 0x1p-17)
    }

    /// 2. No row that holds is refused. 2,000 generated rows with the bounds that hold in
    /// exact arithmetic on the stored data (`EmptiedRow.holdingBounds`): after the slack is
    /// widened away and the fixed columns are substituted, no side is refused
    /// (`exact_side_passes_if_it_passed_before`: the stored bound is within its accounted
    /// rounding of the exact one), and the whole presolve does not call the problem
    /// infeasible either, with the rules of v0.1 and with the default rules. Some of the
    /// rows do round in the presolve's arithmetic (their accounted rounding is not 0), or the
    /// test would say nothing.
    @Test func noEmptyRowThatHoldsIsRefused() {
        var refused = 0, rounded = 0, first = ""
        for seed in UInt64(0)..<2000 {
            let row = Self.emptiedRow(seed)
            let (rl, ru) = row.holdingBounds
            guard let workspace = Self.emptied(row, rl: rl, ru: ru) else {
                Issue.record("seed \(seed): the row did not empty")
                continue
            }
            if workspace.rlRounding[0] > 0 || workspace.ruRounding[0] > 0 { rounded += 1 }
            if let reason = workspace.emptyRowViolation(0) {
                refused += 1
                if first.isEmpty { first = "seed \(seed): \(reason), rounding \(workspace.rlRounding) \(workspace.ruRounding)" }
            }
            for rules in [Presolve.Options.Rules.v01, .all] {
                if case .infeasible(let reason) = Presolve.run(row.lp(rl: rl, ru: ru), options: .init(rules: rules)).outcome {
                    refused += 1
                    if first.isEmpty { first = "seed \(seed), the whole presolve: \(reason)" }
                }
            }
        }
        #expect(refused == 0, "\(refused) refused; first: \(first)")
        #expect(rounded > 0, "\(rounded) rows with an accounted rounding")
    }

    /// 3. What is refused now, at its two ends. The rows of the family without their slacks,
    /// asked for more than they have: `activity + miss ≤ Σ a·v`.
    ///
    /// A miss within rounding passes both rules: with the miss one ulp of T, the sum of the
    /// term magnitudes, the exact bound left is at most ulp(T) (the miss) + 2·ulp(T) (the
    /// compensated activity is right to half a floor) + ulp(T) (the rounding of the bound
    /// itself) = 4·ulp(T), the floor; the stored one is within its accounted rounding of
    /// that, so it is inside the second number, and the first is never smaller than the
    /// tolerance.
    ///
    /// A miss of 1e-8 of large terms passes the old rule and not the new one: for T ≥ 1000
    /// the bound left is 1e-8·T give or take a few ulp(T), under 1e-7·(1 + T), and far above
    /// max(1e-7, 4·ulp(T)) plus the accounted rounding of at most a few ulp(T) for each of
    /// the five terms (ulp(T) ≤ 2.3e-16·T, so that sum is under 1e-7 + 1e-13·T < 1e-8·T).
    @Test func anEmptyRowIsRefusedBeyondWhatRoundingExplains() {
        var large = 0
        for seed in UInt64(0)..<2000 {
            var row = Self.emptiedRow(seed)
            row.slack = nil
            guard let within = Self.emptied(row, rl: row.activity + row.magnitude.ulp, ru: inf) else {
                Issue.record("seed \(seed): the row did not empty")
                continue
            }
            #expect(within.rl[0] <= within.relativeEmptyRowTolerance(row: 0, side: .lower), "seed \(seed): \(within.rl)")
            #expect(within.emptyRowViolation(0) == nil, "seed \(seed): \(within.rl), rounding \(within.rlRounding)")
            guard row.magnitude >= 1000, let beyond = Self.emptied(row, rl: row.activity + 1e-8 * row.magnitude, ru: inf)
            else { continue }
            large += 1
            #expect(beyond.rl[0] <= beyond.relativeEmptyRowTolerance(row: 0, side: .lower), "seed \(seed): \(beyond.rl)")
            #expect(beyond.emptyRowViolation(0) != nil, "seed \(seed): \(beyond.rl), rounding \(beyond.rlRounding)")
        }
        #expect(large > 0, "\(large) rows with terms of 1000 or more")
    }

    /// 4. The asymmetry that stays (specification §13.17 item 27 (b)): a demonstration, not
    /// a defect to repair here. The model of the review's finding G1 with a miss of 5 where
    /// it had 200:
    ///
    ///     row 0: 10100000109 ≤ −x0 + x1 + x2 − s ≤ 10100000110      row 1: x2 = 1e10
    ///     x0 = −100, x1 = 4, s in [−100000000, −99999999] with no cost
    ///
    /// The most the row can reach is 100 + 4 + 1e10 + 1e8 = 10100000104: it is missed by 5.
    ///
    /// Without P5 the row ends as a singleton row of s: −s ≥ 10100000109 − 10000000104, so
    /// s ≤ −100000005 against s ≥ −100000000. The bounds would cross by 5, which is under
    /// 1e-7·(1 + 1e8) = 10.0000001: until 2026-12-14 `normalizeBounds` made them one value
    /// and the presolve went on, not infeasible (this test was then named
    /// `demonstration_aRowThatEndsAsASingletonRowIsStillJudgedByTheRelativeRule`). Since then
    /// the singleton row is judged with s at the end of its bounds, as the empty row it is
    /// there (`singletonRows()`, `CrossedBoundsRuleTests`): missed by 5, refused, with the
    /// wording of a column whose bounds cross.
    ///
    /// With P5 the slack leaves first (rl ← 10100000109 − 1e8), the row ends with no column
    /// and `rl = 10000000109 − 100 − 4 − 1e10 = 5`. What was moved into the side is
    /// 10100000104, every term an integer: the tolerance is 2⁻¹⁷ = 7.6e-6 (1010 before the
    /// revision), and `5 ≤ 0` is refused.
    @Test func aRowThatEndsAsASingletonRowIsJudgedAsTheEmptyRowItBecomes() {
        let lp = denseLP(
            rows: [[-1, 1, 1, -1], [0, 0, 1, 0]], rl: [10_100_000_109, 1e10], ru: [10_100_000_110, 1e10],
            c: [1, -1, 1, 0], xl: [-100, 4, -inf, -100_000_000], xu: [-100, 4, inf, -99_999_999])
        #expect(lp.maxViolation(at: [-100, 4, 1e10, -1e8]).rows == 5)
        let without = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting(.slackColumns)))
        var withoutIsInfeasible = false
        if case .infeasible = without.outcome { withoutIsInfeasible = true }
        #expect(withoutIsInfeasible, "without P5: \(without.outcome)")
        if case .infeasible(let reason) = without.outcome {
            #expect(reason.contains("has lower bound") && reason.contains("above upper bound"), "\(reason)")
        }
        let with = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.union(.slackColumns)))
        guard case .infeasible(let reason) = with.outcome else {
            Issue.record("with P5: \(with.outcome)")
            return
        }
        #expect(reason.contains("has no variables left"), "\(reason)")
    }

    // MARK: Red before the empty-row check was made stricter, green since (2026-12-12)

    /// Was in `PresolveReviewFindingTests` (red: `handoff/redgreen-pre10/emptyrow/before.log`;
    /// green: `after.log`), moved here unchanged.
    ///
    /// Finding G1 of the closing review of PRE-10 on the workspace: one column of 1e10
    /// leaves `1e10 + 200 ≤ x + y`, the other leaves with 0. The bound left is 200 exactly,
    /// its accounted rounding is 0, and the check refuses the row (before the repair it did
    /// not: the tolerance was 1e-7·(1 + 1e10) = 1000).
    @Test func theEmptyRowCheckOfExactDataIsNotWiderThanItsRoundingFloor() {
        let lp = denseLP(rows: [[1, 1]], rl: [1e10 + 200], ru: [1e10 + 300], c: [0, 0], xl: [1e10, 0], xu: [1e10, 0])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: .v01))
        workspace.substitute(row: 0, coefficient: 1, value: 1e10)
        workspace.deactivate(column: 0)
        workspace.substitute(row: 0, coefficient: 1, value: 0)
        workspace.deactivate(column: 1)
        #expect(workspace.rl == [200] && workspace.ru == [300] && workspace.rlRounding == [0])
        #expect(workspace.emptyRowViolation(0) != nil, "rowShift \(workspace.rowShift)")
    }
}
