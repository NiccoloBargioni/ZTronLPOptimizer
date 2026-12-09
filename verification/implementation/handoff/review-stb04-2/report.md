# Review of STB-04.2 (the simplex fills `violation`; the switch `InfeasiblePointViolation`)

Reviewer: one Opus 5.5 · high agent, read-only (no `swift`, no writes), 2026-12-08, on the
snapshot `refs/steps/STB-04.2` against `refs/steps/STB-04.2.start-733955222f52` (both passes of
the step: the row as written, then the switch). 144k tokens, 23 tool calls, 4.3 minutes.

Run by the session that was asked for STB-04.3, at the owner's word: the journal refused to
start STB-04.3 while this review was owed, no other session was running it, and asked "Should I
run the STB-04.2 review first, then build STB-04.3?" the owner chose "Review 04.2, then build".

Saved by that session from the reviewer's final message (a sub-agent's write of its report is
refused by the harness). The text below the line is the reviewer's, unchanged. After it came
back, that session read the lines it cites for findings 1, 2, 7 and 9 (`Simplex.swift:44-49`,
`:184-189`, `:714-744`; `ScaledInputTests.swift:47-55`): they are as the report says. The
scenarios the report marks "unconfirmed" were not run. Nothing was fixed when this file was
written: recorded as 9 findings, 0 fixed.

---

STB-04.2 review (read-only)

**Verdict.** Yes, the change does what the row asks. Within `Simplex.solve`, every record that has a point now carries `original.maxViolation(at:)` of that point: `postsolved` (Simplex.swift:743, after the block at :714–736 that can replace the point) and the two records of `case .solved` (:236, :248). Records without a point carry none, except the documented `.infeasible`/`.omitted` case. The switch is stored (:87), forwarded only at :327 and read only at :744. Its default `.omitted` matches what was built before the switch. Nothing rebuilds a `Simplex` field by field: no `with…` helpers, `Simplex` is not `Hashable`, and `engineName` shows only the method. So nothing else needs to forward the switch. I found no defect of logic in the step's lines. What I found is in the tests, in the wording, and one result that is wrong on a scaled input because of an earlier finding.

1. **Design question / inherited defect: the violation of a scaled input with presolve off mixes two spaces**
   - **Where:** after/Simplex.swift:184, :743 (`absoluteViolation(of: primal, on: original)`); Tests/ZTronLPSimplexTests/ScaledInputTests.swift:47–55.
   - **What is wrong:** When the problem arrives scaled and presolve is off, `original` keeps its factors. The point comes back in the space before the first scaling, so `maxViolation` measures a point of one space against the bounds and rows of another. The objective read on the same pair is already a known finding (192.9375 where the optimum is 36). The new `violation` field now carries a second number of mixed spaces, beside an answer that says "optimal".
   - **Scenario:** `Simplex(method, presolve: false).solve(Scaler.scale(ScaledInputTests.plain(), mode: .geometricEquilibration))`. Unconfirmed: whether the value is non-zero, and how large (not run).
   - **Why nothing catches it:** No test reads `violation` on a scaled input. The `withKnownIssue` test checks only the objective.
   - **What would settle it:** One assertion on `analysis.violation` in `findingAScaledInputWithoutPresolve…`, under the same known issue, or a note in the row and in §13.17 that the violation inherits that finding.

2. **Test gap: "measured last" is seen by no test**
   - **Where:** after/Simplex.swift:720–730 and :743–744.
   - **What is wrong:** The row and the notes say the point is measured after the block that can replace it. Only the withdrawn path depends on that order: there `hasPrimalPoint` is false (a numerical failure), so `primal` is `nil` until line :726 sets it.
   - **Scenario (mutation):** Move :743–744 above :714. The withdrawn-claim answer becomes `.unbounded` with a point and `violation == nil`. Two existing tests exercise exactly this path without reading `violation`: `UnboundedClaimTests.aWithdrawnClaimLeavesPresolvesOwnProof` (direct `postsolved` at :1182, and the whole solve of `thinWithAnEmptyImprovingColumn` with presolve on, at :1205–1209). Neither would fail, and nothing in `SimplexViolationTests` reaches the path.
   - **What would settle it:** One `#expect(analysis.violation == maxViolation of analysis.primal)` on that answer.

3. **Test gap: "a record without a point holds none" is not tested**
   - **Where:** after/Simplex.swift:743 (`primal.map`), :198, :266; the test file's header, lines 6–9.
   - **What is wrong:** The header claims it, but every test in the suite looks only at answers that have a point. Pointless records are the crossed bound, a stop during set-up, a numerical failure, and an uncertified infeasibility turned into a failure. None of them has its `violation` checked.
   - **Scenario (mutation):** `var violation = primal.map {…} ?? Violation(bounds: 0, rows: 0)`, or a `violation:` added at :198. Every numerical failure, and the crossed bound, then carries a violation with no point. No test fails.
   - **What would settle it:** An assertion of `violation == nil` on one numerical failure through `postsolved` and on the crossed-bound answer (e.g. in `SimplexCrossedBoundsTests`).

4. **Test gap: the `case .solved` records are checked only at points whose violation is (0, 0)**
   - **Where:** after/Simplex.swift:236, :248; after/SimplexViolationTests.swift `aModelPresolveSolvesCarriesItsViolation`.
   - **What is wrong:** The three models are solved exactly by presolve: (1, 2) on its bounds, and z in no row. The measured value is (0, 0), so the test tells "measured" apart from "nil" but not from a constant.
   - **Scenario (mutation):** Replace `Self.absoluteViolation(of: x, on: original)` at :236 and :248 with `Violation(bounds: 0, rows: 0)`. All tests still pass. The same holds for the postsolved unbounded vertex and most likely the optimal constructed suite. Only the `.measured` infeasible test (> 0.5) pins a non-zero value, and that is `postsolved`'s path. The `share2b` stop may pin one too; I could not confirm it is non-zero.
   - **What would settle it:** A presolve-solved model whose expanded point misses a row or bound by a measurable amount, or the reviewer's acceptance that this mutation stays uncaught.

5. **Test gap / overstated sentence: "the switch reaches answers of `.infeasible` only"**
   - **Where:** spec §13.17 item 15 ("The switch reaches answers of `.infeasible` only (`theSwitchDefaultsToTheRowAndLeavesTheOtherAnswersAlone`)"); after/SimplexViolationTests.swift `theSwitchDefaults…`.
   - **What is wrong:** The test checks optima, a postsolved unbounded answer and a presolve-solved optimum under both settings. It does not check stops (`.noSolution`/`.feasible(stoppedBy:)` with a point), the withdrawn-claim `.unbounded`, or the presolve-solved `.unbounded`. The code is right (:744 matches `.infeasible` only), but the test does not show what the sentence cites it for.
   - **Scenario (mutation):** `if infeasiblePointViolation == .measured, status.stopReason != nil { violation = nil }` passes every test.
   - **What would settle it:** Add the `share2b` iteration-limit stop to the control loop, or cite the test for the three kinds it covers.

6. **False or inconsistent sentence: the protocol's "`nil` without a primal solution"**
   - **Where:** spec §13.17 item 15 ("the row's test and the protocol's sentence '`nil` without a primal solution' would then change"); Sources/ZTronLPCore/Solve/Analysis.swift:36–38.
   - **What is wrong:** The item says this sentence would only have to change under `.measured`. Under the default build, unbounded answers and stopped iterates already carry a violation, and neither is a "solution" (`status.hasSolution` is false for them; the objective is withheld at :699–701).
     - If "primal solution" means the `primal` field, `.measured` does not contradict the sentence.
     - If it means a solution status, the default already does.
   - Either way the item's claim is wrong. With `.measured` now built, the sentence is ambiguous on either setting.
   - **Why nothing catches it:** It is prose.
   - **What would settle it:** Decide which reading the protocol means and correct either the item or the protocol doc.

7. **Overstated sentence: the enum's doc comment**
   - **Where:** after/Simplex.swift:47–48 ("With such an answer the simplex returns the point its run ended on. No claim is made about it, and it exceeds a bound of the model, which has no feasible point.").
   - **What is wrong, two parts:**
     - The crossed-bound `.infeasible` answer (:195–200) returns no point. The notes say so; the doc comment does not.
     - "Which has no feasible point" is stronger than what is checked. By its own doc (FarkasCertificate.swift:69–71), `farkasCheck` can certify with skipped columns, in which case it proves only `Σ_D |z_j|·|x_j| ≥ value − noise`, not that no feasible point exists. A rayless `.infeasible` is not checked in `postsolved` at all (:684).
   - **Scenario:** Unconfirmed. I built no model where an `.infeasible` answer's point violates nothing, nor checked whether such a model can arise.
   - **What would settle it:** Reword the comment to "a certified infeasibility", or a test that finds such a case.

8. **Process: the red runs show less than the row's account implies**
   - **Where:** row.txt ("Red before the step: 10 expectations …; a `#require` ends a test at its first failure, so the infeasible part first ran on the step"); stb04.2-red.txt lines 28 and 58; stb04.2-switch-red.txt.
   - **What is wrong:** Because each failing test stops at its first `#require`, these parts were never seen red, beyond the infeasible part the row names:
     - in `aModelPresolveSolvesCarriesItsViolation`, `alone` and `beside`, i.e. the record at :236 (`.solved` unbounded);
     - in `simplexAnswersCarryTheirViolation`, 9 of the 10 instances;
     - in the switch's red run, the `presolve: false` case of `onRequest…`.
   - Reading the code, each would fail on the mutation it names, so this is about evidence, not correctness.
   - The statement that the infeasible part "failed until the exception was built" has no recorded run in the folder.
   - **What would settle it:** Say so in the row, or keep that intermediate run.

9. **Design question: which problem "as given" means under `.incremental` warm start**
   - **Where:** after/Simplex.swift:184–189 (`original = problem.relaxed().applying(changes)`); Violation.swift:12–13 and Analysis.swift:36–37 ("the problem as it was given to `solve`").
   - **What is wrong:** With `context.warmStart = .incremental(parent, changes)`, the violation is measured on the problem with the bound changes applied, not on the problem handed to `solve`. The comment at :183 treats the changes as part of the problem, which is defensible, but the two doc sentences say otherwise.
   - **Scenario:** x ≤ 10 tightened to x ≤ 2 by an incremental change, and an iterate with x = 3. The record says bounds 1; measured on the problem given to `solve` it would say 0.
   - **Why nothing catches it:** `WarmStartTests:80` and `SimplexCrossedBoundsTests:59` take this path but do not read `violation`.
   - **What would settle it:** A decision on which problem is meant, then the doc wording or a test.

**Categories with nothing found:**
- Defects in the step's own logic: none. The switch default, forwarding and storage are correct, there is no missed record-building path inside `Simplex.solve`, and `postsolved` always gets a point of length `original.n`.
- Wrong statements in the known list: none.
- Wrong file or line references in the notes: none (`InteriorPoint.swift:411`, `NodeLPStrategy.swift:260`, `Tableau.swift:123`). The `ZTronLPSimplexTests` counts (200 and 202 tests, 13 issues all in `CheckedDualBoundFindingTests`) and the 77 passing `ZTronLPInteriorPointTests` match the recorded runs.

Number of findings: 9.
