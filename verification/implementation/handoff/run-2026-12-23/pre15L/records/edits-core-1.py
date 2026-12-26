S = 'Tests/ZTronLPCoreTests/PRE15SwitchTests.swift'
F = 'Tests/ZTronLPCoreTests/ReviewPRE15GroupFindingTests.swift'
G = 'Tests/ZTronLPCoreTests/ReviewPRE15GroupGapTests.swift'
X = 'Tests/ZTronLPCoreTests/NearMultipleExchangeNoteTests.swift'
R = 'Tests/ZTronLPCoreTests/RepairPRE15FindingTests.swift'
EDITS = [
# --- the switch's own tests
(S,
'''// test pins what a reading does, and what it costs where that is known. Nothing here repairs
// a finding: the red tests of `PRE15FindingTests` and `ReviewPRE15GroupFindingTests` stay as
// they are, on the default reading.
//
//   (a) `.accepted`             every pair of the detection (the row as first written)
//   (b) `.acceptedInsideRange`  a rounded multiple, or a near multiple inside its range (built; the default)
//   (c) `.left`                 a rounded multiple only
''',
'''// test pins what a reading does, and what it costs where that is known.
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
'''),
(S,
'''    /// Options that do not name the switch get the reading that was built, and the switch
    /// has the three readings of item 35 and no other.
    @Test func theDefaultIsTheReadingThatWasBuilt() {
        #expect(Presolve.Options().nearDuplicateColumns == .acceptedInsideRange)
        #expect(Presolve.Options(rules: [.duplicateColumns]).nearDuplicateColumns == .acceptedInsideRange)
        #expect(Presolve.Options(rules: .all, maxPasses: 3, zeroCost: .withinRoundingFloor).nearDuplicateColumns == .acceptedInsideRange)
        #expect(Reading.allCases == [.accepted, .acceptedInsideRange, .left])
        // The switch is part of what two sets of options are compared by.
        #expect(Presolve.Options(nearDuplicateColumns: .left) != Presolve.Options())
    }
''',
'''    /// Options that do not name the switch leave a near multiple to the engine, and the switch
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
'''),
(S,
'''    /// either model is fixed, so neither arises; under (a) and (b) the same columns are
    /// fixed (three and one), and the findings are those of the red tests.
''',
'''    /// either model is fixed, so neither arises; under (a) and (b) the same columns are
    /// fixed (three and one), and the findings are those that file describes.
'''),
(S,
'''    /// On the 100 planted instances the three readings take the same steps: every planted
''',
'''    /// The two models of the closing review's findings and the one of the finding beside them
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
                    "a near multiple that is fixed, c_m \\(costOfM)",
                    denseLP(
                        rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1],
                        c: [1, 1 + 1e-9, costOfM], xl: [0, 0, 0], xu: [inf, 10, inf])
                ))
        }
        for costOfM in [-1e4, -1e8] {
            models.append(
                (
                    "a near multiple that is merged, c_m \\(costOfM)",
                    denseLP(
                        rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1],
                        c: [1, 1, costOfM], xl: [0, 0, 0], xu: [inf, 10, inf])
                ))
        }
        return models
    }()

    /// Those five models under options that name no reading, with rule P8 alone, with the
    /// rules of v0.1 beside it, and with every default rule: the rule takes no pair of any of
    /// them, and none is answered infeasible. Red until 2026-12-25, when options that name no
    /// reading fixed three columns of the first and took a pair of each other (§13.17 item
    /// 106), and red again if the default is turned back.
    @Test func theDefaultTakesNoNearMultipleOfTheReviewsModels() {
        for (name, lp) in Self.reviewsModels {
            for rules in [Self.onlyP8, Self.v01WithP8, Presolve.Options.Rules.all] {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                if case .infeasible(let reason) = pre.outcome {
                    Issue.record("\\(name), rules \\(rules.rawValue): answered infeasible: \\(reason)")
                    continue
                }
                let fired = pre.statistics.fired(.duplicateColumns)
                #expect(fired == 0, "\\(name), rules \\(rules.rawValue): \\(fired) firings of the rule")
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
            #expect(fired == count, "\\(name): \\(fired) firings of the rule, \\(alone.outcome)")
        }
        let first = Self.reviewsModels[0].lp
        let miss = first.maxViolation(at: [0, 1100, 1100, 1100, 3300])
        #expect(miss.bounds == 0 && miss.rows <= 1e-11, "the point of the first model misses by \\(miss)")
        let whole = Presolve.run(first, options: Presolve.Options(nearDuplicateColumns: .acceptedInsideRange))
        var infeasible = false
        if case .infeasible = whole.outcome { infeasible = true }
        #expect(infeasible, "\\(whole.outcome)")
    }

    /// On the 100 planted instances the three readings take the same steps: every planted
'''),
# --- the review's finding tests
(F,
'''// Findings of the closing review of group PRE-15 (rule P8, duplicate columns: detection and
// domination; Opus 5.5 at high effort, 2026-12-14). Each test fails on the code as it stands
// and states what should hold. Nothing here is repaired. The rule runs only where `rules`
// names `.duplicateColumns`, which is not among the default rules: neither finding reaches a
// caller who did not name it.
//
''',
'''// Findings of the closing review of group PRE-15 (rule P8, duplicate columns: detection and
// domination; Opus 5.5 at high effort, 2026-12-14). Each test failed on the code as it stood
// then and states what should hold. (When this was written the rule was not among the default
// rules. It is since PRE-16.6, and from then on both findings reached every caller of the
// default presolve.)
//
// Since 2026-12-25 (specification §13.17 item 106) options that name no reading leave a near
// multiple to the engine (`Presolve.Options.nearDuplicateColumns == .left`). The first test
// is as it was written, runs on those options and is green. The second cannot be asked of
// them: its premises are that the column is fixed, and its duals are those of the problem
// without the column. It names the reading `.acceptedInsideRange`, whose finding it is, and
// stays red for that reading. The finding as a caller of the default met it is in the
// engines' targets (`RepairPRE15SimplexFindingTests`, `RepairPRE15InteriorPointFindingTests`:
// red until that day, green since, not edited).
//
'''),
(F,
'''    private static let onlyP8 = Presolve.Options(rules: [.duplicateColumns])

    private static func run(_ lp: CompiledLP) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: onlyP8)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace)
    }
''',
'''    private static let onlyP8 = Presolve.Options(rules: [.duplicateColumns])
    /// Rule P8 alone under the reading that was the default until 2026-12-25.
    private static let insideRange = Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: .acceptedInsideRange)

    private static func run(_ lp: CompiledLP) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: onlyP8)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace)
    }

    private static func runInsideRange(_ lp: CompiledLP) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: insideRange)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace)
    }
'''),
(F,
'''    /// What should hold (as `dominatedDuplicatesPostsolve` asks of the planted pairs, to
    /// 1e-9): the reduced cost of a column P8 fixed at a lower bound is not below minus the
    /// dual feasibility tolerance under the expanded optimal duals.
''',
'''    /// What should hold (as `dominatedDuplicatesPostsolve` asks of the planted pairs, to
    /// 1e-9): the reduced cost of a column P8 fixed at a lower bound is not below minus the
    /// dual feasibility tolerance under the expanded optimal duals.
    ///
    /// (Read again on 2026-12-25, §13.17 item 106: until then the run was on options that
    /// name no reading, which were this one. The model, the premises and what is asked are
    /// as written.)
'''),
(F,
'''            c: [1, 1 + 1e-9, costOfM], xl: [0, 0, 0], xu: [inf, 10, inf])
        let result = try #require(Self.run(lp), "a feasible problem was declared infeasible")
''',
'''            c: [1, 1 + 1e-9, costOfM], xl: [0, 0, 0], xu: [inf, 10, inf])
        let result = try #require(Self.runInsideRange(lp), "a feasible problem was declared infeasible")
'''),
# --- the review's gap tests
(G,
'''    private static let onlyP8 = Presolve.Options(rules: [.duplicateColumns])

    private static func run(_ lp: CompiledLP) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: onlyP8)
''',
'''    private static let onlyP8 = Presolve.Options(rules: [.duplicateColumns])
    /// Rule P8 alone under the reading that has the range test (the default until 2026-12-25,
    /// specification §13.17 item 106).
    private static let insideRange = Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: .acceptedInsideRange)

    private static func run(_ lp: CompiledLP, options: Presolve.Options = onlyP8) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
'''),
(G,
'''    /// tolerance of 1e-7: fixed. Without the division the test reads 9e-7 and leaves the
    /// pair.
''',
'''    /// tolerance of 1e-7: fixed. Without the division the test reads 9e-7 and leaves the
    /// pair. (The range test is the reading `.acceptedInsideRange`, which this test names
    /// since 2026-12-25; until then options that name no reading were that reading.)
'''),
(G,
'''        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.onlyP8)
        let test = try #require(workspace.dominationResiduals(kept: 0, removed: 1, ratio: 1000))
        #expect(!test.rounded && test.residuals.count == 1, "\\(test)")
        #expect(workspace.removalTolerance(row: 1) == 1e-7)
        let result = try #require(Self.run(lp))
''',
'''        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.insideRange)
        let test = try #require(workspace.dominationResiduals(kept: 0, removed: 1, ratio: 1000))
        #expect(!test.rounded && test.residuals.count == 1, "\\(test)")
        #expect(workspace.removalTolerance(row: 1) == 1e-7)
        let result = try #require(Self.run(lp, options: Self.insideRange))
'''),
# --- the note for the next repair of B
(X,
'''// they stay. It is green on the package as it is, and the pass's repair, which is not in the
// package, is expected to turn it red.
''',
'''// they stay. It is green on the package as it is, and the pass's repair, which is not in the
// package, is expected to turn it red.
//
// Since 2026-12-25 (§13.17 item 106) the finding is no longer in the default: options that name
// no reading leave a near multiple to the engine. The note is about the reading that fixes it,
// `.acceptedInsideRange`, and names it.
'''),
(X,
'''            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateColumns]))
''',
'''            lp, tolerances: .default, mode: .full,
            options: Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: .acceptedInsideRange))
'''),
# --- the finding beside the first repair: the merge
(R,
'''// Met beside the repair of the closing review's findings of group PRE-15 (2026-12-24, with Opus
// 5.6), and not repaired: bare failing tests, red on purpose.
''',
'''// Met beside the repair of the closing review's findings of group PRE-15 (2026-12-24, with Opus
// 5.6), and not repaired: bare failing tests, red on purpose.
//
// Since 2026-12-25 (specification §13.17 item 106) options that name no reading leave a near
// multiple to the engine, and the pair of this test is not merged by them
// (`PRE15SwitchTests.theDefaultTakesNoNearMultipleOfTheReviewsModels`). The test names the
// reading that merges it, `.acceptedInsideRange`, and stays red for that reading.
'''),
(R,
'''            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateColumns]))
''',
'''            lp, tolerances: .default, mode: .full,
            options: Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: .acceptedInsideRange))
'''),
]
