# Review of step CUT-19.1 (`IntegerEnumeration.mixedOptimum`)

The row's review: one Opus 5.5 · high agent, read-only, on frozen copies of `refs/steps/CUT-19.1`
(`brief.md` and `step.diff` beside this file). 2026-12-18; 107,227 tokens, 13 tool calls,
3.7 minutes. The agent returned its report as its final message; the session saved it here,
unchanged below. The session's grading of each finding, and what was done, follows it.

## The reviewer's report

Review of CUT-19.1 (`IntegerEnumeration.mixedOptimum` and its tests). I read the frozen copies under /private/tmp/claude-501/s/102467468737/scratchpad/review/19.1/ and the CompiledLP, SolveStatus, SolutionAnalysis, Gap and Scaling sources in the checkout. Nothing was written to the project and no Swift was built or run. The only scratch work was one `python3 -I` check.

Overall: I found nothing critical or high. There is one medium design risk and several low items, mostly gaps that let a mutant pass the tests.

FINDINGS

1. MEDIUM: `nil` cannot be told apart, and the next step will need it to be. Enumeration.swift, `mixedOptimum`, Returns doc and the `default: return nil` branch.
   - The specification (§6.10, last paragraph) makes this function the validity test for MIR cuts. A caller that minimizes a cut's activity and reads `nil` as "no point, so the cut is vacuously valid" will accept an invalid cut whenever `nil` is really a refusal. Refusals include: an LP answered unbounded or `.infeasibleOrUnbounded`, a solver stop, a numerical failure, or a box over `limit`.
   - Smallest input, which is the Lean file's own O2 example: one assignment, t continuous in (−∞, ∞), cut `t ≥ 0`, minimize t. The LP is unbounded, so the function returns `nil`. If the caller reads that as "valid", the cut that cuts off t = −1 passes.
   - The pure-integer side has `feasiblePoints` to separate the two cases. The mixed side has no counterpart: no status, no separate "listed but empty" answer.
   - Today nothing calls the function. In the row test, `nil` is checked against `search.status == .infeasible`, which guards the test itself.
   - Suggestion: return something that separates "refused" from "every assignment infeasible", or require CUT-19.2's `worstCutViolation` to do so. Established by reading.

2. LOW: the tolerance rule is untested and, at large magnitudes, wider than the docs say. Lines of `integerBox` with `(xl − 1e-9).rounded(.up)` and `(xu + 1e-9).rounded(.down)`. Same rule as the older `box(of:)`.
   - (a) Every test uses integral bounds. Mutant that passes: `let low = Int(lp.xl[j].rounded(.up))` and `let high = Int(lp.xu[j].rounded(.down))`, i.e. the tolerance dropped. No test has a bound like xu = 2.9999999995.
   - (b) For |bound| in [2^23, 2^24), one ulp is 1.86e-9. The subtraction rounds back down, so an integer 1.86e-9 outside the bound is listed. This contradicts "the integers of [xl − 1e-9, xu + 1e-9]" and "moves that bound by as much".
   - Python, with xl = nextafter(2^23, +inf):
     - xl − 2^23 = 1.862645e-09, which is more than the 1e-9 tolerance;
     - ceil(xl − 1e-9) = 8388608 = 2^23, so 2^23 is listed.
     - For xl = nextafter(2^22, +inf) the result is correct (9.3e-10 is inside the tolerance).
   - Effect: the LP of that assignment fixes the column 1.86e-9 outside the model's bound. This can only make the oracle stricter, giving false alarms, never a false "valid".

3. LOW: the odometer order and the tie rule are not tested with more than one integer column (claims 2 and 4).
   - Mutant that passes every test, so the first column turns fastest: in `advance`, replace the body with `var p = 0; while p < digit.count && digit[p] == count[p] - 1 { digit[p] = 0; p += 1 }; if p < digit.count { digit[p] += 1 }`.
   - Why it passes: `aTieGoesToTheFirstAssignment` and the hand-built order check (`asked == ...`) use one integer column only. The row test and the pure-integer test compare objectives only.
   - The documented "last one turning fastest" and "first listed wins a tie" are therefore unchecked on multi-column boxes.

4. LOW: the edge guards in claim 3 have no test. Each of these mutants passes:
   - remove `guard objective.isFinite else { return nil }`. A NaN first candidate would then become `best` and never be replaced, since every comparison with NaN is false, so NaN is returned. No test has a non-finite objective.
   - change `guard let point = analysis.primal, point.count == lp.n else { return nil }` to skip the assignment instead, or drop `point.count == lp.n`. Simplex always returns a full point on `.optimal`.
   - use `analysis.objectiveValue!` instead of `lp.objective(at: point)`. This is most likely caught only by the exact `oracle.objective == lp.objective(at: oracle.point)` check in the row test, if the solver's own figure differs in the last bit on some model. Not guaranteed.
   - add `case .noSolution, .numericalFailure: break` (skip instead of refuse). Only the unbounded case is tested.
   - A test closure that returns a stub `SolutionAnalysis` would close all four. The closure parameter makes such a stub easy.

5. LOW: the bound guards and the overflow guard are untested.
   - Removing `abs(...) <= largestExactInteger` lets `Int(1e300...)` trap, which is a crash. Replacing `multipliedReportingOverflow` with `*=` traps on overflow.
   - No test uses a huge finite integer bound (e.g. xu = 1e300) or an overflowing box. Both behave correctly as written; neither has a red test.

6. LOW (docs):
   - (a) The proof citation covers only minimization. The doc says "Given that, the best of the assignments' optima is the optimum of the model (O3_optimum ...)" for both senses, but O3_optimum is stated for a minimum only (g zs ws ≤ m). Maximization follows by negation, but nothing proves it. O3 also takes Z to be the model's assignments; the code lists the tolerance-widened box (see 2), which is a superset.
   - (b) The Returns paragraph lists the `nil` causes but leaves out "an optimal answer without a point or with a non-finite objective". The bullet above it does cover that case.
   - (c) Returns calls a finite bound beyond 2⁵³, and a NaN bound, "unbounded"; the bullet list and `integerBox` say it correctly.
   - (d) "It is a refusal in every case but the last": an integer column with no integer value (crossed bounds, or e.g. [0.3, 0.7]) gives `nil` truthfully, and it falls under "no assignment is feasible" only loosely. Wording only.

7. LOW (row test): `if let objective = search.objectiveValue { ... }` quietly skips the 1e-7 comparison when the search says `.optimal` with no objective; it would be better as an assertion. Also, the oracle and the search share Simplex as their LP solver, so a wrong judgement they share is invisible to this test. That is inherent, but worth a sentence in the comment.

CHECKED AND FOUND SOUND

- Claim 6: the diff adds only the header paragraph and the new MARK section. `box`, `boxSize`, `isFeasible`, `feasiblePoints` and `optimum` are byte-identical.
- The list:
  - `integerBox` iterates j in 0..<n over `integerMask()`, so the columns come in ascending order. An index listed twice in `integerColumns` is listed once, and an unsorted list is handled.
  - No integer column gives size 1, an empty digit array, and `advance` as a no-op: exactly one LP, the model (tested).
  - A count of 1 resets correctly.
  - `advance` with `for _ in 0..<size` visits each of the size assignments exactly once, with no repeats. Every value is `Double(lower + digit)` and exact, since |value| ≤ 2^53.
  - Crossed bounds or an empty interval gives size 0, no LP, and `nil` (tested).
  - `size <= limit` lists a product equal to `limit` (tested at limits 3 and 4).
  - Overflow gives `nil`; the early `count.contains(0)` return is equivalent either way.
  - NaN bounds fail `isFinite`.
- One LP per assignment: `relaxation.withColumnBounds` touches only integer positions, leaves continuous bounds alone, and has no integer columns. This is tested by the `asked` record and `!assignment.hasIntegerColumns`.
- Statuses: only `.optimal` with a full, finite-objective point becomes a candidate. `.infeasible` is skipped. `.unbounded`, `.infeasibleOrUnbounded`, `.feasible(stoppedBy:)`, `.noSolution` and `.numericalFailure` all return `nil` at once.
  - An unbounded first assignment returns `nil` after one call (tested).
  - With every integer column bounded, an assignment whose LP is unbounded really does make the mixed model unbounded, given a truthful solver. So `nil` there is correct ("no optimum"), and it matches O2_needs_attains, which shows that Attains is required.
  - An infeasible answer can hide an optimum only through the solver's own tolerance, which the doc states.
- Objective: `lp.objective(at:)` is `reportedObjective(c·x + c0)` and gives the model's sense with its constant for both senses. Checked by hand against `withObjective` (maximize x + t + 10 gives 12.5, tested). Comparisons are strict, so the first listed wins a tie in both senses (tested on one column).
- Claim 5: `rethrows` is right. The closure is the only thing that throws, the error leaves at once (tested, `calls == 2`), and a `try?` mutant is caught.
- Swift 6 concurrency: the closure is non-Sendable and non-escaping, and it is called within the same nonisolated async function. The tests call from nonisolated async test methods, so no isolation boundary is crossed; capturing the local `var calls` / `asked` and reading it afterwards is fine. `SolutionAnalysis: Sendable`. One caveat for the future: an actor-isolated caller (e.g. a `@MainActor` suite) that passes a closure capturing actor state would get a region-isolation error at compile time. That is a compile error, not a runtime defect.
- Row test:
  - The comment is accurate. The default `Gap` is max(1e-6, 1e-4·max(1, |incumbent|)), so 1e-7 agreement is measured, not promised. I cannot confirm the measurement itself.
  - "First feasible instead of best" is caught for certain by the hand model (1 instead of 2.5).
  - Ignoring the sense is caught both ways (always "<" gives 1 on the maximize model; always ">" gives 2 on the minimize model).
  - Skipping the last assignment is caught by `asked` having 4 entries and by `calls == 4`.
  - "Last wins a tie" is caught by the tie test.
  - With models / 6 infeasible models (k = 5, 11, ...), Σx ≥ Σxu + 1 really is infeasible, by 1.
- The point-integrality assertion is safe because Simplex scaling uses powers of two (Scaling.swift line 6), so a fixed column unscales exactly.
- The cited Lean file exists at verification/lean/MIRSubstitution.lean and is identical to the scratch copy. I read the statements of O1, O2 and O3.

NOT CHECKED

- I did not build or run anything. Whether the 30 release and 10 debug models really agree to 1e-7, and whether `withNothing == models / 6` holds, I took on trust as the measurement.
- The Simplex statuses on the unbounded and infeasible test LPs (I reasoned that either unbounded answer gives `nil`).
- `InstanceGenerator.randomMILP` beyond its signature (that it makes pure-integer models that are always feasible).
- The rest of the Lean file (labels B, V, C, I, S) and anything outside this step.
- Behaviour on a scaled working copy (`scaling != nil`), which `withColumnBounds` and `relaxed()` carry over.

## The session's grading, and what was done (2026-12-18)

Nothing critical or high, by the reviewer and by me; no fix cycle, and no code line changed.

| # | Reviewer | Session | State | What |
|---|---|---|---|---|
| 1 | medium | medium | **open** | `nil` is one answer for a model without a point and for every refusal. The row asks for `nil` in the refusals and its test for "both find nothing", so the repair is a change of what the function returns: the owner's. Failing test `MIRCutReviewFindingTests.theMixedOptimumTellsARefusalFromAModelWithoutAPoint`. |
| 2 (a) | low | low, a gap | settled | `anIntegerWithinTheToleranceOfABoundIsListed`. |
| 2 (b) | low | low | **open** | From 2²³ on the list takes an integer up to 1.86e-9 outside a bound; the doc says 1e-9. On the strict side (one assignment more). The older `box(of:)` has the same rule. Failing test `theToleranceOfAnIntegerBoundIsTheStatedOneAtEveryMagnitude`. |
| 3 | low | low, a gap | settled | `theLastIntegerColumnTurnsFastest` (order and tie with two integer columns). |
| 4 | low | low, gaps | settled | `onlyAnOptimalAnswerWithItsPointIsAnOptimum`, with a stub in place of the solver (`SolveRecord`). |
| 5 | low | low, gaps | settled | `aBoxThatCannotBeCountedIsRefused`. |
| 6 | low | low, sentences | settled | (a) to (d) corrected in the doc comment of `mixedOptimum`. |
| 7 | low | low | settled | The row's test expects an objective of an optimal answer; a sentence on the shared simplex. |

Recorded in the journal as 7 findings, 5 fixed (finding 2 counts as open).

**The gaps, measured.** `redgreen-cut19/cut19.1-mutants.txt` (table `cut19.1-mutants.json`, runner
`mutants.py`, in a scratch copy at the state of the step): 10 changes to `Enumeration.swift`, the
reviewer's and two of mine (a longer point accepted; a stopped solve with a feasible point taken
for an optimum). With each one the 6 tests of the step pass and a new test fails; for the two of
finding 5 the test process traps instead, in the new test (the older tests have no bound that
large).

**After the review.** `redgreen-cut19/cut19.1-after-review.log`: `MIRCutTests` 10 of 10;
`MIRCutReviewFindingTests` 2 tests failing on purpose, 2 issues.
