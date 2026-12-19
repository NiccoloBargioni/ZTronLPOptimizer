// The rule on bounds that cross and on a row that asks its column for a value outside the
// column's bounds, as HiGHS has it (the owner's decision of 2026-12-14, on §13.17 items
// 27 (b) and 37: "we make the same pick"). Until then both were read as one value, the
// midpoint, when the crossing was at most `tolerance·(1 + |lower|)`.
//
// Since then: a lower bound above its upper bound by more than the feasibility tolerance,
// as an absolute number, leaves no value (`CompiledLP.boundsCross`); and a row with one
// column that asks for a value outside the column's bounds is judged, where the column is
// fixed, in its own units with the column at its value, by the check of a row with no
// column left (`singletonRows()`), and, where the column is not fixed, in the column's
// units (the same pick, made later the same day: `RowAgainstABoundTests`).
//
// The expected answers are those of HiGHS 1.16.1 on the same models (run 2026-12-14, each
// with and without its presolve; the models and the runs:
// verification/implementation/handoff/redgreen-crossed-bounds/highs/). Where the package
// answers otherwise, the test says so by name (`whereThePackageAnswersOtherwiseThanHiGHS`).

import Testing
@testable import ZTronLPCore

@Suite struct CrossedBoundsRuleTests {
    static let inf = Double.infinity
    typealias Rules = Presolve.Options.Rules
    static let ruleSets: [Rules] = [.v01, .all, Rules.all.union([.duplicateColumns])]

    /// A lower bound, an upper bound below it, and whether HiGHS answers "infeasible": the
    /// same whether the two are a column's bounds as given or come from two rows
    /// `z = upper`, `z = lower`.
    static let measured: [(lower: Double, upper: Double, infeasible: Bool)] = [
        (1e8 + 1, 1e8, true),
        (1e6 + 0.01, 1e6, true),
        (1 + 5e-8, 1, false),
        (1 + 1.5e-7, 1, true),                          // between one tolerance and two
        (1 + 2e-7, 1, true),
        (1e8 + 4.470348358154297e-08, 1e8, false),      // three units in the last place of 1e8
        (1e8 + 2.086162567138672e-07, 1e8, true),       // fourteen
        (1e12 + 0.0001220703125, 1e12, true),           // one unit in the last place of 1e12
        (1.0000000000000002, 1, false),                 // one unit in the last place of 1
    ]

    /// Rows `coefficient·z = bound` on one column z ≥ 0, cost 1.
    static func rows(_ rows: [(coefficient: Double, bound: Double)]) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: 1, rows.enumerated().map { ($0.offset, 0, $0.element.coefficient) }),
            c: [1], xl: [0], xu: [inf], rl: rows.map(\.bound), ru: rows.map(\.bound))
    }

    static func isInfeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }

    // MARK: - The definition

    /// The one definition of "crossed" (`CompiledLP.boundsCross`): above the tolerance as an
    /// absolute number, whatever the size of the bounds.
    @Test func theDefinitionOfCrossedIsAbsolute() {
        for pair in Self.measured {
            #expect(
                CompiledLP.boundsCross(lower: pair.lower, upper: pair.upper, tolerance: 1e-7) == pair.infeasible,
                "\(pair.lower) above \(pair.upper)")
            // The mirror image, below zero.
            #expect(
                CompiledLP.boundsCross(lower: -pair.upper, upper: -pair.lower, tolerance: 1e-7) == pair.infeasible,
                "\(-pair.upper) above \(-pair.lower)")
        }
        // At the tolerance: one value. One double above it: crossed.
        #expect(!CompiledLP.boundsCross(lower: 1e-7, upper: 0, tolerance: 1e-7))
        #expect(CompiledLP.boundsCross(lower: (1e-7).nextUp, upper: 0, tolerance: 1e-7))
        // Bounds in order never cross, at any size; the tolerance is the caller's.
        #expect(!CompiledLP.boundsCross(lower: 1e12, upper: 1e12, tolerance: 1e-7))
        #expect(!CompiledLP.boundsCross(lower: -1e12, upper: 1e12, tolerance: 0))
        #expect(CompiledLP.boundsCross(lower: 1 + 5e-8, upper: 1, tolerance: 1e-9))
        #expect(!CompiledLP.boundsCross(lower: 1e8 + 1, upper: 1e8, tolerance: 1))
    }

    /// A column given with its bounds crossed: crossed by the definition where HiGHS answers
    /// "infeasible", and the presolve says so; one value, the midpoint, where HiGHS answers
    /// "optimal".
    @Test func aColumnGivenWithItsBoundsCrossed() {
        for pair in Self.measured {
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1)]), c: [1, 1],
                xl: [pair.lower, 0], xu: [pair.upper, Self.inf], rl: [0], ru: [Self.inf])
            #expect((lp.firstCrossedBound() != nil) == pair.infeasible, "\(pair.lower) above \(pair.upper)")
            for rules in Self.ruleSets {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                #expect(Self.isInfeasible(pre) == pair.infeasible, "\(pair.lower) above \(pair.upper): \(pre.outcome)")
                guard !pair.infeasible, pre.outcome == .solved else { continue }
                #expect(pre.expandPrimal([])[0] == 0.5 * (pair.lower + pair.upper))
            }
        }
    }

    /// A row's own bounds are judged by the same definition.
    @Test func aRowGivenWithItsBoundsCrossed() {
        for pair in Self.measured {
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1)]), c: [1, 1], xl: [0, 0], xu: [Self.inf, Self.inf],
                rl: [pair.lower], ru: [pair.upper])
            #expect((lp.firstCrossedBound()?.isRow == true) == pair.infeasible, "\(pair.lower) above \(pair.upper)")
        }
    }

    // MARK: - Two rows on one column

    /// `z = upper` and `z = lower`: "infeasible" where HiGHS says so. Where HiGHS answers
    /// "optimal" the column is at the first row's value and the second row is missed by the
    /// crossing, at most the tolerance; no bound is missed. (One pair is left to
    /// `whereThePackageAnswersOtherwiseThanHiGHS`: one unit in the last place of 1e12.)
    @Test func twoRowsOnOneColumn() {
        for pair in Self.measured where pair.upper != 1e12 {
            let lp = Self.rows([(1, pair.upper), (1, pair.lower)])
            for rules in Self.ruleSets {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                let label = "z = \(pair.upper), z = \(pair.lower), rules \(rules.rawValue)"
                #expect(Self.isInfeasible(pre) == pair.infeasible, "\(label): \(pre.outcome)")
                guard !pair.infeasible, pre.outcome == .solved else { continue }
                let x = pre.expandPrimal([])
                let violation = lp.maxViolation(at: x)
                #expect(x == [pair.upper], "\(label): \(x)")
                #expect(violation.bounds == 0 && violation.rows <= 1e-7 && violation.rows == pair.lower - pair.upper, "\(label): \(violation)")
            }
        }
    }

    /// Rows with coefficients that are not 1: each row is judged in its own units. The
    /// crossing of the two values the rows give says nothing by itself: 5e-8 between the
    /// values is 0.05 of a row with coefficient 1e6, and 5e-5 between the values is 5e-8 of a
    /// row with coefficient 0.001 (`own_units_example`, `own_units_example_small` in
    /// `SingletonRowAtTheBoxEnd.lean`).
    @Test func rowsAreJudgedInTheirOwnUnits() {
        let models: [(name: String, rows: [(coefficient: Double, bound: Double)], infeasible: Bool)] = [
            ("1e6·z = 1e6, 1e6·z = 1e6 + 0.05", [(1e6, 1e6), (1e6, 1e6 + 0.05)], true),
            ("the same, the other row first", [(1e6, 1e6 + 0.05), (1e6, 1e6)], true),
            ("0.001·z = 1, 0.001·z = 1 + 5e-8", [(0.001, 1), (0.001, 1.00000005)], false),
            ("0.001·z = 1, 0.001·z = 1 + 2e-7", [(0.001, 1), (0.001, 1.0000002)], true),
            ("3·z = 3, 7·z = 7 + 7e-8", [(3, 3), (7, 7.00000007)], false),
            ("3·z = 3, 7·z = 7 + 7e-7", [(3, 3), (7, 7.0000007)], true),
            ("3·z = 3e8, 7·z = 7e8 + 7", [(3, 3e8), (7, 7e8 + 7)], true),
            // Feasible in intent, z = 1e9: the two quotients differ by one unit in the last
            // place, 1.19e-7, which is more than the tolerance, and 8.3e-8 of the second row.
            ("0.1·z = 1e8, 0.7·z = 7e8", [(0.1, 1e8), (0.7, 7e8)], false),
            ("the same, the other row first", [(0.7, 7e8), (0.1, 1e8)], false),
        ]
        #expect(1e8 / 0.1 != 7e8 / 0.7 && Swift.abs(1e8 / 0.1 - 7e8 / 0.7) > 1e-7)
        for model in models {
            let lp = Self.rows(model.rows)
            for rules in Self.ruleSets {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                let label = "\(model.name), rules \(rules.rawValue)"
                #expect(Self.isInfeasible(pre) == model.infeasible, "\(label): \(pre.outcome)")
                guard !model.infeasible, pre.outcome == .solved else { continue }
                let x = pre.expandPrimal([])
                let violation = lp.maxViolation(at: x)
                #expect(violation.bounds == 0 && violation.rows <= 1e-7, "\(label): \(x), \(violation)")
            }
        }
    }

    /// A row against a bound of the model: `0.7·z ≥ 7e8` with z ≤ 1e9 asks for
    /// z ≥ 1e9 + 1.19e-7, one unit in the last place above the bound. HiGHS: "optimal".
    /// The column is fixed at its bound, where the row holds: the gap is more than the
    /// tolerance and within the rounding floor (`RowAgainstABoundTests`).
    @Test func aRowAgainstABoundOfTheModel() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 0.7), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [1e9, Self.inf], rl: [7e8, 0], ru: [Self.inf, Self.inf])
        #expect(7e8 / 0.7 > 1e9)
        for rules in Self.ruleSets {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(!Self.isInfeasible(pre), "rules \(rules.rawValue): \(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            #expect(x == [1e9, 0] && lp.maxViolation(at: x) == (0, 0), "\(x)")
        }
    }

    /// The same on the other side and with a negative coefficient: the mirror images of the
    /// models above give the mirror answers.
    @Test func theOtherSideAndTheOtherSign() {
        // −z = −upper, −z = −lower: the column from above and below through a negative entry.
        for pair in Self.measured where pair.upper != 1e12 {
            let lp = Self.rows([(-1, -pair.upper), (-1, -pair.lower)])
            let pre = Presolve.run(lp)
            #expect(Self.isInfeasible(pre) == pair.infeasible, "−z = \(-pair.upper), −z = \(-pair.lower): \(pre.outcome)")
            // The second row first: the column is at `lower` and the first row is the one missed.
            let other = Self.rows([(1, pair.lower), (1, pair.upper)])
            let otherPre = Presolve.run(other)
            #expect(Self.isInfeasible(otherPre) == pair.infeasible, "z = \(pair.lower), z = \(pair.upper): \(otherPre.outcome)")
            guard !pair.infeasible, otherPre.outcome == .solved else { continue }
            #expect(otherPre.expandPrimal([]) == [pair.lower])
        }
    }

    /// A row whose own bounds cross: beyond the definition the run is infeasible, whatever
    /// the coefficient; within it the row is an equation at the midpoint of the two values
    /// it gives, also where those values are far more than the tolerance apart (coefficient
    /// 0.001: 5e-5).
    @Test func aRowWithOneColumnWhoseOwnBoundsCross() {
        func oneRow(_ coefficient: Double, lower: Double, upper: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, coefficient)]), c: [1], xl: [0], xu: [Self.inf],
                rl: [lower], ru: [upper])
        }
        for coefficient in [1.0, 0.001, 1e6, -1.0] {
            for rules in Self.ruleSets {
                let within = Presolve.run(oneRow(coefficient, lower: coefficient < 0 ? -1 : 1 + 5e-8, upper: coefficient < 0 ? -1 - 5e-8 : 1), options: .init(rules: rules))
                #expect(within.outcome == .solved, "coefficient \(coefficient), rules \(rules.rawValue): \(within.outcome)")
                if within.outcome == .solved {
                    let z = within.expandPrimal([])[0]
                    #expect(Swift.abs(coefficient * z - (coefficient < 0 ? -1 : 1)) <= 5e-8, "coefficient \(coefficient): \(z)")
                }
                let beyond = Presolve.run(oneRow(coefficient, lower: coefficient < 0 ? -1 : 1 + 2e-7, upper: coefficient < 0 ? -1 - 2e-7 : 1), options: .init(rules: rules))
                #expect(Self.isInfeasible(beyond), "coefficient \(coefficient), rules \(rules.rawValue): \(beyond.outcome)")
            }
        }
    }

    // MARK: - The rule itself

    /// The question the rule asks leaves the workspace as it was, whatever the answer.
    @Test func askingWhetherARowHoldsChangesNothing() {
        let lp = Self.rows([(0.7, 7e8), (1e6, 1e6 + 0.05)])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: .all))
        let before = (workspace.rl, workspace.ru, workspace.rlRounding, workspace.ruRounding, workspace.rowShift, workspace.rowCount)
        let answers = [
            workspace.singletonRowHolds(row: 0, coefficient: 0.7, at: 1e9),
            workspace.singletonRowHolds(row: 0, coefficient: 0.7, at: 1e9 + 1),
            workspace.singletonRowHolds(row: 1, coefficient: 1e6, at: 1.00000005),
            workspace.singletonRowHolds(row: 1, coefficient: 1e6, at: 1),
        ]
        #expect(answers == [true, false, true, false])
        let after = (workspace.rl, workspace.ru, workspace.rlRounding, workspace.ruRounding, workspace.rowShift, workspace.rowCount)
        #expect(before == after)
    }

    /// A column that is not fixed and a row that asked for 5e-8 more than its bound: the
    /// column takes the row's value, the working bounds do not cross, the row is removed
    /// with the bound it made, and where the rows stay (mode `.boundsOnly`) a second pass
    /// over the same row changes nothing. (Until the reading of HiGHS for such a row, of
    /// 2026-12-14, the column was fixed at its own bound, 1, and the test was named
    /// `theColumnIsFixedInsideItsBounds`.)
    @Test func aColumnThatIsNotFixedTakesTheRowsValue() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [1, Self.inf], rl: [1 + 5e-8, 0], ru: [Self.inf, Self.inf])
        let value = 1 + 5e-8
        var full = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: .all))
        let fullReason = full.singletonRows()
        #expect(fullReason == nil && full.xl[0] == value && full.xu[0] == value && !full.rowActive[0])
        var kept = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: .all))
        let keptReason = kept.singletonRows()
        #expect(keptReason == nil && kept.xl[0] == value && kept.xu[0] == value && kept.rowActive[0])
        kept.changed = false
        let again = kept.singletonRows()
        #expect(again == nil && kept.xl[0] == value && kept.xu[0] == value && !kept.changed)

        // Beyond the tolerance: the reason names the column and the two bounds, as it did.
        let beyond = CompiledLP(
            a: lp.a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: [5, 0], ru: lp.ru)
        var refused = PresolveWorkspace(beyond, tolerances: .default, mode: .full, options: .init(rules: .all))
        let reason = refused.singletonRows()
        #expect(reason?.hasSuffix("has lower bound 5.0 above upper bound 1.0") == true, "\(reason ?? "nil")")
    }

    /// An integer column under the integer rounding keeps the path it had: a row that asks
    /// for 2.3 of a column in [0, 2] is infeasible, and one that asks for 2 + 1e-12 leaves 2.
    @Test func anIntegerColumnKeepsItsOwnRounding() {
        func model(_ asked: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
                xl: [0, 0], xu: [2, Self.inf], rl: [asked, 0], ru: [Self.inf, Self.inf], integerColumns: [0])
        }
        #expect(Self.isInfeasible(Presolve.run(model(2.3))))
        let near = Presolve.run(model(2 + 1e-12))
        #expect(!Self.isInfeasible(near), "\(near.outcome)")
    }

    // MARK: - Where the answers differ, and what the rule was

    /// Where the package answers otherwise than HiGHS 1.16.1, as measured 2026-12-14. Kept
    /// green: these are the answers the rule as built gives, and each has its reason.
    @Test func whereThePackageAnswersOtherwiseThanHiGHS() {
        // (1) From 2²⁷ on, four units in the last place are more than the tolerance, and the
        // check of a row with no column left reads up to four units of what was moved as
        // rounding (the rounding floor, §4.3; the owner's decision of 2026-12-12). So
        // `z = 1e12`, `z = 1e12 + 1.2e-4` (one unit) is one value here; HiGHS: "infeasible",
        // with and without its presolve. Four units, 4.9e-4: the same.
        for units in [1.0, 4.0] {
            let lp = Self.rows([(1, 1e12), (1, 1e12 + units * 0.0001220703125)])
            #expect(Presolve.run(lp).outcome == .solved, "\(units) units at 1e12")
        }
        // Five units are refused.
        #expect(Self.isInfeasible(Presolve.run(Self.rows([(1, 1e12), (1, 1e12 + 5 * 0.0001220703125)]))))
        // The model that is feasible in intent at that size, z = 1e12: `0.1·z = 1e11`,
        // `0.7·z = 7e11`, whose quotients differ by one unit. Here: "solved" in both orders.
        // HiGHS: "optimal" with its presolve and this order, "infeasible" with the other
        // order or without its presolve.
        #expect(1e11 / 0.1 != 7e11 / 0.7)
        for rows in [[(0.1, 1e11), (0.7, 7e11)], [(0.7, 7e11), (0.1, 1e11)]] {
            let pre = Presolve.run(Self.rows(rows))
            #expect(pre.outcome == .solved, "\(rows): \(pre.outcome)")
        }

        // (2) The same floor for a row against a bound that is not a fixed value:
        // `0.7·z ≥ 7e11` with z ≤ 1e12 asks for one unit in the last place more than the
        // bound and is feasible in intent (z = 1e12). Here: one value, the column at its
        // bound. HiGHS: "infeasible" with its presolve, "unknown" without. And
        // `z ≥ 1e9 + k units` with z ≤ 1e9: one value here for k up to four; HiGHS reads one
        // unit as one value and two or more as infeasible.
        func against(_ coefficient: Double, _ asked: Double, upper: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, coefficient), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
                xl: [0, 0], xu: [upper, Self.inf], rl: [asked, 0], ru: [Self.inf, Self.inf])
        }
        #expect(7e11 / 0.7 > 1e12)
        #expect(Presolve.run(against(0.7, 7e11, upper: 1e12)).outcome == .solved)
        for units in [2.0, 4.0] {
            #expect(Presolve.run(against(1, 1e9 + units * (1e9).ulp, upper: 1e9)).outcome == .solved, "\(units) units at 1e9")
        }

        // Until the reading of HiGHS for a row against a bound that is not a fixed value
        // (2026-12-14, the owner's word on findings F1 and F2 of the closing review of group
        // PRE-16) a third difference stood here: `1e6·z ≥ 1e6 + 0.05` with z ≤ 1 was
        // "infeasible", judged at z = 1 in the row's units, where HiGHS answers "optimal".
        // It is one value now, z = 1 + 5e-8, as in HiGHS.
        let large = Presolve.run(against(1e6, 1e6 + 0.05, upper: 1))
        #expect(large.outcome == .solved, "\(large.outcome)")
        if large.outcome == .solved { #expect(large.expandPrimal([])[0] == (1e6 + 0.05) / 1e6) }
    }

    /// What the rule was until 2026-12-14, for the record: relative to the lower bound.
    /// Every pair of the table was one value under it, and the new definition reads as one
    /// value only pairs the old one read so (`absolute_implies_relative` in
    /// `CrossedBounds.lean`).
    @Test func theOldRuleReadEveryPairOfTheTableAsOneValue() {
        func relative(_ lower: Double, _ upper: Double) -> Bool { lower - upper > 1e-7 * (1 + Swift.abs(lower)) }
        for pair in Self.measured {
            #expect(!relative(pair.lower, pair.upper), "\(pair.lower) above \(pair.upper)")
        }
    }
}
