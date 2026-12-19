# PRE-11: repair A, repair B, step 6 — the author's report

Saved by the session from the author's final message (Fable 5.2 at xhigh effort, the
group's author continued with its context; 2026-12-12 23:33 to 23:58; 284,663 tokens, 74
tool uses, 26.5 minutes by the harness). The author could not write a `report.md` into its
kits; this is the only copy. What the session checked of it is in
`verification/implementation/NOTES.md` (the P6 section) and in the rows of PRE-11.

All three packages are built, in order, each with its kit. The run took 25 of the 40
minutes. Nothing was written into the repository and nothing was committed.

## Not as the brief asks

1. **No kit has a `report.md`.** The file tool refused it. This message is the only copy.
2. **Repair A: the threshold is not `2⁻⁵³·fl(|q·a_ik|)` in three corners**, where that number
   or the theorem behind it is wrong for doubles. What is built is `2⁻⁵³·|q·a_ik|` rounded
   once; the larger factor is scaled by 2⁻⁵³ before the product. It is the same double as
   the brief's wherever the brief's is finite and not subnormal.
   - **A product that overflows.** q = the largest double (c_j = that, a = 1), w = 1 + 2⁻⁵²,
     c_k = 1e308. `fl(|q·w|)` is an infinity and so is the brief's threshold, which would
     write a cost of about −8.0e307 as 0. Built: the threshold stays finite (about 2⁹⁷¹) and
     the cost is kept.
   - **A subnormal quotient.** The theorem's hypothesis `hq` (q within 2⁻⁵³ of itself) does
     not hold there. c_j = 3·2⁻¹⁰⁷⁴, a = 2, w = 2¹⁰⁰⁰, c_k = 3·2⁻⁷⁵: the exact cost is 0, q
     rounds to 2⁻¹⁰⁷³, the update computes −2⁻⁷⁵, and the brief's threshold is 2⁻¹²⁶. The
     exact zero would be kept as a negative cost. Built: for a quotient below the smallest
     normal double the threshold is 2⁻¹⁰⁷⁵·|w|, here 2⁻⁷⁵, and 0 is written.
   - **This branch has no Lean proof.** Checked in exact arithmetic
     (`REPAIR-A/subnormal-quotient.py`): 100,000 exact zeros with a subnormal quotient, 0
     not caught; the brief's threshold would keep 5,400 of them. `exact-cost.py` skipped
     these cases. By the owner's rule this branch still needs its proof.
     *(Session: the proof was written and compiled before the code was applied; section 9
     of `verification/lean/FreeColumnSingletonCost.lean`.)*
   - A subnormal threshold is rounded once, not twice. No failing example for the brief's
     form here.
3. **Repair A: a singleton whose cost is 0 writes no cost as 0.** Its quotient is an exact 0
   and nothing was rounded. Under the brief's wording the floor would write 0 for costs up
   to four of the smallest subnormals.
4. **Repair B: the interior point asks once, before it iterates,** not at the two named
   sites. The record is read in four places there (the model presolve solved alone, the
   converged iterate, and the postsolve of both crossover runs through
   `Simplex.postsolved`). The difference from asking at the sites: a run that would not
   have answered from the record (a reduced problem that is infeasible, hits a limit or
   fails) is now also the run without presolve. A presolve that itself found the model
   infeasible still answers without the record.
5. **Repair B turned a test of another group red:**
   `UnboundedClaimTests.findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees` (16
   issues). It pins the base's answer, which the rule changes.
6. **The red runs of A and B** were taken with the new API present and the old behaviour
   switched in by one temporary line, since the new tests do not compile against the base.
   The line is removed; no kit file contains it. The "base" numbers of repair B's probe
   were measured the same way, not on a separate checkout.
7. **A first version of one of the author's tests was wrong.** It compared
   `unboundedDirection`, which is not optional, with `nil`. The clause was removed.
8. **An earlier count was off by one.** "3 of the 12 recorded runs are the data's
   rounding" is 4 runs on 3 seeds.

## REPAIR-A — a cost within the rounding of its update is written as 0 (about 11 minutes, over the 8)

**Built**
- `Presolve.Options.ZeroCost` (`.withinAccountedRounding`, `.withinRoundingFloor`),
  `Presolve.Options.zeroCost`, and a third initialiser parameter with the default. Every
  existing call compiles unchanged.
- `PresolveWorkspace.zeroCost`, `freeSingletonCostRounding(quotient:entry:exactQuotient:)`
  (the default's threshold) and `freeSingletonCost(_:quotient:entry:exactQuotient:zeroCost:)`
  (what the rule writes, `+0.0` at or below the threshold).
- `costAfterFreeSingleton`, the guard for values that are not finite, the step, the
  postsolve and the dual are unchanged.
- The theorems are cited in the code and in the option's doc. The header's paragraph on the
  finding is now the rule, with what the default leaves and what writing 0 costs.
- No literal was needed. `lint.txt` is the base's line for line, also after B and step 6.

**Decisions the rule left open:** `ZeroCost` is `CaseIterable`; for the floor, a product
that overflows counts as the largest finite double; the new tests are in the author's
section of `PresolveTests.swift`, because the helpers are private to that file.

**Tests**
- The two defect tests are green with their text unchanged.
- `noColumnOfAPlantedProblemIsRecordedAsImprovingForever` is still red with 4 issues (12 on
  the base): seed 2 (default rules and P6, column 13), seed 37 (v0.1 and P6, and default
  rules and P6, column 21), seed 66 (default rules and P6, column 14).
- The pin `demonstration_aCostThatIsZeroInExactArithmeticIsLeftAsItsRounding` is rewritten
  as `aCostThatIsZeroInExactArithmeticIsWrittenAsZeroAndReadAsNoCost` (name, comment, body).
- Six new tests: `everyCostThatIsZeroInExactArithmeticIsWrittenAsZero` (2,000 cases of the
  family of `exact-cost.py`, by the function and through the rule, both cases);
  `aKeptCostHasTheSignOfTheExactCost` (4,000 integer cases, sign computed in integers);
  `theFloorWritesZeroWhereTheDefaultKeepsACostOffByAUnitInTheLastPlace`;
  `withTheFloorNoColumnOfAPlantedProblemIsRecordedAsImprovingForever`;
  `aSmallCostThatIsNotRoundingIsKept`;
  `theThresholdHoldsForASubnormalQuotientAndAProductThatOverflows`.
- Red: the three defect tests and six of these seven. `aSmallCostThatIsNotRoundingIsKept`
  is green before and after, as a test that nothing is eaten must be.

**Measurements** (100 planted instances; the probe replays the recorded steps, 0 mismatches)

| case | rules | firings | costs written | written as 0 | largest written as 0 | runs that record a column |
|---|---|---|---|---|---|---|
| default | P6 | 409 | 1,291 | 41 | 6.2e-16 | 0 |
| default | v0.1 + P6 | 409 | 1,290 | 41 | 6.2e-16 | 1 (seed 37) |
| default | all + P6 | 409 | 1,270 | 41 | 6.2e-16 | 3 (seeds 2, 37, 66) |
| floor | P6 | 409 | 1,291 | 45 | 1.2e-15 | 0 |
| floor | v0.1 + P6 | 409 | 1,290 | 45 | 1.2e-15 | 0 |
| floor | all + P6 | 409 | 1,270 | 45 | 1.2e-15 | 0 |

- No computed cost was exactly 0. Default: 4 of 300 runs still record a column. Floor: 0.
- Without planted free singletons (default rules and P6, both cases alike): the 100
  planting bases fire P6 9 times, 46 costs written, 9 written as 0 (largest 4.1e-16); the
  100 instances with planted rows fire it 8 times, 36 costs, 8 written as 0. No run
  records a column.
- The model in the switch test shows what the floor costs: `min (1 + 2⁻⁵²)·x + t`,
  `3x + 3t = 6`, x ≤ 5 is unbounded in exact arithmetic. The default records x; the floor
  writes its cost as 0.

**Colour changes:** Core 36 red to 34 (668 tests to 674). The two defect tests turned
green; nothing turned red. Simplex 26, InteriorPoint 2, Optimizer 0: the same names.

## REPAIR-B — presolve's ray goes through the ray check (about 8 minutes)

**Built, simplex** (`Simplex.swift`)
- The model presolve solved alone: a record whose ray does not pass `original.rayCheck` at
  `tolerances.dualFeasibility` gets the warning and `solveReduced` with the identity
  presolve, the shape of presolve's "infeasible".
- The postsolved answer: `solveReduced` asks
  `Simplex.presolveRecordIsRefused(for:presolve:original:tolerance:)` before it
  postsolves, for a primal feasible, an unbounded and a withdrawn outcome, and solves
  again the same way. The identity presolve records nothing, so this happens at most once.
- New: `Simplex.presolveRayHolds`, `Simplex.refusedPresolveRay` (the warning, one text for
  both engines), `Simplex.unverifiedPresolveRay`.
- `postsolved` and `postsolvedWithRoundingFloorWarning` have a new parameter
  `rayTolerance` (default: the default dual tolerance). They make "unbounded" from the
  record only where the ray passes. A caller that did not ask first gets
  `numericalFailure(unverifiedPresolveRay)`: neither an unchecked "unbounded" nor the
  status of a reduced problem that lacks the column.

**Built, interior point** (`InteriorPoint.swift`)
- The check sits after presolve and before the iterations. The second solve is the same
  private `solve` with `withoutPresolve: true` and the warnings so far.
- `InteriorPoint+AnswerCheck.swift:123` needs nothing: `solve` never calls it with a
  refused record. Only its doc comment changed.
- Nothing else about the interior point's "unbounded" changed. Only the two engines read
  the record anywhere in `Sources`.

**Tests**
- The defect test `anUnboundedAnswerCarriesARayThatPassesTheCheckOfTheProblemAsGiven` is
  green with its text unchanged.
- New, three tests in each of `PresolveRayCheckEngineTests.swift` (both methods) and
  `PresolveRayCheckInteriorPointTests.swift` (crossover lite and none): a record whose ray
  passes is answered `unbounded`, and the simplex returns exactly (1, 0) for the empty
  column and (1, 1) for the slack beside it; the thin falls get the status of the run
  without presolve, and the warning; no warning where there is no record.
- Red: the defect test and the refused-ray test in both engines.

**Which answers of the base change**

| family | engines | base | after |
|---|---|---|---|
| 4 thin falls | simplex dual, simplex primal, interior point with crossover lite | `unbounded` (4 of 4 each) | `numericalFailure("an unbounded ray could not be verified")`, 4 of 4 each, one second solve each |
| 4 thin falls | interior point without crossover | `unbounded` (4 of 4) | `numericalFailure` (did not converge, or stalled), 4 of 4 |
| unbounded suite of 20 (STB-01) | both simplex methods, interior point lite | 20 `unbounded` | 20 `unbounded`, 0 second solves |
| unbounded suite of 20 | interior point without crossover | 1 `unbounded`, 19 failures | the same |
| 100 planting bases made unbounded | both simplex methods, interior point lite | 100 `unbounded` | 100 `unbounded`, 0 second solves |
| 100 planting bases made unbounded | interior point without crossover | 0 `unbounded`, 100 failures | the same |
| 100 planted, 100 plain bases | all four | 100 `optimal` | 100 `optimal`, 0 second solves |

**Correct "unbounded" answers that are now something else — the cost of this repair**
- **16 answers on the thin falls** (4 models, 4 engine settings): now a withdrawn claim.
- **4 answers on a thin empty column** (`min −1e-9·z`, z ≥ 0, alone and beside `min x`,
  `x + y ≥ 1`; both simplex methods): `unbounded` on the base, now the status of the run
  without presolve. Read from the test's lines, not from a printed status: the two answers
  now agree, and the test's comment says the run without presolve is `optimal` with
  objective 0. A problem that is unbounded in exact arithmetic is now answered `optimal`.
  The interior point on these two models was not measured.
  *(Session: measured afterwards, both methods: `optimal`, objective 0, with the warning;
  `PresolveRayCheckMeasurementTests.aFallBelowTheDualToleranceIsAnsweredAsWithoutPresolve`.)*

**Colour changes**
- **Simplex, red to green:** the defect test.
- **Simplex, green to red:** `findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees` (16
  issues). It expects `with.status == .unbounded` and `with.primalRay == exact`, and its
  two `withKnownIssue` blocks no longer record an issue. The smallest change the author
  would propose, not made: expect `with.warnings.contains(Simplex.refusedPresolveRay)`;
  call `theTwoAnswersAgree(with.status, without.status, …)` outside `withKnownIssue`; drop
  the two expectations on the status and the ray, and the first `withKnownIssue` block;
  keep the three lines that hold the finding itself (`isFeasible`, `isATrueRay`,
  `rayCheck(exact) == 0`) and bring the name and comment up to date.
- **InteriorPoint, red to green:** `findingF1TheInteriorPointWithdrawsATrueClaim`. With
  presolve the answer is a withdrawn claim again, which is what that test's known issue
  expects on all eight runs.
- **Core:** no colour change. `red.py` lists 33 names for this run, not 34: the log's
  summary line shows `whatIsPassedOverLeavesTheBoundAtMostTheMinimum` failed with the same
  4 issues, but its issue lines are missing from that log.
- Optimizer: 0 red, unchanged. Tests: Simplex 458 to 461, InteriorPoint 93 to 96.

## PRE-11.6 — the rule among the default rules (about 4 minutes)

- `PRE-11.6-kit.diff` applied cleanly on top of the two repairs. Two comments brought up
  to date with the repair: the doc of the `.freeColumnSingletons` member, and the comment
  in `postsolvedDualsAreOptimalOnConstructedProblems`.
- Red with the tests alone: `aSingletonInAnInequalityRowIsLeftAlone`,
  `forcingRowsAreInTheDefaultRules`, `freeSingletonsAreInTheDefaultRules`,
  `postsolvedDualsAreOptimalOnConstructedProblems`. Green with the code: `PresolveTests`,
  202 tests.
- The two engine test files are green: `FreeColumnSingletonsEngineTests` (both methods)
  and `FreeColumnSingletonsInteriorPointTests`.
- **Planted family with the default presolve:** 100 of 100 `optimal` with both simplex
  methods and both interior point settings (9 were `unbounded` on the old step-6 kit).
  **Second solves: 3 of 100, on seeds 2, 37 and 66, in every engine.** These are the seeds
  where the default case still records a column; the ray check refuses it and the second
  solve answers `optimal`.
- **Four filters, after B against after step 6:** the same red names in every filter. Core
  34 red (674 tests to 676, 72 issues), Simplex 26 (461 tests, 158 issues), InteriorPoint
  1 (96 tests, 9 issues of which 8 known), Optimizer 0 (55 tests).
- **Invariant suites:** both are green. Over the two, 133 runs reach the count; P6 fires
  once in each of 4 runs, and none of those records a column. The 6 runs that record a
  column fire P6 0 times. The two suites ran in parallel and their output was not
  separated; the constructed-optimum suite's own check `freeSingletons > 0` is green.

## Not done, not checked

- No `report.md` in the kits.
- The whole `swift test` and the filters `ZTronLPBranchAndBoundTests` and
  `ZTronLPIntegrationTests` were not run. `UnverifiedRootClaimTests` uses the same
  unbounded family.
- Lean was not run by the author. The subnormal branch of repair A had no Lean proof when
  this was written. The overflow corner is argued, with one tested example.
- No test of its own for: the failure `Simplex.postsolved` gives a caller that did not ask
  first; the second solve under a warm start or a time limit; the interior point's second
  solve when the first presolve was stopped.
- Not re-measured: the 120 constructed problems as a family of their own for repair A;
  the interior point on the thin empty column.
- No mutation runs, no sub-agents.

## Files

Everything is under `/private/tmp/claude-501/s/917492272677/scratchpad/pre11r/` (a
scratchpad: lost if cleared; the kits' diffs and logs that matter are copied to
`verification/implementation/handoff/pre11-author/repair/`).

- `kits/REPAIR-A/`, `kits/REPAIR-B/`, `kits/PRE-11.6/`: each has `files/` (complete changed
  Swift files, cumulative, repository paths), `red.log`, `green.log`, `after-<Filter>.log`
  with `.red.txt`, `lint.txt`, `snap.txt`. `REPAIR-A` also has `probe.log` and
  `subnormal-quotient.py`. `REPAIR-B` also has `probe-base.log`, `probe-after.log`,
  `green-own.log`. `PRE-11.6` also has `green-presolve.log`, `engine-tests-and-probe.log`,
  `invariant-suites-probe.log`.
- `kits/base/`: the four filters and the lint on the base. `kits/probe/`: the two probes.
