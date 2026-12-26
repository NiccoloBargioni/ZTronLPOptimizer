// A row with one column that asks for a value outside its column's bounds, where the
// column is not fixed: the reading of HiGHS (the owner's word of 2026-12-14 on the closing
// review of group PRE-16, findings F1 and F2: "Yes, make the same pick as HiGHS there too").
//
// The gap is read in the column's units: the row's value less the bound. Within the
// feasibility tolerance, as an absolute number, the column takes the row's value: the row
// holds and the bound is missed by the gap. Beyond it the model is infeasible. From 2²⁷ on,
// where four units in the last place of the bound are more than the tolerance, a gap of up
// to four units is the rounding of the data and the column stays at the end of its bounds
// (the rounding floor of §4.3; HiGHS has none). A column that is fixed is judged as before:
// the row has no column left and is read in its own units.
//
// The expected answers are those of HiGHS 1.16.1's presolve on the same models (run
// 2026-12-14: verification/implementation/handoff/redgreen-crossed-bounds/highs/between/,
// 504 models with and without its presolve; `exact-row-against-a-bound.py` beside it; the
// statements over the rationals are in verification/lean/SingletonRowAgainstABound.lean).

import Foundation
import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct RowAgainstABoundTests {
    static let inf = Double.infinity
    typealias Rules = Presolve.Options.Rules
    static let ruleSets: [Rules] = [.v01, .all]

    static func isInfeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }

    /// Column z with the bounds given and cost 1, column w ≥ 0 with cost 1, the row
    /// `coefficient·z` within [rl, ru], and `z + w ≥ 0`.
    static func against(_ coefficient: Double, rl: Double, ru: Double, xl: Double, xu: Double) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, coefficient), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [xl, 0], xu: [xu, inf], rl: [rl, 0], ru: [ru, inf])
    }

    enum Family: String, CaseIterable {
        case rowAboveTheUpperBound = "a·z ≥ a·u + d, z ≤ u"
        case rowBelowTheLowerBound = "a·z ≤ a·u − d, z ≥ u"
        case equationAboveTheUpperBound = "a·z = a·u + d, z ≤ u"
        case negativeCoefficient = "−a·z ≤ −(a·u + d), z ≤ u"
        case afterAnInequality = "z ≤ u by a row, then a·z ≥ a·u + d"
    }

    /// The model of a family, the value its row asks for and the bound that value is beyond.
    /// The same arithmetic as `highs/between/run-between.py`, so the same doubles.
    static func model(_ family: Family, a: Double, u: Double, g: Double) -> (lp: CompiledLP, asked: Double, bound: Double) {
        let d = a * g
        switch family {
        case .rowAboveTheUpperBound:
            let rhs = a * u + d
            return (against(a, rl: rhs, ru: inf, xl: 0, xu: u), rhs / a, u)
        case .rowBelowTheLowerBound:
            let rhs = a * u - d
            return (against(a, rl: -inf, ru: rhs, xl: u, xu: u + 1), rhs / a, u)
        case .equationAboveTheUpperBound:
            let rhs = a * u + d
            return (against(a, rl: rhs, ru: rhs, xl: 0, xu: u), rhs / a, u)
        case .negativeCoefficient:
            let rhs = -(a * u + d)
            return (against(-a, rl: -inf, ru: rhs, xl: 0, xu: u), rhs / -a, u)
        case .afterAnInequality:
            let rhs = a * u + d
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 3, cols: 2, [(0, 0, 1), (1, 0, a), (2, 0, 1), (2, 1, 1)]), c: [1, 1],
                xl: [0, 0], xu: [inf, inf], rl: [-inf, rhs, 0], ru: [u, inf, inf])
            return (lp, rhs / a, u)
        }
    }

    static let coefficients: [Double] = [1e-3, 0.5, 1, 2, 1e3, 1e6]
    static let gaps: [Double] = [1e-9, 5e-8, 9e-8, 1.2e-7, 2e-7, 1e-6]
    static let bounds: [Double] = [1, 1e4]

    // MARK: - The verdict and the value

    /// The 360 models of the grid with a column that is not fixed. HiGHS's presolve says
    /// "infeasible" on exactly those whose gap, in the column's units, is more than 1e-7
    /// (180 of them), whatever the coefficient. Where it does not, the column takes the
    /// row's value: the row holds and the bound is missed by the gap.
    @Test func theVerdictIsReadInTheColumnsUnits() {
        var models = 0, refused = 0
        for family in Family.allCases {
            for u in Self.bounds {
                for a in Self.coefficients {
                    for g in Self.gaps {
                        let (lp, asked, bound) = Self.model(family, a: a, u: u, g: g)
                        let infeasible = g > 1e-7
                        models += 1
                        if infeasible { refused += 1 }
                        for rules in Self.ruleSets {
                            let pre = Presolve.run(lp, options: .init(rules: rules))
                            let label = "\(family.rawValue): a = \(a), u = \(u), gap \(g), rules \(rules.rawValue)"
                            #expect(Self.isInfeasible(pre) == infeasible, "\(label): \(pre.outcome)")
                            guard !infeasible, pre.outcome == .solved else { continue }
                            let x = pre.expandPrimal([])
                            let violation = lp.maxViolation(at: x)
                            #expect(x[0] == asked, "\(label): z = \(x[0]), the row asks for \(asked)")
                            #expect(violation.bounds == Swift.abs(asked - bound) || family == .afterAnInequality, "\(label): \(violation)")
                            #expect(violation.bounds <= 1e-7 && violation.rows <= 1e-7, "\(label): \(violation)")
                        }
                    }
                }
            }
        }
        #expect(models == 360 && refused == 180)
    }

    /// The two readings differ both ways (`strict_reading_refuses_a_point_within_tolerance`,
    /// `column_reading_refuses_where_the_end_is_within_tolerance` in
    /// `SingletonRowAgainstABound.lean`), and the pick is the column's units, as HiGHS's.
    ///
    /// `1000·z ≥ 1000.000001` with z ≤ 1: the gap is 1e-9, and at z = 1 the row is missed by
    /// 1e-6 of its own units. One value (HiGHS: "optimal"). Until this change: "infeasible"
    /// (finding F1 of the closing review of group PRE-16).
    ///
    /// `0.001·z ≥ 0.00100000012` with z ≤ 1: the gap is 1.2e-7, and at z = 1 the row is
    /// missed by 1.2e-10 of its own units. "Infeasible" (HiGHS: "infeasible", with and
    /// without its presolve). Until this change: one value, z = 1.
    @Test func theTwoReadingsDifferBothWays() {
        let large = Self.against(1000, rl: 1000.000001, ru: Self.inf, xl: 0, xu: 1)
        let small = Self.against(0.001, rl: 0.001 + 0.001 * 1.2e-7, ru: Self.inf, xl: 0, xu: 1)
        #expect(1000.000001 / 1000 - 1 <= 1e-7 && 1000.000001 - 1000 * 1 > 1e-7)
        #expect((0.001 + 0.001 * 1.2e-7) / 0.001 - 1 > 1e-7 && (0.001 + 0.001 * 1.2e-7) - 0.001 * 1 <= 1e-7)
        for rules in Self.ruleSets {
            let one = Presolve.run(large, options: .init(rules: rules))
            #expect(one.outcome == .solved, "rules \(rules.rawValue): \(one.outcome)")
            if one.outcome == .solved { #expect(one.expandPrimal([])[0] == 1000.000001 / 1000) }
            let other = Presolve.run(small, options: .init(rules: rules))
            #expect(Self.isInfeasible(other), "rules \(rules.rawValue): \(other.outcome)")
        }
    }

    /// In the workspace: the column's two bounds become the row's value, the row leaves with
    /// the bound it made (the lower one for a row that asks for more, the upper one for a
    /// row that asks for less; the other bound is the model's own), and where the rows stay
    /// (mode `.boundsOnly`, the branch and bound's root) a second pass changes nothing.
    @Test func theColumnTakesTheRowsValue() {
        let above = Self.against(1000, rl: 1000.000001, ru: Self.inf, xl: 0, xu: 1)
        let value = 1000.000001 / 1000
        var full = PresolveWorkspace(above, tolerances: .default, mode: .full, options: .init(rules: .all))
        let reason = full.singletonRows()
        #expect(reason == nil && full.xl[0] == value && full.xu[0] == value && !full.rowActive[0], "\(reason ?? "nil"), \(full.xl[0]), \(full.xu[0])")
        var kept = PresolveWorkspace(above, tolerances: .default, mode: .boundsOnly, options: .init(rules: .all))
        let keptReason = kept.singletonRows()
        #expect(keptReason == nil && kept.xl[0] == value && kept.xu[0] == value && kept.rowActive[0])
        kept.changed = false
        let again = kept.singletonRows()
        #expect(again == nil && kept.xl[0] == value && kept.xu[0] == value && !kept.changed)

        // The mirror: a row that asks for less than the lower bound.
        let below = Self.against(1000, rl: -Self.inf, ru: 1999.999999, xl: 2, xu: 3)
        let lowValue = 1999.999999 / 1000
        var mirrored = PresolveWorkspace(below, tolerances: .default, mode: .full, options: .init(rules: .all))
        let mirroredReason = mirrored.singletonRows()
        #expect(lowValue < 2 && 2 - lowValue <= 1e-7)
        #expect(mirroredReason == nil && mirrored.xl[0] == lowValue && mirrored.xu[0] == lowValue, "\(mirroredReason ?? "nil"), \(mirrored.xl[0]), \(mirrored.xu[0])")

        // Beyond the tolerance: the reason names the column and the two bounds, as it did.
        var refused = PresolveWorkspace(
            Self.against(1000, rl: 1000.001, ru: Self.inf, xl: 0, xu: 1), tolerances: .default, mode: .full, options: .init(rules: .all))
        let refusal = refused.singletonRows()
        #expect(refusal?.hasSuffix("has lower bound \(1000.001 / 1000) above upper bound 1.0") == true, "\(refusal ?? "nil")")
    }

    /// The duals of such a model: the row made the column's lower bound, so a reduced cost
    /// that pushes the column down belongs to the row. `min z` with `1000·z ≥ 1000.000001`,
    /// z ≤ 1: the row's dual is 1/1000 and the dual objective is the primal one.
    @Test func theRowTakesTheReducedCost() {
        let lp = Self.against(1000, rl: 1000.000001, ru: Self.inf, xl: 0, xu: 1)
        let pre = Presolve.run(lp)
        guard pre.outcome == .solved else {
            Issue.record("\(pre.outcome)")
            return
        }
        let x = pre.expandPrimal([])
        let y = pre.expandDual([])
        #expect(Swift.abs(y[0] - 1.0 / 1000) <= 1e-15 && y[1] == 0, "\(y)")
        #expect(Swift.abs(lp.rl[0] * y[0] - (x[0] + x[1])) <= 1e-12, "dual objective \(lp.rl[0] * y[0]), primal \(x[0] + x[1])")
    }

    // MARK: - What stays as it was

    /// A column that is fixed, in the model or by an equation before, leaves the row with no
    /// column: it is read in its own units, as before this change. HiGHS answers the same
    /// on these twelve (its answer with its presolve; grid families `fixed_in_model` and
    /// `after_equation`).
    @Test func aFixedColumnIsStillJudgedInTheRowsUnits() {
        let cases: [(a: Double, g: Double, infeasible: Bool)] = [
            (1000, 1e-9, true),      // 1e-6 of the row
            (1e6, 5e-8, true),       // 0.05 of the row
            (1, 2e-7, true),
            (1, 5e-8, false),
            (0.5, 1.2e-7, false),    // 6e-8 of the row
            (0.001, 1e-6, false),    // 1e-9 of the row
        ]
        for item in cases {
            let rhs = item.a * 1 + item.a * item.g
            let fixedInTheModel = Self.against(item.a, rl: rhs, ru: Self.inf, xl: 1, xu: 1)
            let afterAnEquation = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 3, cols: 2, [(0, 0, 1), (1, 0, item.a), (2, 0, 1), (2, 1, 1)]), c: [1, 1],
                xl: [0, 0], xu: [Self.inf, Self.inf], rl: [1, rhs, 0], ru: [1, Self.inf, Self.inf])
            for (name, lp) in [("fixed in the model", fixedInTheModel), ("after an equation", afterAnEquation)] {
                for rules in Self.ruleSets {
                    let pre = Presolve.run(lp, options: .init(rules: rules))
                    #expect(
                        Self.isInfeasible(pre) == item.infeasible,
                        "\(name): a = \(item.a), gap \(item.g), rules \(rules.rawValue): \(pre.outcome)")
                    guard !item.infeasible, pre.outcome == .solved else { continue }
                    #expect(pre.expandPrimal([])[0] == 1)
                }
            }
        }
    }

    /// Another row of the model, removed as redundant while the column was inside its
    /// bounds, is missed by at most its coefficient times the gap once the column takes the
    /// row's value (`other_row_loses_at_most` in `SingletonRowAgainstABound.lean`).
    /// `x − z ≥ 0` with x in [1, 2], z in [0, 1] and `x ≤ 1 − 5e-8`: x = 1 − 5e-8, and with
    /// z at 1 (its cost pulls it up) the removed row is missed by 5e-8.
    @Test func whatAnotherRowCanLose() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (0, 1, -1), (1, 0, 1)]), c: [1, -1],
            xl: [1, 0], xu: [2, 1], rl: [0, -Self.inf], ru: [Self.inf, 1 - 5e-8])
        for rules in Self.ruleSets {
            let pre = Presolve.run(lp, options: .init(rules: rules))
            #expect(!Self.isInfeasible(pre), "rules \(rules.rawValue): \(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let violation = lp.maxViolation(at: x)
            #expect(violation.bounds <= 1e-7 && violation.rows <= 1e-7, "rules \(rules.rawValue): \(x), \(violation)")
        }
    }

    // MARK: - Large magnitudes

    /// Below 2²⁷ four units in the last place are less than the tolerance, and the answers
    /// are HiGHS's: at 1e8, a row that asks for up to five units more than the bound
    /// (7.5e-8) gives one value, the row's; eight units (1.2e-7) are infeasible.
    @Test func belowTwoToThe27thTheToleranceDecides() {
        let unit = (1e8).ulp
        for (units, infeasible) in [(1.0, false), (2, false), (4, false), (5, false), (8, true)] {
            let asked = 1e8 + units * unit
            for lp in [Self.against(1, rl: asked, ru: Self.inf, xl: 0, xu: 1e8), Self.against(1, rl: -Self.inf, ru: 1e8 - units * unit, xl: 1e8, xu: 2e8)] {
                let pre = Presolve.run(lp)
                #expect(Self.isInfeasible(pre) == infeasible, "\(units) units at 1e8: \(pre.outcome)")
                guard !infeasible, pre.outcome == .solved else { continue }
                #expect(pre.expandPrimal([])[0] == (lp.rl[0].isFinite ? lp.rl[0] : lp.ru[0]))
            }
        }
    }

    /// From 2²⁷ on, a gap of up to four units in the last place of the bound is the rounding
    /// of the data: the column stays at the end of its bounds, inside them, as before this
    /// change. Five units are infeasible. HiGHS has no such floor: at 1e9 it reads one unit
    /// as one value and two as infeasible, at 1e12 one unit as infeasible
    /// (`whereThePackageAnswersOtherwiseThanHiGHS` in `CrossedBoundsRuleTests`).
    @Test func fromTwoToThe27thOnFourUnitsAreRounding() {
        for bound in [1e9, 1e12] {
            #expect(4 * bound.ulp > 1e-7)
            for (units, infeasible) in [(1.0, false), (2, false), (4, false), (5, true), (8, true)] {
                let above = Self.against(1, rl: bound + units * bound.ulp, ru: Self.inf, xl: 0, xu: bound)
                let below = Self.against(1, rl: -Self.inf, ru: bound - units * bound.ulp, xl: bound, xu: 2 * bound)
                for lp in [above, below] {
                    let pre = Presolve.run(lp)
                    #expect(Self.isInfeasible(pre) == infeasible, "\(units) units at \(bound): \(pre.outcome)")
                    guard !infeasible, pre.outcome == .solved else { continue }
                    #expect(pre.expandPrimal([])[0] == bound, "\(units) units at \(bound): \(pre.expandPrimal([]))")
                }
            }
        }
    }

    /// Data that is feasible in intent is not refused: `a·z ≥ fl(a·U)` with z ≤ U (and the
    /// mirror, through a negative coefficient), for coefficients written with one to three
    /// decimals or drawn over eight orders of magnitude, and U up to 1e15. The quotient
    /// `fl(a·U)/a` is above U on some of them, by one unit in the last place. With the plain
    /// tolerance and no floor about half of those would be refused
    /// (`exact-row-against-a-bound.py`, part 5: 4,094 of 8,709; in the form HiGHS evaluates,
    /// 3,860).
    @Test func noRowThatHoldsInIntentIsRefused() {
        var rng = SeededGenerator(seed: 0x16_0612)
        var asks = 0, refused = 0, first = ""
        for index in 0..<4000 {
            let decimals = [10.0, 100, 1000][index % 3]
            let magnitude = index % 2 == 0
                ? (rng.uniform(in: 0.001...999) * decimals).rounded() / decimals
                : Foundation.pow(10, rng.uniform(in: -4...4))
            let a = (index % 5 == 0 ? -1 : 1) * Swift.max(magnitude, 0.001)
            let U = index % 4 < 2
                ? Double(1 + Int(rng.uniform() * 9998)) * Foundation.pow(10, Double(Int(rng.uniform() * 13)))
                : Foundation.pow(10, rng.uniform(in: 0...15))
            let rhs = a * U
            let lp = a > 0
                ? Self.against(a, rl: rhs, ru: Self.inf, xl: 0, xu: U)
                : Self.against(a, rl: -Self.inf, ru: rhs, xl: 0, xu: U)
            if rhs / a > U { asks += 1 }
            for rules in Self.ruleSets {
                if case .infeasible(let reason) = Presolve.run(lp, options: .init(rules: rules)).outcome {
                    refused += 1
                    if first.isEmpty { first = "\(a)·z against \(rhs), z ≤ \(U): \(reason)" }
                }
            }
        }
        #expect(refused == 0, "\(refused) refused; first: \(first)")
        #expect(asks > 50, "\(asks) rows ask for a value above the bound")
    }
}
