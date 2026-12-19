# Repair of the critical finding of PRE-12's closing review — the author's report, as received (2026-12-13)

Author: the author of PRE-12.1 to 12.3 (Fable 5.2 at high effort), continued. By the
harness: 5.3 minutes, 11 tool uses, about 37,800 tokens for this round (292,874 for the
agent in all); its own count 4.3 minutes: inside the 8-minute budget. The brief is
`brief.md` beside this file, the kit's diff `kit/repair.diff`.

What the author reports is its own word. What the session ran itself is at the end.

---

Both target tests pass unchanged, and every suite the brief names is as it should be.

## What I built

All in `Sources/ZTronLPCore/Model/`; no engine file, `normalizeBounds`, `isImpliedFree` or
the tolerance was touched.

- `PresolveWorkspace.swift`: `var takesImpliedFree = true`, the internal switch.
- `PresolveRules+FreeColumnSingletons.swift`: `freeSingletonEntry` now reads
  `free || (takesImpliedFree && isImpliedFree(…))`.
- `PresolveRules+FreeColumnSingletons.swift`: `impliedFreePromisesHold()`.
  - It walks the steps in reverse, as the postsolve does, so a column that left before the
    P6 step stays in `rhs` and is not counted twice.
  - For each P6 step whose column has a finite bound, it takes the range of
    `(rhs − Σ a_ik·x_k) / a` over the final `xl`/`xu` of the columns the row had then
    (active ones and those removed since).
  - The comparison and τ (`impliedFreeTolerance(coefficient:)`) are those of
    `isImpliedFree`; an infinite or NaN side under a finite bound fails.
  - No statement beyond the Lean file was needed: it is
    `expanded_within_bounds_of_box_pos` / `_neg` with the final boxes.
- `PresolveRules+FreeColumnSingletons.swift`: `addingOutward`, the outward sum. It is exact
  where the product and the sum are exact (so integer data is judged as the original test
  judged it); otherwise it takes off the two exact remainders (product by a fused
  operation, sum by an error-free sum) and moves one double further.
- `Presolve.swift`: after the passes end without a halt, `run` asks the check. If it fails,
  a fresh workspace runs with the switch off and that run is the result: at most two runs.
  A stop in either run returns `nil`; a first run that halts "infeasible" is returned as
  is.
- Header comment of `PresolveRules+FreeColumnSingletons.swift`: one added paragraph on
  what the check is, why the collapse is the one place that breaks the box, and that the
  second run is the rule before PRE-12.3. No existing sentence was rewritten.

## Tests

Targets, files not edited: `ReviewPRE12GroupSimplexFindingTests` passes (was 4 issues);
`ImpliedFreeRowMateTests.aRowMateWhoseBoundsCrossInALaterPass` passes (was 8 issues);
`ImpliedFreeRowMateTests.aRowMateLeftOutsideItsBoundWithinTheTolerance` still passes.

Mine, in `Tests/ZTronLPCoreTests/PresolveTests.swift` under the MARK "PRE-12 repair", all
four passing:

| | Test | What it shows |
|---|---|---|
| a | `aCollapsedRowMateDoesNotLeaveAnImpliedFreeColumnOutsideItsBounds` | Both models through `Presolve.run` with the default options are "infeasible"; the later-pass one at eps 1e-7 and at 1.9e-7. |
| b | `thePromiseOfAnImpliedFreeColumnIsAskedOverTheFinalBounds` | After the passes, x0 is taken and the check is false on both models. On `x0 + x1 = 4` with x1 shrinking from [0, 4] to [1, 4] in the second pass, the check is true, the step is `[0, 0, 1, 1, 4]`, and through `Presolve.run` P6 fired once and column 0 is removed. |
| c | `aWithdrawnFirstRunLeavesTheRuleAsItWasBeforeImpliedFreeColumns` | On a feasible model (`x0 + r·x1 + x3 = r + 1`, x1 collapsing to 1 + eps/2, x0's final range [−0.05, 0.95]) the first run takes x0 and the check is false. The result of `Presolve.run` is not infeasible, has 0 P6 firings and keeps x0. A point of the reduced problem comes back with bound and row violation ≤ 5.1e-8, which is the eps/2 the collapse itself leaves on x1. |
| d | `noFirstRunOfThePlantedImpliedFamilyIsWithdrawn` | 0 of 300 first runs withdrawn (100 instances of `impliedInstance`, three rule sets: P6 alone, v0.1 + P6, defaults). Asserted as `runs == 300 && withdrawn == 0`. |

Suites to stay as they are: green `ZTronLPCoreTests.PresolveTests` with
`PresolveActivityTests` and `FixtureTests` (20 tests); red on purpose with unchanged
counts `PRE12FindingTests` 2, `ReviewPRE12GroupCoreFindingTests` 3,
`PresolveReviewFindingTests` 39, `SlackColumnsReviewFindingTests` 12.

## Decisions the brief did not take

- No guard in `isImpliedFree`. The end check answers model 1 by itself.
- No new public surface. `Presolve.steps` is private, so my tests read
  `statistics.fired(.freeColumnSingletons)` and `columnOrigin` for "no P6 step with a
  bounded column".
- A withdrawn first run leaves no trace. Its statistics are discarded and the caller
  cannot tell the presolve ran twice. I think a count in the statistics is owed, since the
  cost doubles; not built, as the brief says.
- A removed row-mate's box is its working bounds as they stand. For a column fixed at a
  bound by a forcing row, P4 or the empty-column rule, that box is wider than the one
  value it left with. The check is then stricter than necessary and can withdraw a healthy
  removal. Measured on the family: 0 of 300.
- A row-mate that P6 itself took later counts with its own bounds; that it can come back
  τ outside them is answered by its own step and not added up here.
- The duplicate helper. `PresolveTests` already had `isInfeasible(_:)`; my tests use it.

## Not checked

- I did not see the two targets red myself; I relied on `brief/red-before.log`.
- The kind-by-kind claim that a removed column's `xl`/`xu` contain its value is argued
  from the rules' text and the notes. No hand test builds a slack, a forced, a dominated
  or a later-P6 row-mate; only the fixed and collapsed cases and whatever the 300 family
  runs contain.
- Whether the first run of the model in (c) would have been wrong through an engine. Its
  point is built by hand, not solved.
- The interior point, branch and bound, the other engine suites and the whole
  `swift test`.
- `stop` arriving during the second run has no test.
- `Scripts/lint.sh` names none of the touched files.

---

## What the session ran itself

- **Before the repair** (`red-before.log`, `red-before-interior-point.log`): the
  reviewer's test red with 4 issues; the session's later-pass test red with 8 issues
  (both simplex methods, eps 1e-7 and 1.9e-7: "optimal", x0 = −0.05 and −0.095; without
  presolve "infeasible"); the session's interior-point test red with 6 issues (both
  crossovers, three models; run in the reviewer's scratch copy, which holds the code of
  the group without the repair); the within-tolerance attempt passes.
- **On the rule as it was before PRE-12.3** (the reviewer's mutant M0 in its scratch
  copy; `attempts-on-the-rule-before-the-group.log`): both attempts pass.
- **The diff read** before it was applied: the reverse walk of the steps, the sides of
  the range for either sign of the entry, the outward sum (a product's remainder by a
  fused operation, a sum's by the error-free sum), the two runs at most.
- **After the repair, in the checkout** (`apply.log.gz`): the three defect tests pass,
  their files unchanged (compared with the copies taken before); the author's four tests
  pass; `PresolveTests` with `PresolveActivityTests` pass, `FixtureTests` 20 pass;
  `PRE12FindingTests` 2 issues and `ReviewPRE12GroupCoreFindingTests` 3 issues, as before.
  The lint's output is unchanged.
- **Not run by the session:** a mutant of the repair (none was asked for; red to green
  stands for it); a test of `stop` in the second run; a removed row-mate of each kind.
- **Read, not tested:** bounds that are crossed are collapsed before a column leaves (at
  the start of the next pass by the fixed-column rule, or by the empty-column rule in the
  same pass, as measured on the reviewer's model), so the check reads no crossed box of a
  removed column. No test builds a column that leaves while its bounds are crossed.
