// The switch `Presolve.Options.nearDuplicateColumns` (specification §13.17 item 35): which
// pairs of duplicate columns rule P8 acts on. Built 2026-12-14 on the owner's word ("as built
// stays the default"), to decide among the three readings later by measurement. Green: each
// test pins what a reading does, and what it costs where that is known.
//
// Since 2026-12-25 the default is (c) (§13.17 item 106; by the session while the owner was
// away): both high findings of the closing review of the group are in what (b) does with a
// near multiple, and the owner's rule of 2026-12-24 is that a high finding is repaired. What
// was measured before the turn is in item 106 and, as tests that stay, in
// `DefaultLeavesNearMultiplesTests` (simplex target) and its twin of the interior point. The
// red test of `PRE15FindingTests` (a rounded multiple far out) stays as it is, under every
// reading. Of `ReviewPRE15GroupFindingTests` the first test is green on the default now, not
// edited, and the second names reading (b), whose finding it is.
//
//   (a) `.accepted`             every pair of the detection (the row as first written)
//   (b) `.acceptedInsideRange`  a rounded multiple, or a near multiple inside its range (as built; the default until 2026-12-25)
//   (c) `.left`                 a rounded multiple only (the default)

import Testing
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct PRE15SwitchTests {
    typealias Reading = Presolve.Options.NearDuplicateColumns

    private static let onlyP8: Presolve.Options.Rules = [.duplicateColumns]
    private static let v01WithP8 = Presolve.Options.Rules.v01.union([.duplicateColumns])

    private static func run(
        _ lp: CompiledLP, _ reading: Reading, rules: Presolve.Options.Rules = onlyP8
    ) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        let options = Presolve.Options(rules: rules, nearDuplicateColumns: reading)
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace)
    }

    private static func fixings(_ steps: [Presolve.Step]) -> [(column: Int, value: Double, atUpper: Bool)] {
        steps.compactMap { step -> (column: Int, value: Double, atUpper: Bool)? in
            if case .dominatedColumn(let column, let value, let atUpper) = step { return (column, value, atUpper) }
            return nil
        }
    }

    /// The near pair of the exact arithmetic (part 3): columns j = (1, 1) and
    /// k = (1, 1 + 9e-11), costs 0 and 1 (j the cheaper), x_j free, x_k in [0, `upper`].
    private static func near(upper: Double, lower: Double = 1) -> CompiledLP {
        denseLP(rows: [[1, 1], [1, 1 + 9e-11]], rl: [1, lower], ru: [1, inf], c: [0, 1], xl: [-inf, 0], xu: [inf, upper])
    }

    /// Options that do not name the switch leave a near multiple to the engine, and the switch
    /// has the three readings of item 35 and no other. (Until 2026-12-25 this test was
    /// `theDefaultIsTheReadingThatWasBuilt` and held `.acceptedInsideRange` in its first three
    /// lines: §13.17 item 106.)
    @Test func theDefaultLeavesANearMultiple() {
        #expect(Presolve.Options().nearDuplicateColumns == .left)
        #expect(Presolve.Options(rules: [.duplicateColumns]).nearDuplicateColumns == .left)
        #expect(Presolve.Options(rules: .all, maxPasses: 3, zeroCost: .withinRoundingFloor).nearDuplicateColumns == .left)
        #expect(Reading.allCases == [.accepted, .acceptedInsideRange, .left])
        // The switch is part of what two sets of options are compared by.
        #expect(Presolve.Options(nearDuplicateColumns: .acceptedInsideRange) != Presolve.Options())
        #expect(Presolve.Options(nearDuplicateColumns: .left) == Presolve.Options())
    }

    /// What each reading fixes, pair by pair, with P8 alone. j is the cheaper column and
    /// has no upper bound; k is fixed at its lower bound where the reading takes the pair.
    ///
    ///     pair                                         (a)    (b)    (c)
    ///     an exact multiple, (1, 3) and 2·(1, 3)       fixed  fixed  fixed
    ///     a rounded multiple, x_k in [0, 2e10]         fixed  fixed  fixed
    ///     the near pair, x_k in [0, 100]               fixed  fixed  left
    ///     the near pair, x_k in [0, 1e6]               fixed  left   left
    ///     the near pair, x_k in [0, +∞)                fixed  left   left
    ///
    /// The rounded multiple is the pair of
    /// `PRE15FindingTests.aRoundedMultipleColumnFarOutDoesNotLoseTheProblemsOnlyPoint`,
    /// (0.1, 1) and (fl(3·0.1), 3) with a range of 2e10: every reading fixes it, so that
    /// finding does not depend on the switch.
    @Test func eachReadingFixesWhatItSays() {
        let exact = denseLP(
            rows: [[1, 2], [3, 6]], rl: [-50, -inf], ru: [inf, 200], c: [3, 7], xl: [0, 2], xu: [inf, 9])
        let rounded = PRE15FindingTests.problem(
            columns: [[0.1, 1], [3 * 0.1, 3]], c: [0, 1], xl: [-.infinity, 0], xu: [.infinity, 2e10],
            rl: [-50, -50], ru: [50, 50])
        let table: [(name: String, lp: CompiledLP, value: Double, fixed: [Reading])] = [
            ("an exact multiple", exact, 2, [.accepted, .acceptedInsideRange, .left]),
            ("a rounded multiple", rounded, 0, [.accepted, .acceptedInsideRange, .left]),
            ("the near pair in [0, 100]", Self.near(upper: 100), 0, [.accepted, .acceptedInsideRange]),
            ("the near pair in [0, 1e6]", Self.near(upper: 1e6), 0, [.accepted]),
            ("the near pair in [0, inf)", Self.near(upper: inf), 0, [.accepted]),
        ]
        for entry in table {
            for reading in Reading.allCases {
                guard let (pre, workspace) = Self.run(entry.lp, reading) else {
                    Issue.record("\(entry.name), \(reading): declared infeasible")
                    continue
                }
                let steps = Self.fixings(workspace.steps)
                if entry.fixed.contains(reading) {
                    #expect(
                        steps.count == 1 && steps.first?.column == 1 && steps.first?.value == entry.value
                            && steps.first?.atUpper == false && pre.columnOrigin == [0]
                            && pre.statistics.fired(.duplicateColumns) == 1,
                        "\(entry.name), \(reading): steps \(steps), columns \(pre.columnOrigin)")
                } else {
                    #expect(
                        workspace.steps.isEmpty && pre.columnOrigin == [0, 1] && pre.statistics.fired(.duplicateColumns) == 0,
                        "\(entry.name), \(reading): steps \(steps), columns \(pre.columnOrigin)")
                }
            }
        }
    }

    /// What reading (a) costs, and why (b) was written before the build: the whole problem
    /// of part 3 of the exact arithmetic (`x_j + x_k = 1`,
    /// `x_j + (1 + 9e-11)·x_k ≥ 1 + 5e-5`, x_k in [0, 1e6]) has the point x_k = 555,555.5….
    /// Under (a), with the rules of v0.1 beside P8, x_k is fixed at 0, the two rows are
    /// 5e-5 apart and the presolve answers infeasible. Under (b) and (c) both columns stay
    /// and the problem is handed on.
    @Test func acceptingEveryPairAnswersAFeasibleProblemInfeasible() {
        let whole = Self.near(upper: 1e6, lower: 1 + 5e-5)
        for reading in Reading.allCases {
            let pre = Presolve.run(whole, options: Presolve.Options(rules: Self.v01WithP8, nearDuplicateColumns: reading))
            var infeasible = false
            if case .infeasible = pre.outcome { infeasible = true }
            if reading == .accepted {
                #expect(infeasible, "\(reading): \(pre.outcome)")
            } else {
                #expect(
                    !infeasible && pre.columnOrigin == [0, 1] && pre.statistics.fired(.duplicateColumns) == 0,
                    "\(reading): \(pre.outcome), columns \(pre.columnOrigin)")
            }
        }
    }

    /// The two models of the closing review's findings (`ReviewPRE15GroupFindingTests`),
    /// under each reading. Both findings are in the range test: under (c) no column of
    /// either model is fixed, so neither arises; under (a) and (b) the same columns are
    /// fixed (three and one), and the findings are those that file describes.
    @Test func leavingNearMultiplesFixesNoColumnOfTheReviewsTwoModels() {
        let delta = 9e-11
        let range = 1100.0
        let several = denseLP(
            rows: [[1, 1, 1, 1, -1], [1, 1 + delta, 1 + delta, 1 + delta, -1], [0, 0, 0, 0, 1]],
            rl: [0, 3 * range * delta, 3 * range], ru: [0, 3 * range * delta, 3 * range],
            c: [0, 1, 1, 1, 0], xl: [0, 0, 0, 0, -inf], xu: [inf, range, range, range, inf])
        let sign = denseLP(
            rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1],
            c: [1, 1 + 1e-9, -1e4], xl: [0, 0, 0], xu: [inf, 10, inf])
        let expected: [(reading: Reading, several: [Int], sign: [Int])] = [
            (.accepted, [1, 2, 3], [1]), (.acceptedInsideRange, [1, 2, 3], [1]), (.left, [], []),
        ]
        for entry in expected {
            if let (pre, workspace) = Self.run(several, entry.reading) {
                let columns = Self.fixings(workspace.steps).map(\.column)
                #expect(
                    columns == entry.several && pre.columnOrigin.count == 5 - entry.several.count,
                    "\(entry.reading), the three near multiples: fixed \(columns)")
            } else {
                Issue.record("\(entry.reading), the three near multiples: declared infeasible")
            }
            if let (pre, workspace) = Self.run(sign, entry.reading) {
                let columns = Self.fixings(workspace.steps).map(\.column)
                #expect(
                    columns == entry.sign && pre.columnOrigin.count == 3 - entry.sign.count,
                    "\(entry.reading), the reduced cost's model: fixed \(columns)")
            } else {
                Issue.record("\(entry.reading), the reduced cost's model: declared infeasible")
            }
        }
    }

    /// The two models of the closing review's findings and the one of the finding beside them
    /// (`RepairPRE15FindingTests`: the merge), the last two with both costs of the column m.
    private static let reviewsModels: [(name: String, lp: CompiledLP)] = {
        let delta = 9e-11
        let range = 1100.0
        var models: [(name: String, lp: CompiledLP)] = [
            (
                "three near multiples",
                denseLP(
                    rows: [[1, 1, 1, 1, -1], [1, 1 + delta, 1 + delta, 1 + delta, -1], [0, 0, 0, 0, 1]],
                    rl: [0, 3 * range * delta, 3 * range], ru: [0, 3 * range * delta, 3 * range],
                    c: [0, 1, 1, 1, 0], xl: [0, 0, 0, 0, -inf], xu: [inf, range, range, range, inf])
            )
        ]
        for costOfM in [-1e4, -1e8] {
            models.append(
                (
                    "a near multiple that is fixed, c_m \(costOfM)",
                    denseLP(
                        rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1],
                        c: [1, 1 + 1e-9, costOfM], xl: [0, 0, 0], xu: [inf, 10, inf])
                ))
        }
        for costOfM in [-1e4, -1e8] {
            models.append(
                (
                    "a near multiple that is merged, c_m \(costOfM)",
                    denseLP(
                        rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1],
                        c: [1, 1, costOfM], xl: [0, 0, 0], xu: [inf, 10, inf])
                ))
        }
        return models
    }()

    /// Those five models under options that name no reading, with rule P8 alone, with the
    /// rules of v0.1 beside it, and with every default rule: none is answered infeasible, and
    /// every near multiple stays in the reduced problem beside the column it is a near multiple
    /// of (columns 0 to 3 of the first model, 0 and 1 of the others). The rule takes no pair of
    /// the last four under any of the rules, and none of the first when it runs alone; beside
    /// the other rules it fires once on the first, on another pair: when the row `x_4 = 3300`
    /// has left, x_4 = (−1, −1) is a multiple of x_0 = (1, 1) to the bit and is merged into it,
    /// as under every reading. Red until 2026-12-25, when options that name no reading fixed
    /// three columns of the first and took a pair of each other (§13.17 item 106), and red
    /// again if the default is turned back.
    @Test func theDefaultTakesNoNearMultipleOfTheReviewsModels() {
        for (index, (name, lp)) in Self.reviewsModels.enumerated() {
            for rules in [Self.onlyP8, Self.v01WithP8, Presolve.Options.Rules.all] {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                if case .infeasible(let reason) = pre.outcome {
                    Issue.record("\(name), rules \(rules.rawValue): answered infeasible: \(reason)")
                    continue
                }
                let near: [Int32] = index == 0 ? [0, 1, 2, 3] : [0, 1]
                #expect(
                    near.allSatisfy { pre.columnOrigin.contains($0) },
                    "\(name), rules \(rules.rawValue): the columns left are \(pre.columnOrigin)")
                let fired = pre.statistics.fired(.duplicateColumns)
                let expected = index == 0 && rules != Self.onlyP8 ? 1 : 0
                #expect(fired == expected, "\(name), rules \(rules.rawValue): \(fired) firings of the rule")
                if expected == 1 {
                    let merges = pre.steps.compactMap { step -> (kept: Int, removed: Int, ratio: Double)? in
                        if case .mergedColumn(let kept, let removed, let ratio, _, _, _, _) = step { return (kept, removed, ratio) }
                        return nil
                    }
                    #expect(
                        merges.count == 1 && merges.first?.kept == 0 && merges.first?.removed == 4 && merges.first?.ratio == -1,
                        "\(name), rules \(rules.rawValue): \(merges)")
                }
            }
        }
    }

    /// What reading (b), the default until 2026-12-25, costs on the same models: with rule P8
    /// alone it takes three pairs of the first and one of each other, and with every default
    /// rule the first, which has the point (0, 1100, 1100, 1100, 3300), is answered
    /// infeasible. Pinned as what the reading does; a repair of the reading moves it.
    @Test func insideTheRangeTheReviewsModelsAreTaken() {
        for ((name, lp), count) in zip(Self.reviewsModels, [3, 1, 1, 1, 1]) {
            let alone = Presolve.run(lp, options: Presolve.Options(rules: Self.onlyP8, nearDuplicateColumns: .acceptedInsideRange))
            let fired = alone.statistics.fired(.duplicateColumns)
            #expect(fired == count, "\(name): \(fired) firings of the rule, \(alone.outcome)")
        }
        let first = Self.reviewsModels[0].lp
        let miss = first.maxViolation(at: [0, 1100, 1100, 1100, 3300])
        #expect(miss.bounds == 0 && miss.rows <= 1e-11, "the point of the first model misses by \(miss)")
        let whole = Presolve.run(first, options: Presolve.Options(nearDuplicateColumns: .acceptedInsideRange))
        var infeasible = false
        if case .infeasible = whole.outcome { infeasible = true }
        #expect(infeasible, "\(whole.outcome)")
    }

    /// On the 100 planted instances the three readings take the same steps: every planted
    /// dominated copy is an exact or a rounded multiple of its source (PRE-15.4 measured
    /// none through the range test), and the test measures the same of the pairs among
    /// the base's own columns. So on this family reading (c) loses no reduction against
    /// (b), and (a) gains none; the family does not tell the readings apart.
    @Test func onThePlantedInstancesTheThreeReadingsTakeTheSameSteps() {
        var steps: [Reading: Int] = [:]
        var planted = 0
        var different = 0
        for seed in UInt64(0)..<100 {
            let instance = PRE15NoteTests.instance(seed)
            let dominated = instance.plantedColumns.filter { $0.kind == .duplicateDominated }
            planted += dominated.count
            for rules in [Self.onlyP8, Self.v01WithP8] {
                var lists: [[Int]] = []
                for reading in Reading.allCases {
                    guard let (pre, workspace) = Self.run(instance.lp, reading, rules: rules) else {
                        Issue.record("seed \(seed), \(reading), rules \(rules.rawValue): declared infeasible")
                        continue
                    }
                    let fixed = Self.fixings(workspace.steps)
                    let kept = Set(pre.columnOrigin)
                    for column in dominated {
                        let own = fixed.filter { $0.column == column.index }
                        #expect(
                            own.count == 1 && own.first?.value == 0 && own.first?.atUpper == false
                                && !kept.contains(Int32(column.index)),
                            "seed \(seed), \(reading), rules \(rules.rawValue), column \(column.index): steps \(own)")
                    }
                    if rules == Self.onlyP8 { steps[reading, default: 0] += fixed.count }
                    lists.append(fixed.map(\.column))
                }
                if Set(lists).count > 1 { different += 1 }
            }
        }
        print("PRE-15 switch: \(planted) planted dominated copies; fixings with P8 alone per reading \(steps); "
            + "\(different) of 200 runs where the readings differ")
        #expect(planted > 0, "\(planted) planted dominated copies")
        #expect(different == 0, "\(different) runs where the three readings take different steps")
    }
}
