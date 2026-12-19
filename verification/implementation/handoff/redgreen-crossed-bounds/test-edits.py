"""test-edits.py <package root> check|write : the older tests that pinned the rule on crossed bounds
as it was (relative, the midpoint), brought up to date with the rule of 2026-12-14."""
import pathlib, sys
root = pathlib.Path(sys.argv[1]); mode = sys.argv[2]
def edit(rel, pairs):
    p = root / rel; s = p.read_text(); bad = 0
    for old, new in pairs:
        n = s.count(old)
        if n != 1:
            print(f"{rel}: expected 1, found {n}: {old[:90]!r}"); bad += 1; continue
        s = s.replace(old, new)
    if bad: sys.exit(1)
    if mode == "write": p.write_text(s)
    print(f"{rel}: {len(pairs)} edits {'written' if mode == 'write' else 'checked'}")

edit("Tests/ZTronLPCoreTests/CrossedBoundTests.swift", [
 ("        (1 + 1e-9, 1, false),        // noise: 1e-9 ≤ 1e-7 · 2\n"
  "        (1 + 1e-6, 1, true),         // 1e-6 > 1e-7 · 2\n"
  "        (1e6 + 0.05, 1e6, false),    // relative to the bound: 0.05 ≤ 1e-7 · (1 + 1e6)\n",
  "        (1 + 1e-9, 1, false),        // 1e-9 ≤ 1e-7\n"
  "        (1 + 1e-6, 1, true),         // 1e-6 > 1e-7\n"
  "        // The tolerance is an absolute number since 2026-12-14 (`CrossedBoundsRuleTests`).\n"
  "        // Until then: not crossed, 0.05 ≤ 1e-7 · (1 + 1e6).\n"
  "        (1e6 + 0.05, 1e6, true),\n"),
])

edit("Tests/ZTronLPCoreTests/PRE166FindingTests.swift", [
 ("// A finding met while step PRE-16.6 (rule P8 among the default rules) was rehearsed in a\n"
  "// scratch copy, 2026-12-14, as a test that fails on purpose. The step is not applied: the\n"
  "// rule is named here. Written by the session; nothing is repaired.\n",
  "// A finding met while step PRE-16.6 (rule P8 among the default rules) was rehearsed in a\n"
  "// scratch copy, 2026-12-14, written by the session as a test that failed on purpose.\n"
  "// Repaired the same day on the owner's word (\"we make the same pick\" as HiGHS): red\n"
  "// before (`handoff/redgreen-crossed-bounds/red-before-the-change-findings.log`), green\n"
  "// since. The rule and its other tests: `CrossedBoundsRuleTests`.\n"),
 ("/// `x + y = B` and `x + y = B + δ` with x, y ≥ 0 has no point. Rule P8 makes one column of\n"
  "/// x and y (identical columns, equal costs); the two rows are then singleton rows of that\n"
  "/// column, and bounds that cross by δ ≤ `feasibility·(1 + |lower|)` (1e-7 relative by\n"
  "/// default) are read as a fixed\n"
  "/// column at the midpoint (`normalizeBounds`, v0.1's rule). So the presolve answers\n"
  "/// \"solved\" with a point that misses each row by δ/2, and every engine that asks it answers\n"
  "/// \"optimal\" (or \"unbounded\", where an empty column improves forever). Without P8 the rows\n"
  "/// are left to the engine, which answers \"infeasible\"\n"
  "/// (`ZTronLPInteriorPointTests.InfeasibleModelTests`, `PRE166SimplexNoteTests`).\n",
  "/// `x + y = B` and `x + y = B + δ` with x, y ≥ 0 has no point. Rule P8 makes one column of\n"
  "/// x and y (identical columns, equal costs); the two rows are then singleton rows of that\n"
  "/// column. As the finding was met, bounds that crossed by δ ≤ `feasibility·(1 + |lower|)`\n"
  "/// were read as a fixed column at the midpoint (`normalizeBounds`, v0.1's rule): the\n"
  "/// presolve answered \"solved\" with a point that missed each row by δ/2, and every engine\n"
  "/// that asked it answered \"optimal\" (or \"unbounded\", where an empty column improves\n"
  "/// forever). Since the repair the second row is judged with the column at the first row's\n"
  "/// value and missed by δ: \"infeasible\", as without P8, where the rows are left to the\n"
  "/// engine (`ZTronLPInteriorPointTests.InfeasibleModelTests`, `PRE166SimplexNoteTests`).\n"),
 ("/// What was measured beside the finding, kept green (2026-12-14, by the session).\n",
  "/// What was measured beside the finding, kept green (2026-12-14, by the session; the two\n"
  "/// notes on the midpoint say what the answer is since the repair, and what it was).\n"),
 ("    /// With P8 named, as measured: \"solved\", the kept column at B + δ/2, each row missed by\n"
  "    /// δ/2 (0.5 and 0.005), no bound missed.\n"
  "    @Test func withTheMergeThePointIsTheMidpoint() {\n"
  "        let rules = Presolve.Options.Rules.all.union([.duplicateColumns])\n"
  "        for (big, delta) in [(1e8, 1.0), (1e6, 1e-2)] {\n"
  "            let lp = PRE166FindingTests.twoColumns(big, delta)\n"
  "            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))\n"
  "            #expect(pre.outcome == .solved && pre.statistics.fired(.duplicateColumns) == 1, \"\\(pre.outcome)\")\n"
  "            guard pre.outcome == .solved else { continue }\n"
  "            let x = pre.expandPrimal([])\n"
  "            let violation = lp.maxViolation(at: x)\n"
  "            #expect(x == [big + delta / 2, 0] && violation.bounds == 0, \"\\(x), \\(violation)\")\n"
  "            #expect(Swift.abs(violation.rows - delta / 2) <= 1e-8, \"\\(violation)\")\n"
  "        }\n"
  "    }\n",
  "    /// With P8 named. As measured before the repair: \"solved\", the kept column at B + δ/2,\n"
  "    /// each row missed by δ/2 (0.5 and 0.005), no bound missed. Since the repair:\n"
  "    /// \"infeasible\", and the reason names the merged column and the two values. With a δ\n"
  "    /// within the tolerance (5e-8 at B = 1): \"solved\" at the first row's value, the second\n"
  "    /// row missed by δ.\n"
  "    @Test func withTheMergeTheRowsAreJudgedAtTheFirstRowsValue() {\n"
  "        let rules = Presolve.Options.Rules.all.union([.duplicateColumns])\n"
  "        for (big, delta) in [(1e8, 1.0), (1e6, 1e-2)] {\n"
  "            let lp = PRE166FindingTests.twoColumns(big, delta)\n"
  "            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))\n"
  "            guard case .infeasible(let reason) = pre.outcome else {\n"
  "                Issue.record(\"\\(big), \\(delta): \\(pre.outcome)\")\n"
  "                continue\n"
  "            }\n"
  "            #expect(reason.hasSuffix(\"has lower bound \\(big + delta) above upper bound \\(big)\"), \"\\(reason)\")\n"
  "        }\n"
  "        let lp = PRE166FindingTests.twoColumns(1, 5e-8)\n"
  "        let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))\n"
  "        #expect(pre.outcome == .solved && pre.statistics.fired(.duplicateColumns) == 1, \"\\(pre.outcome)\")\n"
  "        guard pre.outcome == .solved else { return }\n"
  "        let x = pre.expandPrimal([])\n"
  "        let violation = lp.maxViolation(at: x)\n"
  "        #expect(x == [1, 0] && violation.bounds == 0 && violation.rows == (1 + 5e-8) - 1, \"\\(x), \\(violation)\")\n"
  "    }\n"),
 ("    /// The same two rows on ONE column, `z = B` and `z = B + δ`: the presolve has answered\n"
  "    /// \"solved\" at the midpoint since v0.1, with any rule set, and the default tolerance\n"
  "    /// (`primalFeasibility`, 1e-7) reads a crossing of δ as rounding where\n"
  "    /// δ ≤ 1e-7·(1 + B + δ): up to 10 at B = 1e8. A crossing a hundred times as wide as the\n"
  "    /// two here is called infeasible. (What the engines answer on this model:\n"
  "    /// `PRE166SimplexFindingTests`, `PRE166InteriorPointFindingTests`.)\n"
  "    @Test func onOneColumnTheCrossingHasBeenAMidpointSinceV01() {\n",
  "    /// The same two rows on ONE column, `z = B` and `z = B + δ`. Until the repair the\n"
  "    /// presolve answered \"solved\" at the midpoint, as since v0.1, with any rule set: the\n"
  "    /// default tolerance (`primalFeasibility`, 1e-7) read a crossing of δ as rounding where\n"
  "    /// δ ≤ 1e-7·(1 + B + δ), up to 10 at B = 1e8. Since the repair: \"infeasible\" with any\n"
  "    /// rule set, for these two and for a crossing a hundred times as wide. (What the\n"
  "    /// engines answer on this model: `PRE166SimplexFindingTests`,\n"
  "    /// `PRE166InteriorPointFindingTests`.)\n"
  "    @Test func onOneColumnTheCrossingWasAMidpointUntilTheRepair() {\n"),
 ("                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))\n"
  "                #expect(pre.outcome == .solved, \"rules \\(rules.rawValue): \\(pre.outcome)\")\n"
  "                guard pre.outcome == .solved else { continue }\n"
  "                #expect(pre.expandPrimal([]) == [big + delta / 2], \"rules \\(rules.rawValue): \\(pre.expandPrimal([]))\")\n"
  "                var calledInfeasible = false\n",
  "                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))\n"
  "                var nowInfeasible = false\n"
  "                if case .infeasible = pre.outcome { nowInfeasible = true }\n"
  "                #expect(nowInfeasible, \"rules \\(rules.rawValue): \\(pre.outcome)\")\n"
  "                // What the rule was: within the relative tolerance.\n"
  "                #expect(delta <= 1e-7 * (1 + big + delta))\n"
  "                var calledInfeasible = false\n"),
])

edit("Tests/ZTronLPCoreTests/PresolveTests+EmptyRowCheck.swift", [
 ("    /// Without P5 the row ends as a singleton row of s: −s ≥ 10100000109 − 10000000104, so\n"
  "    /// s ≤ −100000005 against s ≥ −100000000. The bounds cross by 5, which is under\n"
  "    /// 1e-7·(1 + 1e8) = 10.0000001, so `normalizeBounds` makes them one value and the\n"
  "    /// presolve goes on: not infeasible.\n",
  "    /// Without P5 the row ends as a singleton row of s: −s ≥ 10100000109 − 10000000104, so\n"
  "    /// s ≤ −100000005 against s ≥ −100000000. The bounds would cross by 5, which is under\n"
  "    /// 1e-7·(1 + 1e8) = 10.0000001: until 2026-12-14 `normalizeBounds` made them one value\n"
  "    /// and the presolve went on, not infeasible (this test was then named\n"
  "    /// `demonstration_aRowThatEndsAsASingletonRowIsStillJudgedByTheRelativeRule`). Since then\n"
  "    /// the singleton row is judged with s at the end of its bounds, as the empty row it is\n"
  "    /// there (`singletonRows()`, `CrossedBoundsRuleTests`): missed by 5, refused, with the\n"
  "    /// wording of a column whose bounds cross.\n"),
 ("    @Test func demonstration_aRowThatEndsAsASingletonRowIsStillJudgedByTheRelativeRule() {\n",
  "    @Test func aRowThatEndsAsASingletonRowIsJudgedAsTheEmptyRowItBecomes() {\n"),
 ("        #expect(!withoutIsInfeasible, \"without P5: \\(without.outcome)\")\n",
  "        #expect(withoutIsInfeasible, \"without P5: \\(without.outcome)\")\n"
  "        if case .infeasible(let reason) = without.outcome {\n"
  "            #expect(reason.contains(\"has lower bound\") && reason.contains(\"above upper bound\"), \"\\(reason)\")\n"
  "        }\n"),
])

edit("Tests/ZTronLPSimplexTests/PRE166SimplexFindingTests.swift", [
 ("// Findings and notes met while step PRE-16.6 (rule P8 among the default rules) was rehearsed\n"
  "// in a scratch copy, 2026-12-14. The finding suite fails on purpose; the note suite is green\n"
  "// while the step is not applied, and is what the step turns red. Written by the session.\n",
  "// Findings and notes met while step PRE-16.6 (rule P8 among the default rules) was rehearsed\n"
  "// in a scratch copy, 2026-12-14, written by the session. The finding suite failed on\n"
  "// purpose until the repair of the same day (the owner's word: \"we make the same pick\" as\n"
  "// HiGHS; `ZTronLPCoreTests.CrossedBoundsRuleTests` has the rule) and is green since; the\n"
  "// note suite was green before the step and is what the step, applied without the repair,\n"
  "// would have turned red.\n"),
 ("/// `z = B` and `z = B + δ` on one column z ≥ 0 has no point. The presolve reads the two\n"
  "/// singleton rows as bounds that cross by rounding and fixes z at the midpoint (v0.1's rule,\n"
  "/// `PRE166NoteTests` of the core tests); the simplex answers \"optimal\" with a point that\n"
  "/// misses each row by δ/2. Older than group PRE-16 and independent of it; met because rule\n",
  "/// `z = B` and `z = B + δ` on one column z ≥ 0 has no point. As the finding was met, the\n"
  "/// presolve read the two singleton rows as bounds that cross by rounding and fixed z at the\n"
  "/// midpoint (v0.1's rule, `PRE166NoteTests` of the core tests); the simplex answered\n"
  "/// \"optimal\" with a point that missed each row by δ/2. Since the repair the presolve\n"
  "/// answers \"infeasible\". Older than group PRE-16 and independent of it; met because rule\n"),
])

edit("Tests/ZTronLPInteriorPointTests/PRE166InteriorPointFindingTests.swift", [
 ("// A finding met while step PRE-16.6 (rule P8 among the default rules) was rehearsed in a\n"
  "// scratch copy, 2026-12-14, as a test that fails on purpose. Written by the session.\n",
  "// A finding met while step PRE-16.6 (rule P8 among the default rules) was rehearsed in a\n"
  "// scratch copy, 2026-12-14, written by the session as a test that failed on purpose.\n"
  "// Repaired the same day on the owner's word (\"we make the same pick\" as HiGHS;\n"
  "// `ZTronLPCoreTests.CrossedBoundsRuleTests` has the rule): green since.\n"),
 ("/// `z = B` and `z = B + δ` on one column z ≥ 0 has no point; the presolve fixes z at the\n"
  "/// midpoint (v0.1's rule) and the interior point answers \"optimal\", with and without\n"
  "/// crossover. The same finding as `PRE166SimplexFindingTests`; older than group PRE-16.\n",
  "/// `z = B` and `z = B + δ` on one column z ≥ 0 has no point; as the finding was met, the\n"
  "/// presolve fixed z at the midpoint (v0.1's rule) and the interior point answered\n"
  "/// \"optimal\", with and without crossover. Since the repair the presolve answers\n"
  "/// \"infeasible\". The same finding as `PRE166SimplexFindingTests`; older than group PRE-16.\n"),
])
