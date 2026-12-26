// The switch `Presolve.Options.nearDuplicateColumns` (specification §13.17 item 35): which
// pairs of duplicate columns rule P8 acts on. Built 2026-12-14 on the owner's word ("as built
// stays the default"), to decide among the three readings later by measurement. Green: each
// test pins what a reading does, and what it costs where that is known. Nothing here repairs
// a finding: the red tests of `PRE15FindingTests` and `ReviewPRE15GroupFindingTests` stay as
// they are, on the default reading.
//
//   (a) `.accepted`             every pair of the detection (the row as first written)
//   (b) `.acceptedInsideRange`  a rounded multiple, or a near multiple inside its range (built; the default)
//   (c) `.left`                 a rounded multiple only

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

    /// Options that do not name the switch get the reading that was built, and the switch
    /// has the three readings of item 35 and no other.
    @Test func theDefaultIsTheReadingThatWasBuilt() {
        #expect(Presolve.Options().nearDuplicateColumns == .acceptedInsideRange)
        #expect(Presolve.Options(rules: [.duplicateColumns]).nearDuplicateColumns == .acceptedInsideRange)
        #expect(Presolve.Options(rules: .all, maxPasses: 3, zeroCost: .withinRoundingFloor).nearDuplicateColumns == .acceptedInsideRange)
        #expect(Reading.allCases == [.accepted, .acceptedInsideRange, .left])
        // The switch is part of what two sets of options are compared by.
        #expect(Presolve.Options(nearDuplicateColumns: .left) != Presolve.Options())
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
    /// fixed (three and one), and the findings are those of the red tests.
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
