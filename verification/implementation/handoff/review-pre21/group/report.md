# Review of group PRE-21 (steps 21.1 to 21.6 and the repair of 2026-12-20)

Reviewer: Opus 5.5 · high, the row's reviewer, in its own copy
(`/private/tmp/claude-501/s/153787583949/scratchpad/pre21/review`, cleared with the
scratchpad). 2026-12-20, 14:56 to 15:11; 222,593 tokens, 15.4 minutes, 79 tool calls. Debug
builds only. The reviewer repaired nothing. Its final message is below, as the session
received it (a sub-agent cannot write this file); what the session did with it follows at the
end. Brief: `brief.md`. Files: `findings/`, `gaps/`, `confirmations/`, `scripts/`,
`highs-review/`, `logs/`, `repair.diff`, `step6.diff`.

**Counts by severity: critical 0 · high 1 · medium 1 · low 1** (the low one has no test).

## Finding 1 (high): with a fixed column in the row, the default search gives up where it should answer optimal

- **Where:** `PresolveWorkspace.boundTightening()` with `normalizeBounds`
  (`PresolveRules+MILP.swift`), and repair (b).
- **Why repair (b) does not catch it:** in mode `.boundsOnly` a fixed column is never
  substituted out. So `rowCount` stays 2, and the pass does not leave the row to the
  singleton-row rule. `singletonRows()` uses the same test (`rowCount[i] == 1` over active
  columns), and `rowCount` does not change in this mode. So (b) is exactly right for rows of
  one stored entry, and misses rows where all other columns are fixed.
- **Model:** `1000·z + f ≥ 1001.000001`, f in [1, 1], z in [0, 1] with cost 1; w ≥ 0 with
  `z + w ≥ 0`; integer i in [0, 3] with `i + w ≥ 1.5`. The first `within` case of
  `RowAgainstABoundEngineTests` with f added.
- **Measured:** M1 gives z ≥ 1.000000001 against z ≤ 1, a crossing of 1e-9.
  `normalizeBounds` fixes z at the midpoint 1.0000000005. At the midpoint the row is missed
  by 5e-7. The incumbent rule allows 1e-7·min(1, 1000) + 2.22e-12·1001 ≈ 1.00002e-7, so it
  refuses the point. With M1, both `Simplex(.primal)` and `Simplex(.dual)` nodes end in
  `.numericalFailure("a node LP solution is integral … no integer column is left to branch
  on; path: root")`, the message of item 48. Without M1 the search answers `.optimal` at
  z = 1.000000001, objective 2.500000001. HiGHS 1.16.1 answers Optimal 2.5 (z = 1) with and
  without its presolve (`highs-review/fixedNeighbour.lp`, `.on.log`, `.off.log`).
- **Test:** `findings/BoundTighteningFixedNeighbourFindingTests.swift`,
  `theDefaultSearchAnswersAsWithoutM1WhereAFixedColumnSharesTheRow`: failed with 2 issues.
- **The other five `within` cases with f added (the gap below):** the midpoint still meets
  the row and the search answers as without M1. The failure needs |a| large enough that half
  the crossing times |a| exceeds the row's allowance.

## Finding 2 (medium): at large magnitudes M1 refuses a point the incumbent rule admits, even with every coefficient at least 1

- **What:** M1's snap is at most max(1e-7, 1e-6, 2 ulp) in the column's units. The incumbent
  rule admits a row miss of 1e-7·min(1, max|a|) plus 2.22e-12·Σ|a·x|. This is outside the
  filed class "behind a coefficient below 1": every coefficient here is at least 1 in
  magnitude. The specification's sentence on item 42 names only the coefficient-below-1
  mechanism, so it is incomplete.
- **Model:** pure integer, 4 rows by 6 columns, values around 1e8 to 1e9, written out in the
  test. Its only integer point misses equality row 2 by 4.997e-5 (exact, Python fractions),
  less than one unit in the last place of the row's side: ulp(3.4866e11) = 2^-14 = 6.10e-5.
- **Measured:** with M1 the root presolve answers `infeasible("column x3 has lower bound
  632436089.0 above upper bound 632436088.0")`. That column is index 2; its entry in the
  equality row is −3.255, so the miss is 1.5e-5 in the column's units, against a snap of
  1e-6. The default search then answers `.infeasible` with either node engine. Without M1 it
  answers `.optimal` −5037771691.157931 at that point. HiGHS gives the same split:
  Infeasible with its presolve, Optimal −5037771691.16 without (`highs-review/s10119.lp`).
  In exact arithmetic the model has no integer point, so the owner has to decide which
  answer is wanted.
- **Test:** `findings/BoundTighteningLargeMagnitudeFindingTests.swift`,
  `theDefaultSearchAnswersAsWithoutM1AtALargeMagnitude`: failed with 3 issues.

## Low, no test: `rootCuts` ignores `presolveRules`

`BranchAndBound.rootCuts` runs `Presolve.run(…, mode: .boundsOnly)` with the default rules.
It has no `presolveRules` parameter, yet its doc comment says it gives the cuts "as `search`
runs them". It is only called from tests (4 call sites). No red test: a missing parameter can
only show as a compile error. All other callers use the default rules and so now run M1:
`Automatic`, the benchmarks. None of them needs the parameter. The CUT-18.3 verdict on cuts
quoted in `BranchAndBound.init` was measured before M1 was among the defaults.

## Gaps

- `gaps/BoundTighteningFixedNeighbourGapTests.swift`, `theDefaultSearchAnswersAsWithoutM1(_:)`,
  5 cases (coefficients 2, 1e6, 1000 and 1e6 mirrored, 1; f fixed): the default search
  answers as without M1, objectives within 1e-6. No earlier test had a row whose other
  columns are all fixed. Passed (5 cases). It needs `FixedNeighbourModels` from the finding 1
  file.

## Confirmed

- **The rounding (a).** `BoundTighteningReviewProbeTests.m1KeepsEveryExactIntegerPointOnFractionalData`:
  1500 pure-integer models with fractional dyadic data (k·2^e, k < 2^10, e from −10 to 10,
  both signs), equality rows, offsets up to 1e5; every row sum is exact in doubles. 91,243
  exact integer points, M1 fired on 1347 models, 0 points cut off, 0 wrong "infeasible". Why
  the activity cannot cause a cut-off: `minActivityBelow` / `maxActivityAbove` round outward
  (nextDown/nextUp plus the error allowance), so only the difference and the quotient round,
  and two units in the last place cover both. No model found where the running sum cuts off
  a point. A first probe with data that is not exact flagged 348 points and 46 "infeasible"
  answers; exact arithmetic showed no model there had an exactly feasible integer point, and
  every case examined involved a small coefficient (the filed class) or a miss below the
  rounding of the data (finding 2).
- **Mixed models.** `theDefaultSearchAnswersAsWithoutM1OnMixedModels`, primal and dual: 300
  mixed models, every coefficient at least 1 in magnitude, continuous columns with some
  one-sided infinite bounds, equality rows, offsets up to 1e9. M1 fired on 263; 276 optimal
  with M1. Exactly 2 differ: seed 119 is finding 2; on seed 191 M1 helps (optimal 6626623.02
  with M1, `numericalFailure` by a node LP's iteration limit without). The test pins those
  two seeds and passes.
- **Item 48 on "aggregation 11".** `confirmations/BoundTighteningAggregation11Tests.swift`:
  (a) M1 fired 9 times; of the 30 integer assignments the model admits, M1's bounds lose
  none, and each assignment's LP optimum is unchanged to 1e-9. With `mir` on, the default
  search gives `numericalFailure` on the path "x2 in [2.0, 2.0]" with either engine; without
  M1 it answers optimal −4.42409864, against the oracle's −4.42409866. (b) The refused point
  (x1 = 1.99999997 rounded to 2) lies inside both the model's bounds and M1's bounds, and the
  incumbent rule refuses it on the rows as given, which M1 does not change. So the session's
  reading holds here: M1 moves the failure, it does not create it. egout was not checked.
- **Passes and cost.** `BoundTighteningReviewCostTests`: on the 10 MIPLIB 3 instances and a
  sparse model of 3000 rows by 3000 columns the bounds after 20 passes equal those after
  100: no creeping to `maxPasses`. Root presolve in a debug build, with M1 against without:
  sparse3000 0.638 s against 0.043 s (M1 fired 2645 times); egout 28 ms against 0.6 ms (160
  firings); stein27 6.8 ms against 0.65 ms although M1 fires 0 times there: the pass itself
  costs about ten times as much even when it does nothing. The presolve's outcome is the
  same with and without M1 on all 11 models.
- **MIPLIB 3 searches**, default against without M1, `Simplex(.primal)` nodes: p0033,
  stein27, flugpl, egout, misc03, p0201 all optimal with the same objective both ways.
  Nodes with M1 / without: p0201 303/572, misc03 558/826, flugpl 3805/5611, stein27
  4387/4343, egout 5827/5558, p0033 933/933. The wall times are not usable (the six ran in
  parallel).
- **The pass order and the premise of (b).** `runPasses` calls `boundTightening()` before
  `forcingRows()` and `singletonRows()`, and nothing in mode `.boundsOnly` changes
  `rowCount`: within a pass M1 skips exactly the rows the singleton-row rule takes.

## Not looked at

The egout run of item 48; bounds that two rows cross (reasoned only: two rows that each
admit the point within the tolerance in the column's units cannot cross); the cost of row
21.3's literal reading; a release build and the whole suite; the slow MIPLIB instances under
search; the Lean file; each row against the code beyond the comments of `step6.diff`.

## What the session did with it (2026-12-20)

- **Every file filed.** The six test files are in `Tests/ZTronLPBranchAndBoundTests/`; both
  findings were seen red on the checkout before anything changed
  (`handoff/redgreen-pre21/repair-2026-12-20/review-finding-1-red.log`).
- **Finding 1 repaired**, on the owner's word of the same day (the same failure as the four:
  an answer lost to a row against a bound within the tolerance). Lean first
  (`BoundTightening.lean` section 9, 9 theorems, clean), a test at the presolve's level
  (`aCrossingWithinTheToleranceTakesTheRowsValue`, red before), then the code: where one end
  was replaced and crosses the column's other end within the tolerance, a continuous column
  takes the row's value. The finding's test passes, unchanged. HiGHS's own answer on the
  finding's model is z = 1, the column's bound; the package takes the row's value, as its
  singleton-row rule does since 2026-12-14, because at the column's bound the row is missed
  by the whole crossing times the entry (`own_bound_misses_row_by_all`), which this package's
  incumbent rule refuses.
- **The gap test changed by the session, and why:** after the repair the default search
  answers optimal on all five cases; on three of them the search without M1 answers
  "infeasible" or gives up (the older finding of the engines), which is why the test passed
  as written. It now asks for optimal with M1 and pins which three differ. HiGHS on the 1e6
  case: infeasible with its presolve, optimal without.
- **The third test of `BoundTighteningReviewCostTests`** (six searches, 79 s) is not in the
  test target; the file as written is in `confirmations/`.
- **Finding 2 and the low finding are open.** Finding 2 stays a failing test; it is the same
  question as the small-coefficient limit (what the snap admits against what the incumbent
  rule admits) and HiGHS splits the same way. Specification §13.17 item 42.
- Journal: `review of PRE-21.6 recorded: 3 findings, 1 fixed, 2 open`.

### Added after the last whole-suite run (2026-12-20)

The session's test of the repair of finding 1, `aCrossingWithinTheToleranceTakesTheRowsValue`,
was wrong in its second half and red in the whole suite: its second model is refused by the
activity test P1 before M1 is reached. It is corrected (a model that reaches the branch where
the upper end is replaced; 9 tests of 9 in `BoundTighteningRepairTests`), and no source line
changed. The account is in `handoff/redgreen-pre21/repair-2026-12-20/README.md`, last section.
