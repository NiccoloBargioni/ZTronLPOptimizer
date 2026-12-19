# Review of group PRE-18 (certificates: the solve without presolve)

Reviewer: Opus 5.5 at high effort, 2026-12-14, 21:00 to 21:11 on its own clock (173,643
tokens). The reviewer cannot write a report file; the session wrote this one from the
reviewer's final message, with the session's rerun at the end. Nothing was repaired. The
reviewer's copy of the sources is the checkout's, file for file.

**Counts: critical 0, high 1, medium 1, low 3. 4 gaps closed by green tests; confirmation
tests kept. No wrong answer found.**

## Findings

**F1 (high by the reviewer's scale: a loss on healthy models, and it is the row's own
design).**
- Where: `Simplex.certificateSolve` (`Simplex.swift`, around line 809), asked by both
  engines.
- What: the decision reads `usedRulesBeyondV01` and the status, never the ray. Every
  reduced problem that ends infeasible or unbounded after a rule of P2 to P8 fired is
  solved again, also where its certificate, mapped back, passes its check on the problem
  as given.
- The plants (50 kept seeds of each kind, both methods): the reduced dual ray mapped by
  `expandDual(_:objective: false)` passes `farkasCheck` on the problem as given 100 of 100
  times; the reduced primal ray mapped by `expandPrimalRay` passes `rayCheck` 100 of 100
  times. All 200 default solves solve twice: 0.82 s against 0.38 s without presolve, the
  same 3,503 iterations.
- A random sweep: 600 small models with duplicated rows and columns and slack columns,
  1,200 solves; 162 solved twice, and the mapped certificate passed in all 162 (16
  infeasible, 146 unbounded).
- Only the merged-scale models of `ReviewPRE14GroupMergedScale…` are known to need the
  second solve.
- Under a time limit the second solve can lose an answer the first run held: with a slow
  listener, `noSolution(.timeLimit)` after 0.60 s under a limit of 0.3 s, both methods.
- The reviewer's remark: this is against the owner's rule that a defense must not refuse
  healthy cases. A possible change, for the owner to decide: map the ray, check it, and
  solve again only where the mapped certificate fails (`postsolved` already checks an
  infeasible ray: `uncertifiedInfeasibility`).
- Test: `ReviewPRE18MappedCertificateFindingTests/aMappedCertificateThatPassesIsNotSolvedAgain`,
  red with 20 issues (5 seeds × 2 methods × 2 plants).

**F2 (medium).**
- Where: `certifiedOnTheOriginal` in `InteriorPoint.swift`.
- What: the interior point's certificate solve starts a fresh time limit (the private
  `solve` makes a new deadline). The root is the older finding
  `theSecondSolveKeepsTheTimeLimitOfTheFirst`, now reached at three more places. The
  author had said so.
- Model and numbers: the infeasible plant of seed 0, a limit of 0.3 s, a listener that
  takes 0.6 s over the certificate warning: `InteriorPoint()` answers "infeasible" after
  0.61 s. In the branch and bound, `solveRoot` may so take up to twice what is left of
  the search's time.
- Test: `ReviewPRE18InteriorPointDeadlineFindingTests/theCertificateSolveKeepsTheTimeLimitOfTheFirst`, red.

**F3 (low).** A warm-start basis that does not fit is warned twice in the record (once by
each `solveReduced`) and never sent to the listener: on the infeasible plant of seed 0 with
a basis of one entry, both methods give [does not fit, the certificate warning, does not
fit]. Test: `ReviewPRE18WarmStartWarningFindingTests/aWarmStartThatDoesNotFitIsWarnedOnce`,
red (2 issues).

**F4 (low).** The interior point's second-solve record keeps the reduced run's warnings:
every record with the light crossover on the plants holds two "did not converge … the
simplex decided from its last iterate" warnings and two dense-column warnings, one per
run. The simplex drops the first run's engine warnings, so the two engines differ. 8 of 80
records hold an exact repeated text. Test:
`ReviewPRE18InteriorPointWarningsFindingTests/theSecondSolvesRecordHoldsEachWarningOnce`,
red.

**F5 (low: the specification against the code; no test).**
- (a) Row PRE-18.1 still describes the plant `u − v ≤ 5` as not decided by presolve (the
  session had amended the row's cell with the measurement; the row's first sentence
  stands as written).
- (b) §4.1 says the interior point returns a converged point as optimal "also beside an
  `unbounded` of its crossover". Where a rule of P2 to P8 fired, `certifiedOnTheOriginal`
  is now asked first, so the sentence no longer holds there. §4.1 itself says no model is
  known that reaches this.
- (c) §7.5's "what `Simplex` already does" is not true of the interior point on presolve's
  own "infeasible" (outside the rows).

## Gaps closed (green tests)

- **G1** `noHealthySolveIsSolvedTwiceForACertificate`: no default dual solve on the 13
  netlib fixtures, the 100 planted problems of PRE-11 or the 100 certificate bases without
  a plant solves twice (0 of 213).
- **G2** `theCertificateSolveKeepsTheDeadline`: the simplex's certificate solve keeps the
  deadline (`noSolution(.timeLimit)` after 0.60 s, both methods).
- **G3** `theInfeasiblePlantSurvivesOnlyWithoutBoundTightening`: the infeasible plant
  survives the presolve only because `.boundTightening` is not among the rules yet: one
  pass of propagation decides it (a ≤ 1, b ≤ 0.5, so a + b ≤ 1.5 < 3). The test turns red
  first when that rule joins `.all`. The unbounded plant has no such dependence.
- **G4** `withoutCrossoverThePlantsEndWithoutASecondSolve`: `InteriorPoint(crossover: .none)`
  never reaches its call site of the rule on the plants (all 40 runs end "not converging",
  as without presolve). Where that site is reached, the second solve has no crossover and
  returns no certificate.

## Confirmed

- No wrong answer on the sweep of 1,200 solves: the default answer and the answer without
  presolve agree (status, objective to 1e-6); every infeasible ray passes `farkasCheck` and
  every unbounded ray `rayCheck` on the problem as given
  (`theDefaultSolveAgreesWithTheSolveWithoutPresolve`).
- The plants through the interior point with the light crossover: right status and a
  passing certificate, 20 of 20 of each kind.
- The bases left out (22, 27, 29): default and no presolve agree on both plants and on the
  base.
- Listener and counts (`theSecondSolveAndItsCaller`): one `.finished`; the certificate
  warning once on the listener and once in the record; a basis that fits goes through the
  second solve (0 iterations, the ray passes); iterations are the second run's, seconds
  both runs'.
- No loop, by reading: the identity presolve makes no third solve.
- The group's own tests, `aDualRayIsHandedBackToTheRowThatCreatedTheBound`,
  `SimplexStopTests`, `FixtureTests` and the four names green since the group: green.
  `thePresolvesOwnPointIsWithinTheToleranceOfARemovedRow`: red, as listed.

## Not looked at

Whether the interior point's reading of `uncertifiedInfeasibility` as "infeasible" is ever
reached; cancellation in the middle of the second solve; an incremental start through the
default presolve; integer models; the primal method on netlib; the whole suite; the
exclusion of the withdrawn "unbounded" (read, not run).

## The session's rerun (21:11)

The five test files filed in the checkout (`Tests/ZTronLPSimplexTests/ReviewPRE18Simplex…`,
`Tests/ZTronLPInteriorPointTests/ReviewPRE18InteriorPoint…`) and run there with
`--filter ReviewPRE18`: 10 tests, the 4 findings red, 6 green (`logs/checkout-rerun.log`).

## Two changes the session made to the reviewer's tests (21:13 to 21:20)

Neither changes what a test claims. The reviewer's files are kept as delivered in
`findings/` and `confirmations/`; the files as filed are beside them (`….as-filed.swift`).

1. **The test of F2 passed in a whole-suite run, for the wrong reason.** In the whole suite
   (21:12 to 21:17) `theCertificateSolveKeepsTheTimeLimitOfTheFirst` was green: beside the
   other tests the second solve of the reviewer's model (the plant on its base of seed 0)
   took longer than its own fresh 0.3 s, and so ended on a time limit. Alone, and in a run
   of its target, it was red. The session gave it a small model on which rule P7 fires
   (`a + b ≥ 3`, `2a + 2b ≥ 6`, `a + 2b ≤ 1`, a, b ≥ 0), whose second solve takes
   milliseconds. Measured: red alone and in a run of the whole interior-point target,
   ".infeasible after 0.605 s under a limit of 0.3 s"; the presolve leaves the model to the
   engine and a rule beyond v0.1 fires (both asserted in the test). Not measured: a whole
   suite with this version.
2. **The confirmation test's listener.** The reviewer collected the listener's events in a
   class with a lock, which the project's lint refuses (rules C3 and C6: two new lines).
   The session replaced it with the stream-based collector the project's own tests use
   (`EventTap` of the branch and bound's tests). The test is green as before; the lint has
   its two older lines only.

The whole suite of 21:12 (`handoff/redgreen-pre18/whole-suite-checkout-final.log`):
189 failing names = the 186 with the five steps + F1, F3 and F4; F2 green there, as said.
With the small model the count to expect is 190.

