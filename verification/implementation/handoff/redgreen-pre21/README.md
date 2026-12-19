# Group PRE-21: bound tightening by activity (rule M1, §7.3)

On the owner's word "Go PRE-21" (2026-12-14, 23:20, written "Ho PRE-21"). 23:24 to 00:20.
**Steps 21.1 to 21.5 are built and applied (265 of 952). Step 21.6 is built in a scratch
copy and held back by the session. The group's review has not been run. Nothing is
committed. Nothing was repaired.**

## Why step 21.6 is held back

Step 6 puts the rule among the default rules, which is where branch and bound's root
presolve reads it. Rehearsed on the whole suite in the scratch copy first
(`step-21.6-not-applied/whole-suite-scratch-with-the-group.log`, 356 s): **203 failing
names, ten of them new** (`step-21.6-not-applied/ten-new-failing-names.txt`), all in
`ZTronLPBranchAndBoundTests`.

**Four are wrong answers of branch and bound:**

| Test | What branch and bound answered | Cause |
|---|---|---|
| `ScaledSearchToleranceFindingTests` (both node engines) | objective 0; the optimum is −1 | Row 21.2's snap (absolute 1e-9) is tighter than the tolerance the search admits points at: `x + y ≤ 1 − 5e-7` at tolerance 1e-6 gives x ≤ floor(0.9999995 + 1e-9) = 0. |
| `RowAgainstABoundEngineTests/everyEngineAnswersOptimalWhereTheGapIsWithinTheTolerance` | "infeasible" on 4 of its 5 cases; the midpoint, not the row's value, on the fifth | M1 takes a row of one column before the singleton-row rule and fixes the column at the midpoint of the crossing; the row then misses it. The pick of 2026-12-14 (the owner: "make the same pick as HiGHS there too") fixes the column at the row's value. |
| `RowAgainstABoundEngineTests/everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude` | "infeasible" | the same |
| `ReviewPRE16GroupBranchAndBoundFindingTests/aRowAgainstABoundMissedByLessThanTheToleranceIsNotInfeasible` | "infeasible" | the same |

**Six lose the situation they were built on** (the root presolve bounds the model and the
root answers optimal): `UnverifiedRootClaimTests` (`aBoundedProblemIsNotAnsweredUnbounded`,
`findingTheReasonOfTheRootsFailureIsLost`), `UnverifiedNodeClaimTests`
(`aNodeLPThatKeepsWithdrawingItsClaimEndsTheSearchAsAFailure`,
`findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn`,
`theBranchingModelHasItsOptimum`), `LPIterationCountTests/theCountIncludesThePivotsTheProbesMade`.
They need a model M1 does not decide, or a solve without the rule; branch and bound has
no parameter for the presolve's rules.

HiGHS 1.16.1 on the within-tolerance model (`within-tolerance-model.lp`): −1 with and
without its presolve.

## A defect of row 21.2 measured before the code

In exact arithmetic (`rounding-cutoff-probe.py`, `.txt`): the rounding `floor(v + 1e-9)`
keeps every integer point only where the computed value is within 1e-9 of the exact one
(`verification/lean/BoundTightening.lean`: `floor_round_valid`,
`floor_round_invalid_beyond_eps`). The quotient's own rounding exceeds that from about 1e7
on: 39 of 20,000 sampled models cut off a feasible integer point for values in
[1e7, 1e8), none below 4e6. The package's own snap of rule 6 cuts none below 1e10. On
`rounding-cutoff-model.lp` the optimum is 60,242,702; the presolve with M1 leaves
x ≤ 60,242,701; HiGHS answers 60,242,702 with and without its presolve. Before the rule
existed branch and bound answered 60,242,702 (`rounding-finding-before-the-rule.txt`).

## The three failing tests kept on the checkout

At the level of the presolve with the rule named, so they fail whether or not the rule is
among the defaults:

- `ZTronLPCoreTests/BoundTighteningRoundingFindingTests/theRoundingOfM1DoesNotCutOffAnIntegerPoint`
- `ZTronLPCoreTests/BoundTighteningToleranceFindingTests/theSnapKeepsAnIntegerPointThatIsFeasibleWithinTheTolerance`
- `ZTronLPCoreTests/BoundTighteningToleranceFindingTests/aRowAgainstABoundIsJudgedWithM1AsWithoutIt`

`finding-tests/` also holds `BoundTighteningRoundingAnswerFindingTests.swift`, the rounding
defect as an answer of branch and bound: not filed, because it passes while the rule is
not among the defaults; it belongs with step 6.

## What is applied (steps 21.1 to 21.5)

Sources: `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` (new: `tighten(row:column:)`,
`tighten(row:column:coefficient:)`, `boundTightening()`), two constants in
`Constants.swift`, the call in `runPasses` after P1's test, doc comments in `Presolve.swift`.
Tests: `Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (17 tests).

| Step | Author | Journal | Green |
|---|---|---|---|
| 21.1 | Fable 5.2 · high | 3 s (see below) | 5 tests |
| 21.2 | the same | 19 s | 7 tests |
| 21.3 | the same | 14 s | 10 tests; the creeping system ends in 8 passes (30 without the threshold) |
| 21.4 | the same | 34 s | 16 tests; the Core target: 900 tests, 63 failing names, all older |
| 21.5 | Sonnet 5.5 · high | 17 s | 17 tests; 40 instances, 51,076 feasible points unchanged, M1 fires on 33 |

- **Whole suite on the checkout with steps 1 to 5 and the three finding tests**
  (`whole-suite-checkout-21.1-to-21.5.log`, 430 s): **196 failing names = the 193 of before
  the group + the three finding tests**; 125 known issues. In that run two load-sensitive
  tests swapped (an iOS Simulator, not the session's, was using the machine):
  `cancellationLatencyAcrossEngines` failed (p99 262 ms) and
  `theCertificateSolveKeepsTheTimeLimitOfTheFirst` passed; run alone the first passes and
  the second fails, as before (`two-load-sensitive-tests-alone.log`).
- Lint: its two older lines. Specification lint and `--check-order`: pass.
- The rule is gated by `.boundTightening`, which is not among the default rules: no
  answer of the package changed.

## What to know

- **The journal closed step 21.1 before its tests had run on the checkout** (3 s): the
  session's script called `done --no-build`, which runs no test. The tests were run right
  after (5 passed); the script was corrected for the other steps.
- **A download nobody agreed to:** the Lean sub-agent's call of the `lean` launcher made
  elan install Lean 4.37.0 (3.3 GB) into `~/.elan/toolchains`. Told to the owner; left in
  place. The proof file compiles clean with the installed 4.36.0 binary
  (`lean-compile-4.36.0.txt`).
- **Readings of the session:** the rule does nothing in mode `.full`; it runs after P1's
  test (the order rows MPR-01.3 and PRE-22.5 give); the rounding is not gated by
  `.integerRounding`; crossed bounds go to `normalizeBounds`; the threshold's range is
  read literally, so a column with one infinite end keeps its finite end (pinned green).
- **Step 6's kit** (`step-21.6-not-applied/kit`) holds, beyond the author's work, five
  older tests that name the default rule set, brought up to date by the session: three of
  this group's (`withoutM1` where `.all` stood for "without the rule"),
  `PresolveTests/forcingRowsAreInTheDefaultRules`, and
  `ReviewPRE14GroupGapTests/inBoundsOnlyTheRuleNeitherMergesNorGivesAVerdict` (the root
  presolve now finds the pair with ranges that do not meet infeasible, which it is). The
  author's own kit is beside it.
- Authors' reports and the briefs: `handoff/review-pre21/group/authors/`.

## Offered, not done (specification §13.17 item 42)

(a) Round an integer column's bound with the run's feasibility tolerance, together with
rule 6's relative term, in place of the absolute 1e-9. (b) M1 leaves a row of one column
to the singleton-row rule. (c) A parameter of `BranchAndBound` for the presolve's rules,
the default as today, for the six tests that lose their situation. Then step 6 and the
group's review.

## Costs

23:24 to 00:20, without a stop to ask. Sub-agents: 411,214 tokens (Lean 66,981; steps 1 to
4 187,880; step 5 70,679; step 6 85,674). Two whole-suite runs (356 s in the scratch copy,
430 s on the checkout). No step over its 8 minutes by its author's clock; step 6 was
stopped by the session after its rehearsal, not finished past its limit.
