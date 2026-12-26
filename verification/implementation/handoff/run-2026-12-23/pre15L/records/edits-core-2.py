F = 'Tests/ZTronLPCoreTests/ReviewPRE15GroupFindingTests.swift'
T = 'Tests/ZTronLPCoreTests/PresolveTests.swift'
C = 'Tests/ZTronLPCoreTests/RoundedCostRepairTests.swift'
M = 'Tests/ZTronLPCoreTests/PresolveMILPTests.swift'
D = 'Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift'
PR = 'Tests/ZTronLPCoreTests/ProbingTests.swift'
V = 'Tests/ZTronLPCoreTests/ReviewMPR01ConfirmationTests.swift'
LONG = '"\\(pre.outcome) \\(pre.columnOrigin) \\(pre.rowOrigin) \\(Self.bits(pre.reduced.xl)) \\(Self.bits(pre.reduced.xu)) \\(Self.bits(pre.reduced.rl)) \\(Self.bits(pre.reduced.ru)) \\(Self.bits(pre.reduced.c)) \\(pre.reduced.c0.bitPattern)"'
LONGI = LONG.replace('pre.', 'inside.')
EDITS = [
(F,
'''// engines' targets (`RepairPRE15SimplexFindingTests`, `RepairPRE15InteriorPointFindingTests`:
// red until that day, green since, not edited).
''',
'''// engines' targets (`noReducedCostOfTheAnswerNamesABoundThatItsColumnIsNotOn` of
// `RepairPRE15SimplexFindingTests` and of `RepairPRE15InteriorPointFindingTests`: red until
// that day, green since, not edited).
'''),
# --- PresolveTests: the range test is a reading's
(T,
'''    /// with the rules of v0.1 and P8 it is not answered infeasible and keeps both columns.
    @Test func aNearMultipleColumnIsFixedOnlyInsideItsRange() {
        func near(upper: Double, lower: Double) -> CompiledLP {
            denseLP(
                rows: [[1, 1], [1, 1 + 9e-11]], rl: [1, lower], ru: [1, inf], c: [0, 1], xl: [-inf, 0], xu: [inf, upper])
        }
        let fresh = PresolveWorkspace(near(upper: 1e6, lower: 1), tolerances: .default, mode: .full, options: Self.onlyDuplicateColumns)
''',
'''    /// with the rules of v0.1 and P8 it is not answered infeasible and keeps both columns.
    ///
    /// (The range test is the reading `.acceptedInsideRange` of
    /// `Presolve.Options.nearDuplicateColumns`, which this test names since 2026-12-25; until
    /// then options that name no reading were that reading. They are `.left` now, §13.17 item
    /// 106, and leave the pair whatever its range: the lines after "The default".)
    @Test func aNearMultipleColumnIsFixedOnlyInsideItsRange() {
        func near(upper: Double, lower: Double) -> CompiledLP {
            denseLP(
                rows: [[1, 1], [1, 1 + 9e-11]], rl: [1, lower], ru: [1, inf], c: [0, 1], xl: [-inf, 0], xu: [inf, upper])
        }
        let insideRange = Self.duplicateColumnOptions(.acceptedInsideRange)
        let fresh = PresolveWorkspace(near(upper: 1e6, lower: 1), tolerances: .default, mode: .full, options: insideRange)
'''),
(T,
'''        if let (pre, workspace) = Self.duplicateRun(near(upper: 1e6, lower: 1), options: Self.onlyDuplicateColumns) {
''',
'''        if let (pre, workspace) = Self.duplicateRun(near(upper: 1e6, lower: 1), options: insideRange) {
'''),
(T,
'''        if let (pre, workspace) = Self.duplicateRun(near(upper: 100, lower: 1), options: Self.onlyDuplicateColumns) {
''',
'''        if let (pre, workspace) = Self.duplicateRun(near(upper: 100, lower: 1), options: insideRange) {
'''),
(T,
'''        } else {
            Issue.record("x_k in [0, 100]: declared infeasible")
        }

        // The whole problem of part 3: feasible, and not answered infeasible.
''',
'''        } else {
            Issue.record("x_k in [0, 100]: declared infeasible")
        }

        // The default: the pair is left whatever its range.
        for upper in [100.0, 1e6] {
            if let (pre, workspace) = Self.duplicateRun(near(upper: upper, lower: 1), options: Self.onlyDuplicateColumns) {
                #expect(
                    pre.columnOrigin == [0, 1] && workspace.steps.isEmpty,
                    "the default, x_k in [0, \\(upper)]: steps \\(workspace.steps), columns \\(pre.columnOrigin)")
            } else {
                Issue.record("the default, x_k in [0, \\(upper)]: declared infeasible")
            }
        }

        // The whole problem of part 3: feasible, and not answered infeasible.
'''),
(T,
'''        // Which test it was, on a fresh workspace under the default reading.
        func tests(_ lp: CompiledLP, _ ratio: Double) -> (columns: PresolveWorkspace.MergeColumnsPass?, costs: PresolveWorkspace.MergeCostsPass?, bounds: Bool, free: Bool) {
            let w = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.onlyDuplicateColumns)
''',
'''        // Which test it was, on a fresh workspace under the reading `.acceptedInsideRange` (until
        // 2026-12-25 these lines ran on options that name no reading, which were that reading;
        // what those options do now is asked after them: §13.17 item 106).
        func tests(
            _ lp: CompiledLP, _ ratio: Double, _ reading: Presolve.Options.NearDuplicateColumns = .acceptedInsideRange
        ) -> (columns: PresolveWorkspace.MergeColumnsPass?, costs: PresolveWorkspace.MergeCostsPass?, bounds: Bool, free: Bool) {
            let w = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.duplicateColumnOptions(reading))
'''),
(T,
'''        #expect(asGiven.mergeColumnsTest(kept: 0, removed: 1, ratio: 1) == .notAsked && asGiven.mergeCostsTest(kept: 0, removed: 1, ratio: 1) == .notAsked)
''',
'''        #expect(asGiven.mergeColumnsTest(kept: 0, removed: 1, ratio: 1) == .notAsked && asGiven.mergeCostsTest(kept: 0, removed: 1, ratio: 1) == .notAsked)
        // The default, `.left`: near columns and near costs are refused whatever the bounds, and a
        // multiple with a rounded product passes both tests as it does above.
        #expect(PresolveWorkspace(near(100), tolerances: .default, mode: .full, options: Self.onlyDuplicateColumns).nearDuplicateColumns == .left)
        #expect(tests(near(100), 1, .left).columns == nil && tests(near(100), 1, .left).costs == .roundedProduct)
        #expect(tests(costs([1, 1 - 9e-11]), 1, .left).columns == .exact && tests(costs([1, 1 - 9e-11]), 1, .left).costs == nil)
        let whole = tests(costs([3, 6], ratio: 2), 2, .left)
        #expect(whole.columns == .exact && whole.costs == .roundedProduct && whole.bounds, "\\(whole)")
'''),
# --- the wide planted problems: the count of columns that leave
(C,
'''        var records: [Int] = []
        var columns = 0
        for k in 0..<3334 where (k / 5) % 5 >= 2 {
            let pre = Presolve.run(Self.wide(k))
            if pre.unboundedColumn != nil { records.append(k) }
            columns += pre.removedColumns
        }
        print("ROUNDEDCOSTS of the 1995 wide planted problems \\(records.count) record a column; \\(columns) columns leave")
        #expect(records.isEmpty, "\\(records)")
        // 41,669 on the state the repair was made on. The repairs of 2026-12-24 that went in before
        // it take two columns more, with it (41,671) and without (41,633).
        #expect(columns == 41_671, "\\(columns)")
''',
'''        var records: [Int] = []
        var columns = 0
        var recordsInsideRange: [Int] = []
        var columnsInsideRange = 0
        for k in 0..<3334 where (k / 5) % 5 >= 2 {
            let pre = Presolve.run(Self.wide(k))
            if pre.unboundedColumn != nil { records.append(k) }
            columns += pre.removedColumns
            let insideRange = Presolve.run(Self.wide(k), options: Presolve.Options(nearDuplicateColumns: .acceptedInsideRange))
            if insideRange.unboundedColumn != nil { recordsInsideRange.append(k) }
            columnsInsideRange += insideRange.removedColumns
        }
        print("ROUNDEDCOSTS of the 1995 wide planted problems \\(records.count) record a column; \\(columns) columns leave "
            + "(\\(columnsInsideRange) behind the reading .acceptedInsideRange, \\(recordsInsideRange.count) records)")
        #expect(records.isEmpty, "\\(records)")
        // 41,669 on the state the repair was made on. The repairs of 2026-12-24 that went in before
        // it take two columns more, with it (41,671) and without (41,633).
        // Read again on 2026-12-25 (§13.17 item 106), 41,671 until then: rule P8 leaves a near
        // multiple of a column, and near costs with it, to the engine by default, and 235 columns
        // fewer leave. Behind the reading of before the number is the old one, and no column is
        // recorded there either.
        #expect(columns == 41_436, "\\(columns)")
        #expect(columnsInsideRange == 41_671 && recordsInsideRange.isEmpty, "\\(columnsInsideRange), \\(recordsInsideRange)")
'''),
# --- the fingerprints of before a group keep the reading they were recorded with
(M,
'''    static func stepsAfterThePasses(_ lp: CompiledLP, mode: Presolve.Mode, rules: Rules) -> String {
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules))
''',
'''    /// `near`: the reading of rule P8 for a near multiple; `nil` is the default's.
    static func stepsAfterThePasses(
        _ lp: CompiledLP, mode: Presolve.Mode, rules: Rules, near: Presolve.Options.NearDuplicateColumns? = nil
    ) -> String {
        var options = Presolve.Options(rules: rules)
        if let near { options.nearDuplicateColumns = near }
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: options)
'''),
(M,
'''            for (mode, rules) in [(Presolve.Mode.full, Rules.all), (.reduceMILP, Rules.milp.subtracting(.doubletonEquations))] {
                Self.fingerprint(Self.stepsAfterThePasses(lp, mode: mode, rules: rules), into: &hash)
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules))
''',
'''            // (§13.17 item 106: since 2026-12-25 rule P8 leaves a near multiple of a column to
            // the engine by default, after the number below was recorded; the run keeps the
            // reading it was recorded with, `.acceptedInsideRange`, and the number is
            // unchanged. By the default:
            // `theFingerprintOfTheLinearProgramsWithTheDoubletonRule`.)
            for (mode, rules) in [(Presolve.Mode.full, Rules.all), (.reduceMILP, Rules.milp.subtracting(.doubletonEquations))] {
                Self.fingerprint(Self.stepsAfterThePasses(lp, mode: mode, rules: rules, near: .acceptedInsideRange), into: &hash)
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules, nearDuplicateColumns: .acceptedInsideRange))
'''),
(PR,
'''                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting([.integerRows, .doubletonEquations])))
''',
'''                // (§13.17 item 106: the same for the reading of rule P8 for a near multiple
                // of a column, `.left` by default since 2026-12-25; the runs keep the reading
                // they were recorded with, and the number is unchanged. By the default:
                // the same twin.)
                let pre = Presolve.run(
                    lp, mode: mode,
                    options: .init(rules: rules.subtracting([.integerRows, .doubletonEquations]), nearDuplicateColumns: .acceptedInsideRange))
'''),
(V,
'''                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows)))
''',
'''                // (§13.17 item 106: the same for the reading of rule P8 for a near multiple
                // of a column, `.left` by default since 2026-12-25; the runs keep the reading
                // they were recorded with, and the number is unchanged. By the default:
                // `PresolveMILPTests.theFingerprintOfProbingsFamiliesWithTheDoubletonRule`.)
                let pre = Presolve.run(
                    lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows), nearDuplicateColumns: .acceptedInsideRange))
'''),
# --- the twins follow the default, and hold the number of before behind the reading of before
(D,
'''        #expect(Rules.milp.subtracting(.doubletonEquations) == Rules.all)
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var firedOn = 0
        var fired = 0
        for seed in 0..<Self.plantedLPCount {
            let lp = Self.plantedLP(seed)
            for (mode, rules) in [(Presolve.Mode.full, Rules.all), (.reduceMILP, Rules.milp)] {
                Self.fingerprint(Self.stepsAfterThePasses(lp, mode: mode, rules: rules), into: &hash)
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules))
                Self.fingerprint(
                    ''' + LONG + ''',
                    into: &hash)
            }
''',
'''        #expect(Rules.milp.subtracting(.doubletonEquations) == Rules.all)
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        // The same fingerprint behind the reading of rule P8 that was the default until
        // 2026-12-25, `.acceptedInsideRange`, and on how many of the 100 runs the two differ.
        var hashInsideRange: UInt64 = 0xcbf2_9ce4_8422_2325
        var runsThatDiffer = 0
        var firedOn = 0
        var fired = 0
        for seed in 0..<Self.plantedLPCount {
            let lp = Self.plantedLP(seed)
            for (mode, rules) in [(Presolve.Mode.full, Rules.all), (.reduceMILP, Rules.milp)] {
                let steps = Self.stepsAfterThePasses(lp, mode: mode, rules: rules)
                Self.fingerprint(steps, into: &hash)
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules))
                Self.fingerprint(
                    ''' + LONG + ''',
                    into: &hash)
                let stepsInside = Self.stepsAfterThePasses(lp, mode: mode, rules: rules, near: .acceptedInsideRange)
                Self.fingerprint(stepsInside, into: &hashInsideRange)
                let inside = Presolve.run(lp, mode: mode, options: .init(rules: rules, nearDuplicateColumns: .acceptedInsideRange))
                Self.fingerprint(
                    ''' + LONGI + ''',
                    into: &hashInsideRange)
                if steps != stepsInside || !Self.sameBits(pre, inside) { runsThatDiffer += 1 }
            }
'''),
(D,
'''        // The planted problems 15, 22, 37 and 46 had such a record; every other line is what it was.
        // Before it the fingerprint was 1_625_257_213_215_306_357.
        #expect(hash == 16_050_820_296_474_285_822, "the fingerprint with the rule is \\(hash)")
''',
'''        // The planted problems 15, 22, 37 and 46 had such a record; every other line is what it was.
        // Before it the fingerprint was 1_625_257_213_215_306_357.
        // §13.17 item 106 (2026-12-25): rule P8 leaves a near multiple of a column, and near costs
        // with it, to the engine by default. Behind the reading of before, `.acceptedInsideRange`,
        // the number is the old one, which the second line holds; the third says on how many of
        // the 100 runs the two readings give something else.
        // Before it the fingerprint was 16_050_820_296_474_285_822.
        #expect(hash == 9_855_838_984_288_743_104, "the fingerprint with the rule is \\(hash)")
        #expect(hashInsideRange == 16_050_820_296_474_285_822, "behind the reading of before it is \\(hashInsideRange)")
        #expect(runsThatDiffer == -1, "\\(runsThatDiffer) of 100 runs differ between the readings")
'''),
(D,
'''                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows)))
                ReviewMPR01Support.mix("\\(name)\\t\\(label)\\t\\(ProbingTests.whole(pre))\\n", into: &hash)
                lines += 1
                if label == "reduceMILP/milp" && pre.statistics.fired(.doubletonEquations) > 0 { firedOn += 1 }
''',
'''                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows)))
                ReviewMPR01Support.mix("\\(name)\\t\\(label)\\t\\(ProbingTests.whole(pre))\\n", into: &hash)
                // The same line behind the reading of rule P8 that was the default until
                // 2026-12-25, `.acceptedInsideRange` (§13.17 item 106).
                let inside = Presolve.run(
                    lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows), nearDuplicateColumns: .acceptedInsideRange))
                ReviewMPR01Support.mix("\\(name)\\t\\(label)\\t\\(ProbingTests.whole(inside))\\n", into: &hashInsideRange)
                if ProbingTests.whole(pre) != ProbingTests.whole(inside) { linesThatDiffer += 1 }
                lines += 1
                if label == "reduceMILP/milp" && pre.statistics.fired(.doubletonEquations) > 0 { firedOn += 1 }
'''),
(D,
'''        // The planted problems 15, 22 and 37 (LP and MILP) had such a record; every other line is what it was.
        // Before it the fingerprint was 1_407_704_316_383_716_915.
''',
'''        // The planted problems 15, 22 and 37 (LP and MILP) had such a record; every other line is what it was.
        // Before it the fingerprint was 1_407_704_316_383_716_915.
        // §13.17 item 106 (2026-12-25): rule P8 leaves a near multiple of a column, and near costs
        // with it, to the engine by default. Behind the reading of before, `.acceptedInsideRange`,
        // the number is the old one, which the second line holds; the third says how many of the
        // 1680 lines are another line under the two readings.
        // Before it the fingerprint was 7_017_165_282_659_490_155.
'''),
(D,
'''        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var lines = 0
        var models = 0
        var firedOn = 0
''',
'''        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var hashInsideRange: UInt64 = 0xcbf2_9ce4_8422_2325
        var linesThatDiffer = 0
        var lines = 0
        var models = 0
        var firedOn = 0
'''),
(D,
'''        #expect(hash == 7_017_165_282_659_490_155, "the fingerprint with the rule is \\(hash)")
''',
'''        #expect(hash == 10_438_927_013_596_968_295, "the fingerprint with the rule is \\(hash)")
        #expect(hashInsideRange == 7_017_165_282_659_490_155, "behind the reading of before it is \\(hashInsideRange)")
        #expect(linesThatDiffer == -1, "\\(linesThatDiffer) of \\(lines) lines differ between the readings")
'''),
]
