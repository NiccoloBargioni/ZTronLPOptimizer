import pathlib, sys
root = pathlib.Path(sys.argv[1]); mode = sys.argv[2]
def edit(rel, pairs):
    p = root / rel; s = p.read_text(); bad = 0
    for old, new, count in pairs:
        n = s.count(old)
        if n != count:
            print(f"{rel}: expected {count}, found {n}: {old[:90]!r}"); bad += 1; continue
        s = s.replace(old, new)
    if bad: sys.exit(1)
    if mode == "write": p.write_text(s)
    print(f"{rel}: {len(pairs)} edits {'written' if mode == 'write' else 'checked'}")

B = "options: Self.beforeDuplicateColumns"
tests = [
 # The constant.
 ("    private static let twoSingletons = denseLP(",
  "    /// The default rules as they were before rule P8 joined them (PRE-16.6). For the tests of\n"
  "    /// the older rules whose small models hold two columns that are multiples of one another\n"
  "    /// once a row has left: rule P8 merges such a pair, or fixes one of the two, and the model\n"
  "    /// is then decided before the rule under test has anything to show. What the default\n"
  "    /// rules answer on those models now is in `duplicateColumnsAreInTheDefaultRules`.\n"
  "    private static let beforeDuplicateColumns = Presolve.Options(\n"
  "        rules: Presolve.Options.Rules.all.subtracting(.duplicateColumns))\n\n"
  "    private static let twoSingletons = denseLP(", 1),
 ("        let lp = Self.twoSingletons\n        let pre = Presolve.run(lp)\n        #expect(pre.outcome == .reduced)\n        #expect(pre.reduced.m == 1 && pre.reduced.n == 2 && pre.rowOrigin == [2])",
  "        let lp = Self.twoSingletons\n        // (The rules before P8: by default x and y, multiples of one another once the two\n        // singleton rows have left, are decided by rule P8, and the model is solved; PRE-16.6.)\n"
  f"        let pre = Presolve.run(lp, {B})\n        #expect(pre.outcome == .reduced)\n        #expect(pre.reduced.m == 1 && pre.reduced.n == 2 && pre.rowOrigin == [2])", 1),
 ("c: [1, 1], xl: [0, 0], xu: [inf, inf])\n        let pre = Presolve.run(lp)\n        #expect(pre.outcome == .solved)\n        #expect(pre.expandPrimal([]) == [1.5, 2.5])",
  "c: [1, 1], xl: [0, 0], xu: [inf, inf])\n        // (The rules before P8: with P8 the answer is the same and the basis another one, y\n        // nonbasic at 2.5 and the logical of row 0 basic; PRE-16.6.)\n"
  f"        let pre = Presolve.run(lp, {B})\n        #expect(pre.outcome == .solved)\n        #expect(pre.expandPrimal([]) == [1.5, 2.5])", 1),
 ("        let pre = Presolve.run(feasible)\n        #expect(pre.outcome == .reduced)\n        #expect(pre.reduced.m == 1 && pre.rowOrigin == [1])",
  "        // (The rules before P8: by default the two columns of row 1, identical, are decided by\n        // rule P8 and nothing is left to hand a dual to; PRE-16.6.)\n"
  f"        let pre = Presolve.run(feasible, {B})\n        #expect(pre.outcome == .reduced)\n        #expect(pre.reduced.m == 1 && pre.rowOrigin == [1])", 1),
 ("        let pre = Presolve.run(fine)\n        #expect(pre.outcome == .reduced && pre.reduced.m == 1 && pre.reduced.n == 2)",
  f"        let pre = Presolve.run(fine, {B})       // the rules before P8, which solves it (PRE-16.6)\n        #expect(pre.outcome == .reduced && pre.reduced.m == 1 && pre.reduced.n == 2)", 1),
 ("        let preDown = Presolve.run(down)\n",
  f"        let preDown = Presolve.run(down, {B})       // the rules before P8, which solves the rest (PRE-16.6)\n", 1),
 ("        // The default rules give the same.\n        #expect(Presolve.run(lp).rowOrigin == [0] && Presolve.run(mirror).rowOrigin == [0])",
  "        // The default rules before P8 give the same. (With P8, PRE-16.6, x and y are one column\n        // and the row is a bound of it: `duplicateColumnsAreInTheDefaultRules`.)\n"
  f"        #expect(Presolve.run(lp, {B}).rowOrigin == [0] && Presolve.run(mirror, {B}).rowOrigin == [0])", 1),
 ("        // (The set as PRE-11.6 leaves it: P4 joined it in PRE-09.6, P5 in PRE-10.6, P6 in PRE-11.6.)\n"
  "        #expect(Rules.all.contains(.forcingRows) && Rules.all == Rules.v01.union([.redundantRows, .forcingRows, .dominatedColumns, .slackColumns, .freeColumnSingletons]))",
  "        // (The set as PRE-16.6 leaves it: P4 joined it in PRE-09.6, P5 in PRE-10.6, P6 in PRE-11.6,\n        // P8 in PRE-16.6. P7, the duplicate rows, is not in it: PRE-14.6 is not applied.)\n"
  "        #expect(Rules.all.contains(.forcingRows) && Rules.all == Rules.v01.union([.redundantRows, .forcingRows, .dominatedColumns, .slackColumns, .freeColumnSingletons, .duplicateColumns]))", 1),
 ("        let everyRule = Presolve.Options(rules: Presolve.Options.Rules.all.union(.dominatedColumns))\n        for seed in UInt64(0)..<100 {\n            let planted = Self.dominatedInstance(seed)\n            let lp = planted.lp\n            #expect(optimalityViolation(lp, x: planted.primal, y: planted.dual) <= 1e-7",
  "        // (The default rules before P8, PRE-16.6: a column P8 merged comes back with the sum of\n        // the two, not with the known value of one, and this test is of P4.)\n"
  "        let everyRule = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateColumns).union(.dominatedColumns))\n        for seed in UInt64(0)..<100 {\n            let planted = Self.dominatedInstance(seed)\n            let lp = planted.lp\n            #expect(optimalityViolation(lp, x: planted.primal, y: planted.dual) <= 1e-7", 1),
 ("        let pre = Presolve.run(lp)\n        #expect(pre.outcome == .solved && pre.statistics.fired(.slackColumns) == 1 && pre.statistics.fired(.redundantRows) == 1)",
  "        // (The rules before P8, here and below: with P8, PRE-16.6, x and y are merged first, the\n        // answer is the same and the row leaves as a bound of the merged column, not by P2.)\n"
  f"        let pre = Presolve.run(lp, {B})\n        #expect(pre.outcome == .solved && pre.statistics.fired(.slackColumns) == 1 && pre.statistics.fired(.redundantRows) == 1)", 1),
 ("        if let (_, steps, _) = Self.slackRun(lp, options: Presolve.Options()) {\n            #expect(Self.slackSteps(steps) == [[2, 0, 1, -inf, inf, 3, inf]])",
  "        if let (_, steps, _) = Self.slackRun(lp, options: Self.beforeDuplicateColumns) {\n            #expect(Self.slackSteps(steps) == [[2, 0, 1, -inf, inf, 3, inf]])", 1),
 ("        let second = Presolve.run(bounded)\n        #expect(second.outcome == .solved && second.statistics.fired(.redundantRows) == 1)",
  f"        let second = Presolve.run(bounded, {B})\n        #expect(second.outcome == .solved && second.statistics.fired(.redundantRows) == 1)", 1),
 ("        let off = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting(.freeColumnSingletons)))\n        #expect(off.statistics.fired(.freeColumnSingletons) == 0 && off.columnOrigin.contains(2) && off.reduced.c0 == 7)",
  "        // (Without P8 as well, PRE-16.6: the three columns of the one row are multiples of one\n        // another, and P8 fixes two of them and solves the model.)\n"
  "        let off = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting([.freeColumnSingletons, .duplicateColumns])))\n        #expect(off.statistics.fired(.freeColumnSingletons) == 0 && off.columnOrigin.contains(2) && off.reduced.c0 == 7)", 1),
 ("        let byDefault = Presolve.run(lp)\n        #expect(byDefault.outcome == .reduced && byDefault.statistics.fired(.duplicateRows) == 0, \"\\(byDefault.outcome)\")",
  "        // (The default rules before P8. With P8, PRE-16.6, the two columns are one, the rows are\n        // singleton rows and their bounds cross: `duplicateColumnsAreInTheDefaultRules`.)\n"
  f"        let byDefault = Presolve.run(lp, {B})\n        #expect(byDefault.outcome == .reduced && byDefault.statistics.fired(.duplicateRows) == 0, \"\\(byDefault.outcome)\")", 1),
 # The first invariant test: count P8.
 ("        var dominatedColumns = 0\n        for seed in 0..<60 {",
  "        var dominatedColumns = 0\n        var duplicateColumns = 0\n        for seed in 0..<60 {", 1),
 ("            dominatedColumns += pre.statistics.fired(.dominatedColumns)\n            let reduced = pre.reduced\n",
  "            dominatedColumns += pre.statistics.fired(.dominatedColumns)\n            duplicateColumns += pre.statistics.fired(.duplicateColumns)\n            let reduced = pre.reduced\n", 1),
 # The second invariant test.
 ("        var dominatedColumns = 0\n        var freeSingletons = 0\n        for seed in 0..<120 {",
  "        var dominatedColumns = 0\n        var freeSingletons = 0\n        var duplicateColumns = 0\n        var sharedAnotherWay = 0\n        for seed in 0..<120 {", 1),
 ("            freeSingletons += pre.statistics.fired(.freeColumnSingletons)\n            #expect(pre.removedRows >= 1,",
  "            freeSingletons += pre.statistics.fired(.freeColumnSingletons)\n            duplicateColumns += pre.statistics.fired(.duplicateColumns)\n            #expect(pre.removedRows >= 1,", 1),
 ("            // no row, goes to a bound; the singleton follows it.\n",
  "            // no row, goes to a bound; the singleton follows it.\n"
  "            // Where rule P8 fired (PRE-16.6) a column that is kept can differ as well: the two\n"
  "            // columns of a merge get the merged value shared in the postsolve's way, not in\n"
  "            // the known point's, which is another optimal point where their reduced cost at\n"
  "            // the known duals is 0 (where it is not, both are on the bounds that the merged\n"
  "            // column's bound is the sum of, and come back there). The steps are not read\n"
  "            // here: on a seed where P8 fired, any column with reduced cost 0 may differ.\n", 1),
 ("                #expect(\n                    !keptColumns.contains(Int32(j)) && abs(knownD[j]) <= 1e-9 && costless,\n                    \"seed \\(seed): primal, column \\(j)\")",
  "                let leftWithNothingHoldingIt = !keptColumns.contains(Int32(j)) && abs(knownD[j]) <= 1e-9 && costless\n"
  "                let sharedByAMerge = pre.statistics.fired(.duplicateColumns) > 0 && abs(knownD[j]) <= 1e-9\n"
  "                if !leftWithNothingHoldingIt && sharedByAMerge { sharedAnotherWay += 1 }\n"
  "                #expect(leftWithNothingHoldingIt || sharedByAMerge, \"seed \\(seed): primal, column \\(j)\")", 1),
]
edit("Tests/ZTronLPCoreTests/PresolveTests.swift", tests)

more = [
 ("        #expect(dominatedColumns > 0)\n",
  "        #expect(dominatedColumns > 0)\n"
  "        // Rule P8 (PRE-16.6): what it did on these 60 problems is printed, not required.\n"
  "        print(\"PRE-16.6, random problems: rule P8 fired \\(duplicateColumns) times on 60 problems\")\n", 1),
 ("        #expect(freeSingletons > 0)                       // … and singletons that P6 took (PRE-11.6)\n",
  "        #expect(freeSingletons > 0)                       // … and singletons that P6 took (PRE-11.6)\n"
  "        #expect(duplicateColumns > 0 && sharedAnotherWay > 0)   // … and columns that P8 merged or fixed (PRE-16.6)\n"
  "        print(\"PRE-16.6, constructed problems: rule P8 fired \\(duplicateColumns) times on 120 problems; \"\n"
  "            + \"\\(sharedAnotherWay) columns with reduced cost 0 came back elsewhere than the known point has them\")\n", 1),
 ("            #expect(x == expected && violation.bounds == 0 && violation.rows == 0, \"z = \\(z): \\(x), violation \\(violation)\")\n        }\n    }\n}\n",
  "            #expect(x == expected && violation.bounds == 0 && violation.rows == 0, \"z = \\(z): \\(x), violation \\(violation)\")\n        }\n    }\n\n"
  "    /// PRE-16.6. Rule P8 is among the default rules: by default two columns that are\n"
  "    /// multiples of one another, costs included, become one.\n"
  "    ///\n"
  "    /// And what the default rules answer now on the small models of the older rules' tests\n"
  "    /// that this step pinned to the rules before P8 (`beforeDuplicateColumns`): each of them\n"
  "    /// held two columns that are multiples of one another once a row had left, and each is\n"
  "    /// now decided by presolve alone, with the optimal point, optimal duals and a basis of m\n"
  "    /// columns that can be factored (the expected points are the ones their tests' comments\n"
  "    /// derive; measured 2026-12-14).\n"
  "    @Test func duplicateColumnsAreInTheDefaultRules() {\n"
  "        typealias Rules = Presolve.Options.Rules\n"
  "        #expect(Rules.all.contains(.duplicateColumns) && Presolve.Options().rules == .all)\n"
  "        #expect(!Rules.v01.contains(.duplicateColumns))\n"
  "        // a₁ = 2·a₀ and c₁ = 2·c₀: z = x₀ + 2·x₁ in [0, 4 + 2·3], and x₁ leaves.\n"
  "        let lp = denseLP(rows: [[1, 2, 1], [2, 4, -1]], rl: [2, -inf], ru: [inf, 9], c: [1, 2, 1], xl: [0, 0, 0], xu: [4, 3, 5])\n"
  "        let pre = Presolve.run(lp)\n"
  "        #expect(pre.outcome == .reduced && pre.statistics.fired(.duplicateColumns) == 1 && pre.columnOrigin == [0, 2])\n"
  "        #expect(pre.reduced.xl == [0, 0] && pre.reduced.xu == [10, 5] && pre.usedRulesBeyondV01)\n"
  "        let before = Presolve.run(lp, options: Self.beforeDuplicateColumns)\n"
  "        #expect(before.statistics.fired(.duplicateColumns) == 0 && before.columnOrigin == [0, 1, 2])\n\n"
  "        // The models pinned by this step, under the default rules.\n"
  "        let withoutP6 = Presolve.Options(rules: Rules.all.subtracting(.freeColumnSingletons))\n"
  "        let solved: [(name: String, lp: CompiledLP, options: Presolve.Options, x: [Double], y: [Double])] = [\n"
  "            (\"ofSeveralRowsOnOneColumnTheTightestClaimsTheDual\", Self.twoSingletons, Presolve.Options(), [2, 3], [0, 1, 1]),\n"
  "            (\"anEqualitySingletonFixesItsColumn\",\n"
  "             denseLP(rows: [[2, 0], [1, 1]], rl: [3, 4], ru: [3, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf]), Presolve.Options(), [1.5, 2.5], [0, 1]),\n"
  "            (\"emptyRowsAreCheckedAndRemoved\",\n"
  "             denseLP(rows: [[0, 0], [1, 1]], rl: [-1, 2], ru: [2, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf]), Presolve.Options(), [2, 0], [0, 1]),\n"
  "            (\"aRowEmptiedBySubstitutionIsChecked\",\n"
  "             denseLP(rows: [[1, 1, 0], [0, 0, 1]], rl: [1, -inf], ru: [inf, 1.5], c: [1, 1, 1], xl: [0, 0, 1], xu: [inf, inf, 1]),\n"
  "             Presolve.Options(), [1, 0, 1], [1, 0]),\n"
  "            (\"aFarSideDoesNotMakeTheNearSideRedundant\",\n"
  "             denseLP(rows: [[1, 1]], rl: [1], ru: [1e9], c: [1, 1], xl: [0, 0], xu: [1, 1]), Presolve.Options(), [1, 0], [1]),\n"
  "            (\"aFarSideDoesNotMakeTheNearSideRedundant, the mirror\",\n"
  "             denseLP(rows: [[1, 1]], rl: [-1e9], ru: [1], c: [-1, -1], xl: [0, 0], xu: [1, 1]), Presolve.Options(), [1, 0], [-1]),\n"
  "            (\"aRowFreedByItsSlackIsRemoved\",\n"
  "             denseLP(rows: [[1, 1, 1]], rl: [3], ru: [inf], c: [1, 1, 0], xl: [0, 0, -inf], xu: [10, 10, inf]), Presolve.Options(), [0, 0, 3], [0]),\n"
  "            (\"aRowFreedByItsSlackIsRemoved, the slack with a bound\",\n"
  "             denseLP(rows: [[1, 1, 1]], rl: [3], ru: [inf], c: [1, 1, 0], xl: [0, 0, 1], xu: [10, 10, inf]), Presolve.Options(), [0, 0, 3], [0]),\n"
  "            (\"aFreeSingletonIsRemovedWithItsRow, P6 off\",\n"
  "             denseLP(rows: [[2, -3, 4]], rl: [12], ru: [12], c: [3, 5, 2], xl: [0, 0, -inf], xu: [10, 10, inf], c0: 7), withoutP6, [0, 0, 3], [0.5]),\n"
  "        ]\n"
  "        let none = Basis(status: [], basic: [])\n"
  "        for model in solved {\n"
  "            let pre = Presolve.run(model.lp, options: model.options)\n"
  "            #expect(pre.outcome == .solved && pre.statistics.fired(.duplicateColumns) >= 1, \"\\(model.name): \\(pre.outcome)\")\n"
  "            guard pre.outcome == .solved else { continue }\n"
  "            let x = pre.expandPrimal([])\n"
  "            let y = pre.expandDual([])\n"
  "            #expect(x == model.x && y == model.y, \"\\(model.name): x = \\(x), y = \\(y)\")\n"
  "            #expect(optimalityViolation(model.lp, x: x, y: y) == 0, \"\\(model.name)\")\n"
  "            let basis = pre.expandBasis(none)\n"
  "            #expect(basicCount(basis) == model.lp.m && isFactorable(basis, of: model.lp), \"\\(model.name): \\(basis.status)\")\n"
  "            #expect(pre.reduceBasis(basis) == none, \"\\(model.name)\")\n"
  "        }\n"
  "        // `anEmptyColumnThatImprovesForeverIsRecordedNotDecided`: the rest is solved, the record stays.\n"
  "        let down = denseLP(rows: [[1, 1, 0]], rl: [1], ru: [inf], c: [1, 1, 1], xl: [0, 0, -inf], xu: [inf, inf, 5])\n"
  "        let preDown = Presolve.run(down)\n"
  "        #expect(preDown.outcome == .solved && preDown.unboundedColumn == 2 && preDown.unboundedDirection == -1)\n"
  "        #expect(preDown.expandPrimal([]) == [1, 0, 5] && preDown.unboundedColumnRay().map { down.rayCheck($0) == nil } == true)\n"
  "        // `duplicateRowsWithDisjointRangesAreInfeasible`: x + y ≤ 4 and 2x + 2y ≥ 10 are bounds of\n"
  "        // the merged column, 5 above 4. Rule P7 is not among the default rules and has not fired.\n"
  "        let disjoint = denseLP(rows: [[1, 1], [2, 2]], rl: [-inf, 10], ru: [4, inf], c: [1, 1], xl: [0, 0], xu: [10, 10])\n"
  "        let byDefault = Presolve.run(disjoint)\n"
  "        if case .infeasible(let reason) = byDefault.outcome {\n"
  "            #expect(reason.contains(\"lower bound 5.0 above upper bound 4.0\"), \"\\(reason)\")\n"
  "        } else {\n"
  "            Issue.record(\"the outcome is \\(byDefault.outcome)\")\n"
  "        }\n"
  "        #expect(byDefault.statistics.fired(.duplicateRows) == 0)\n"
  "    }\n}\n", 1),
]
edit("Tests/ZTronLPCoreTests/PresolveTests.swift", more)

notes = [
 ("    /// The finding `anImpliedFreeColumnTakenBeforeAMergeKeepsItsPromise` costs a reduction,\n"
  "    /// not the answer, on its own problem: the run that is made again without implied free\n"
  "    /// columns returns a reduced problem whose points come back inside every bound and row of\n"
  "    /// the problem as given, with the objective they had, and the least of them is the\n"
  "    /// problem's optimum, 10 (f = 10 − A, so the cost is 10 + 2A + 4B).\n",
  "    /// The finding `anImpliedFreeColumnTakenBeforeAMergeKeepsItsPromise` cost a reduction,\n"
  "    /// not the answer, on its own problem. As first measured (before the repair of step\n"
  "    /// 16.6): the promise was called broken, the run was made again without implied free\n"
  "    /// columns, and it returned a reduced problem whose points come back inside every bound\n"
  "    /// and row of the problem as given, with the objective they had, the least of them the\n"
  "    /// problem's optimum, 10 (f = 10 − A, so the cost is 10 + 2A + 4B). Since the repair\n"
  "    /// (`impliedFreePromisesHold()` reads a merge step, PRE-16.6) the promise is called\n"
  "    /// kept and the first run stands, with one column left: the same holds of its points,\n"
  "    /// which is what this test asks, of whichever run answers.\n", 1),
 ("    /// The finding `aSolvedProblemsPointIsInsideItsBoundsWhereAPromiseWasReadOverTheRemovedColumn`\n"
  "    /// by rule set, as measured: with the rules of the review (v0.1, P4, P6, P8) the point\n"
  "    /// comes back with x_f = −4.999999969612645e-05 (a bound missed by 5e-5, a row by 5e-9);\n"
  "    /// with the same rules without P8 the presolve answers \"infeasible\" (the promise is\n"
  "    /// called broken, the run is made again, and the crossing of f's bounds by 5e-5 is\n"
  "    /// above the tolerance); with the default rules, with and without P8, the point misses\n"
  "    /// a bound by 5e-9 and no more. So the finding needs a rule set that is not the default\n"
  "    /// one with P8 added, on this problem.\n",
  "    /// The finding `aSolvedProblemsPointIsInsideItsBoundsWhereAPromiseWasReadOverTheRemovedColumn`\n"
  "    /// by rule set. As first measured (before the repair of step 16.6): with the rules of\n"
  "    /// the review (v0.1, P4, P6, P8) the point came back with x_f = −4.999999969612645e-05\n"
  "    /// (a bound missed by 5e-5, a row by 5e-9); with the same rules without P8 the presolve\n"
  "    /// answered \"infeasible\" (the promise is called broken, the run is made again, and the\n"
  "    /// crossing of f's bounds by 5e-5 is above the tolerance); with the default rules, with\n"
  "    /// and without P8, the point missed a bound by 5e-9 and no more.\n"
  "    ///\n"
  "    /// Since the repair (`impliedFreePromisesHold()` reads a merge step, PRE-16.6) the\n"
  "    /// rules of the review answer what the same rules without P8 answer, \"infeasible\"\n"
  "    /// with the same sentence, and no point comes back outside a bound; the default rules,\n"
  "    /// with and without P8, answer as before. (The problem as given has no point: its rows\n"
  "    /// cross by 1e-8.)\n", 1),
 ("        let withP8 = Presolve.run(lp, options: Presolve.Options(rules: reviewed))\n"
  "        #expect(withP8.outcome == .solved, \"\\(withP8.outcome)\")\n"
  "        if withP8.outcome == .solved {\n"
  "            let x = withP8.expandPrimal([])\n"
  "            let violation = lp.maxViolation(at: x)\n"
  "            #expect(x[2] < -4.9e-5 && x[2] > -5.1e-5 && violation.bounds > 4.9e-5 && violation.rows < 1e-8, \"\\(x), \\(violation)\")\n"
  "        }\n"
  "        let withoutP8 = Presolve.run(lp, options: Presolve.Options(rules: reviewed.subtracting([.duplicateColumns])))\n"
  "        var calledInfeasible = false\n"
  "        if case .infeasible = withoutP8.outcome { calledInfeasible = true }\n"
  "        #expect(calledInfeasible, \"\\(withoutP8.outcome)\")\n"
  "        for rules in [Presolve.Options.Rules.all, Presolve.Options.Rules.all.union([.duplicateColumns])] {\n",
  "        for rules in [reviewed, reviewed.subtracting([.duplicateColumns])] {\n"
  "            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))\n"
  "            if case .infeasible(let reason) = pre.outcome {\n"
  "                #expect(reason.contains(\"lower bound 0.0 above upper bound -4.99999\"), \"\\(reason)\")\n"
  "            } else {\n"
  "                Issue.record(\"rules \\(rules.rawValue): the outcome is \\(pre.outcome)\")\n"
  "            }\n"
  "        }\n"
  "        for rules in [Presolve.Options.Rules.all.subtracting([.duplicateColumns]), Presolve.Options.Rules.all.union([.duplicateColumns])] {\n", 1),
 ("    /// size; under the other reading there is no record and the working cost is 0; without\n"
  "    /// P8 there is no record under either.\n",
  "    /// size; under the other reading there is no record and the working cost is 0; without\n"
  "    /// P8 there is no record under either. (Since step 16.6 the default rules hold P8: the\n"
  "    /// record is made on every solve of this instance, and the engines refuse it and solve\n"
  "    /// again without presolve.)\n", 1),
 ("            #expect(run(.all, zeroCost).unboundedColumn == nil, \"without P8, \\(zeroCost)\")\n",
  "            #expect(run(Presolve.Options.Rules.all.subtracting([.duplicateColumns]), zeroCost).unboundedColumn == nil, \"without P8, \\(zeroCost)\")\n", 1),
]
edit("Tests/ZTronLPCoreTests/PRE16NoteTests.swift", notes)
