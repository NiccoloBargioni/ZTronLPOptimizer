# Review of STB-04.3 (the interior point, branch and bound and CP-SAT fill `violation`)

Reviewer: one Opus 5.5 · high agent, read-only (no `swift`, no writes), 2026-12-08, on the
snapshot `refs/steps/STB-04.3` against `refs/steps/STB-04.3.start-a488cdd07a43`. 210k tokens,
49 tool calls, 6.8 minutes (quoted to the owner beforehand as about 140k tokens and 4.5
minutes, from the review of STB-04.2: it cost half as much again).

Run by the session that built the step, at the owner's word (asked "Should I run the STB-04.3
review now?": "Yes, run it"). No other session was running it.

Saved by that session from the reviewer's final message (a sub-agent's write of its report is
refused by the harness). The text below the line is the reviewer's, unchanged. After it came
back, that session read the lines it cites for findings 2 to 6
(`InteriorPoint+StoppedCrossover.swift:17`, 161 characters; `README.md:264-266`;
`SparseCSC.swift:145`; `BranchAndBound.swift:304`; `NodeLPStrategy.swift:270-278` and `:313`;
`InteriorPoint.swift:330-334` and `:414`): they are as the report says. What the report marks
"unconfirmed" (the scaled input in the interior point and in branch and bound; the stopped
root) was not run. Nothing was fixed when this file was written: recorded as 6 findings, 0
fixed. Finding 2 shows a sentence of the row and of `NOTES.md` to be too wide (written by the
session that built the step): "`BranchAndBoundAnalysis.root` … has a point and no violation"
holds for the simplex engine only. Finding 6 is a slip of the step's own edit.

---

## Review of STB-04.3

The step does what the row asks. Each record that the interior point, branch and bound and CP-SAT build with a point now carries `Violation(of: x, on: P)`. It is measured at the same `x` the record returns, on the problem handed to `solve` (for the interior point, on `original = problem.relaxed()`, which has the same bounds and rows). `answer(forCrossover:)` clears `violation` together with the point. I found no defect in the logic of the step's lines.

I traced every place in `Sources/` that builds or changes a record:
- Interior point: 110, 120, 142, 171, 179, 278, 289, and the copies at 243–250 and 305–335.
- Branch and bound: every call of `finished` (264, 271, 278, 283, 285, 287, 304, 415).
- `NodeLPStrategy` (235, 315–323), CP-SAT (322), and the `Portfolio`, `Automatic`, `Conditioned` and `AnySolutionAnalysis` wrappers.

The wrappers only forward the field. No record anywhere has a violation and no point. The only answers with a point and no violation are the known ones, plus the cases under "Known items" below.

Points are always `n` long at the new call sites:
- Interior point: the point comes from `expandPrimal` on a presolve of `original`.
- CP-SAT: `variableCount == n` (`CPModel.swift:476`), and `CPSAT.violation(of:in:)` already reads the point before the step.
- Branch and bound, tree incumbents: `IncumbentRule.admits` checks `count == lp.n`. The one exception is in finding 4.

Every sentence the diff adds is true of the code. The red runs fail for the right reason: `violation → nil`, or the hand-built (0.25, 3e-9) kept. The counts match the row: 3 + 6 + 14 = 23.

### Findings

**1. Test gap: no test checks that an answer without a point has no violation, for any engine of this step.**
- **Where:** `after/BranchAndBound.swift:242`, `after/CPSAT.swift:325`, `after/InteriorPoint.swift:242–253` and `321–329`.
- **What is wrong:** In branch and bound and CP-SAT, one builder serves answers with and without a point. Only `primal.map` keeps the pointless answers (`.infeasible`, `.noSolution`, `.infeasibleOrUnbounded`, a root stopped before it finished) at `nil`. The only test of "no point, no violation" is the unit test of `answer(forCrossover:)`. The end-to-end test `aLimitInsideTheFinishingSimplexIsNeverAnsweredFeasible` does reach the interior point's `.noSolution` answers, but never reads `violation`.
- **Scenario (mutation):** at line 242, replace `primal.map { Violation(of: $0, on: problem) }` with `Violation(of: primal ?? [Double](repeating: 0, count: problem.n), on: problem)`. Do the same in CP-SAT at line 325. Every test of the step and of the four targets still passes.
- **Why nothing catches it:** every assertion of `ViolationRecordTests` is on an answer that has a point. This is the same gap as finding 3 of the STB-04.2 review, now in three more engines.
- **What would settle it:** a test that asserts `violation == nil` on:
  - branch and bound `.infeasible` (for example, `presolveInfeasible`);
  - a branch-and-bound or CP-SAT `.noSolution` (time limit 0);
  - the interior point's `.noSolution` from a stopped crossover, end to end.

**2. Known item, reaches further than stated: `BranchAndBoundAnalysis.root`.**
- **Where:** `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift:313` and `274–277`; `after/BranchAndBound.swift:224`, `263`.
- **What is wrong:** The row and notes describe `root` as "a point and no violation". That is true for `BranchAndBound<Simplex>`. With `BranchAndBound<InteriorPoint>`, when the interior point solves the root, `root` is the interior point's own analysis of `w.lp`. That analysis now carries a violation:
  - this step fills it for the `case .solved` records and the interior record;
  - STB-04.2 already filled it for a crossover that ended optimal.

  It is measured on `lp`, the copy whose bounds the bound-only presolve tightened. The row chose not to measure branch and bound's own record on that copy. So one analysis holds `base.violation` measured on `problem` and `root.violation` measured on `lp`. Measured on `lp`, a singleton row that became a bound counts in `bounds` as well as in `rows`.
- **Unconfirmed:** the stopped-root path (line 263) makes `root` from `engine.solve(lp, …)`. If that ever returns a point, its violation is also measured on `lp`. I believe it returns at once without a point.
- **Scenario:** `BranchAndBound(engine: InteriorPoint()).solve(small)`. `root.violation` is non-nil (measured on `lp`); with the default engine it is `nil`.
- **Why nothing catches it:** `demonstration_theRootAnalysisOfBranchAndBoundHasAPointAndNoViolation` runs only the simplex engine.
- **What would settle it:** a second demonstration with the interior-point engine, and the owner's decision on what `root.violation` should measure.

**3. Test reach: `theInteriorPointsOwnRecordsCarryTheirViolation` covers three builders, and one branch the task names is reached by no test.**
- **Where:** `after/ViolationRecordTests.swift:79–110`; `after/InteriorPoint.swift:167–183`, `276–282`, `330–334`.
- **What is wrong:** the seven solves reach these lines:

  | Model | Settings | Lines that build the answer |
  |---|---|---|
  | `bounded` | `.lite` and `.none` | 178–183 |
  | `alone` | `.lite` and `.none` | 170–174 |
  | `beside` | `.lite` and `.none` | 170–174 (the same line as `alone`) |
  | `rows` | `.none` | 276–282 |

  `case .solved` returns before `crossover` is read anywhere, so the `[.lite, .none]` loop repeats each solve on the same path. The row's "with and without crossover" adds nothing.

  The branch that keeps the interior solution after a crossover that did not end optimal (330–334, "returning the interior solution") is reached by no test of the step. It is safe only because it reuses `interior` from line 293, which `InteriorPoint(crossover: .none)` covers.
- **Scenario (mutation):** add `base.violation = nil` in the `else` branch at line 330. No test fails.
- **Why nothing catches it:** none of the step's tests makes a `.lite` crossover end non-optimal while the interior point is clean.
- **What would settle it:** a case where crossover-lite ends with a limit and the interior solution is returned, with its violation asserted.

**4. Defect in the step's code (low; only if a user engine breaks the contract): a new trap on branch and bound's pure-LP path.**
- **Where:** `after/BranchAndBound.swift:242`, reached from `304`; `CompiledLP.maxViolation` (`CompiledLP.swift:190–195`); `SparseCSC.multiply` (`SparseCSC.swift:145`, `precondition(x.count == Int(cols))`).
- **What is wrong:** before the step, the pure-LP path passed `rootX` into the record without reading it. Now `maxViolation` reads it:
  - a point shorter than `n` traps on the index;
  - a longer one (for example `n + m` with logicals) fails the precondition in `multiply`.

  The tree path is guarded by `IncumbentRule.admits` (`count == lp.n`); this path is not. `NodeLPStrategy` is public and documents `n` structural values (`NodeLPStrategy.swift:9–10`), so this takes a user engine that breaks the contract.
- **Scenario:** a user `NodeLPStrategy` whose `solveRoot` returns `.optimal(x:)` with `n + m` entries, solving a model with no integer columns. Before the step: a record with a malformed point. After: a crash.
- **Why nothing catches it:** no test has a malformed engine.
- **What would settle it:** the owner deciding whether a contract violation by a user engine may crash, or should be refused, as `IncumbentRule` refuses it on the tree path.

**5. Stale sentence (from before this step, still open after it).**
- **Where:** `README.md:264–266`.
- **What is wrong:** `SolutionAnalysis` lists eight fields, `SolveRecord` is "those eight fields that every engine fills", and `AnalysisDecorator` "forwards the eight fields". `violation` (the ninth, added by STB-04.1) is not listed. After this step every engine fills it, with the known exceptions.
- **Why nothing catches it:** no check covers the README.
- **What would settle it:** naming `violation` in those rows, or recording it as owed to a documentation step.

**6. Process / style: an unwrapped doc line.**
- **Where:** `after/InteriorPoint+StoppedCrossover.swift:17`.
- **What is wrong:** the inserted text left a 161-character line inside a doc block wrapped at about 100. The repository has no lint configuration, so nothing flags it.

**Other categories:** none.
- `answer(forCrossover:)`: the doc comment is true. Nothing that describes the removed point is left: objective, primal, duals, reduced costs and violation are all cleared, and `bound` is the simplex's dual bound, which `solve` replaces anyway.
- `Violation.init(of:on:)`: `package` reaches the three engine modules, and its doc sentence is true.
- The headers of `Analysis.swift`, `Violation.swift` and `ViolationTests.swift` are not made false by the step.
- `row.txt` and `notes-stb04-3.txt` claim nothing false that I could check. The point (3.0000000002927165, 3.25e-9) is unverifiable. "All pass" leaves out the 8 known issues in `ZTronLPInteriorPointTests` and the 28 in `ZTronLPBranchAndBoundTests`; the notes do mention them.

### Known items, as they carry over (not counted as findings)

- **(0, 0) values:** this also hides a swap of `bounds` and `rows` inside `Violation.init(of:on:)`, which no test would see.
- **Scaled input:** by reading only, not run, so unconfirmed. It reaches further than "presolve off":
  - **Interior point:** whenever presolve removes nothing (presolve off, or nothing to remove). `PresolveWorkspace.swift:704–707` keeps `lp.scaling`, `Scaler.apply` composes the factors (`Scaling.swift:171`), and `IPMWorker.swift:885` unscales by the composed factors. So `x` is in the space before the input's scaling, but it is measured on `original`.
  - **Branch and bound:** always. The bound-only presolve keeps the scaling, `makeEngine` does not rescale a scaled input (`Simplex.swift:123`), and the engine unscales (`SimplexEngine.swift:799`).
  - **CP-SAT:** consistent; it measures in its own space.
- **Incremental warm start:** does not carry over. The interior point and branch and bound never read `context.warmStart`, and the node engine sets `.none` (`NodeLPStrategy.swift:273`). CP-SAT uses a `.primalPoint` only as hints and measures on `problem`.
- **"`nil` without a primal solution" is ambiguous:** it carries over. Under the reading "a status that has a solution", these answers would hold `nil` but carry a value:
  - branch and bound's `.numericalFailure` with an incumbent (`BranchAndBound.swift:405–416`);
  - the interior point's `.unbounded` records (171, 278).
- **A point with `.infeasible` and no violation:** reaches the interior point's public answers. When crossover ends `.infeasible` (lines 242 and 321), the answer keeps the simplex's point with no violation. `runCrossover` calls `postsolved` without the switch (line 414), and `InteriorPoint` has no switch of its own, so `.measured` cannot be reached for it. Branch and bound and CP-SAT never return a point with `.infeasible`.
- **`absoluteViolation` duplicate, no warnings-as-errors build or lint, the warning of §4.3:** as stated.

Number of findings: 6.
