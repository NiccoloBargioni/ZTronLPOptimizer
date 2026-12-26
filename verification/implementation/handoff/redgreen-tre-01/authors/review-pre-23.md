# Review of group PRE-23 (rule M3, integer rows), Opus 5.5 · high, 2026-12-22

Tree: `review/tree` (frozen copy, debug). Tests written: `tree/Tests/ZTronLPCoreTests/ReviewPRE23Tests.swift`,
`tree/Tests/ZTronLPBranchAndBoundTests/ReviewPRE23SearchTests.swift`, and one file the brief did not name,
`tree/Tests/ZTronLPOptimizerTests/ReviewPRE23AutomaticTests.swift` (`Automatic()` lives in the optimizer target, which the
branch-and-bound test target cannot import). Logs: `review/logs`, mutants `review/mutants`, HiGHS models `review/highs`.

## Findings

**No lost integer point and no false `.infeasible` in exact arithmetic was found** (point 1). The findings are about
tolerances and wording.

1. **A, medium: at large values M3's snap reads a bound differently from rule 6, M1 and the incumbent rule.**
   `PresolveRules+MILP.swift:776-778` (`integerRowsSnap`: t = max(1e-9, feasibility/g), no term for the magnitude of the
   bound). Rule 6 reads a column bound within `integerSnap` (1e-9 relative, at most the integrality tolerance 1e-6) of a
   whole number as that number, M1 within `boundTighteningSnap` (that term and 2 ulp), and `IncumbentRule.admits` allows
   1e-7 + 2.2e-12·Σ|a·x| on a row. Smallest models: an integer x in [0, 2·10⁸] under the row `x ≤ 10⁸ − 5e-7` gets
   x ≤ 99,999,999 with M3 and x ≤ 10⁸ without; `max x, x + y = 10⁸ − 5e-7`, x, y integer in [0, 2·10⁸]: the default root
   presolve says `.infeasible` ("row c1 cannot hold …"), without M3 the search answers optimal 10⁸ (a point the incumbent
   rule admits); `Automatic()` answers `.infeasible` at 1 and 2 threads. In exact arithmetic the model has no point
   (x + y is whole), so this is not a lost point; it is an answer the rest of the solver contradicts. HiGHS 1.16.1: optimal
   10⁸ at its default (1e-6 on the quotient), **infeasible at 1e-7**, as M3. Repair to name (an open choice, the owner's):
   t = max(1e-9, boundTighteningSnap(bound)/g), i.e. M1's snap of the bound in the row's units (the proofs cover any
   t in [0, 1)); or keep it, as HiGHS does at the same tolerance, and say so in the row. Tests:
   `ReviewPRE23FindingTests.atLargeValuesTheSnapReadsABoundAsTheOtherRulesDo` (2 issues),
   `ReviewPRE23SearchFindingTests.aBoundOffAMultipleByLessThanTheSearchAdmitsIsNotInfeasible`,
   `ReviewPRE23AutomaticFindingTests.automaticAnswersALargeEquationAsBeforeTheGroup` (2 issues; at 2 threads CP-SAT's own
   snap, an AUT-01 finding, may say infeasible too).
2. **B, low, wording:** row PRE-23.1 says "integral to 1e-9"; the code is exact (`isWhole`, open choice 1, refuted reading
   R7a). `rowPRE231SaysTheScaleIsExact`. Repair: the row's sentence.
3. **C, low, wording:** §7.4 "One pass: integer rounding and fixed columns; P1; …" does not name M3, which runs after the
   fixed columns and before P1 in both modes (`PresolveWorkspace.swift:1227-1230`). `sectionSevenFourNamesM3InThePass`.
   (The author's own wording finding on PRE-23.3 stands, `rowPRE233SaysTheSnapIsTheToleranceInTheRowsUnits`.)
4. **D, low, a guard that does nothing:** `integerRowsSnap` returns `nil` for t ≥ 1 (`PresolveRules+MILP.swift:778`), but
   with t ≥ 1 the minimum and the maximum already keep every end and no verdict can come (⌊q + t⌋ > q + t − 1 ≥ q, so g·most ≥ ru, and the mirror for the lower side);
   mutant M05 (guard off) is equivalent and survives every test. No test: it is not a defect, only a line the docs
   present as necessary. Say so in the doc or keep it as a cheap early exit.

Points from other groups, seen and not M3's: in mode `.reduceMILP` the fixed-column shift is computed in doubles, and a
side 1e-10 off a multiple at 2·10⁶ becomes the multiple by the fixed columns alone (oracle seed 35; the same with
`[.fixedColumns]` alone, so not counted against M3).

## The seven points

1. **Lost points, false `.infeasible`: none.** Own exact oracle (`ReviewPRE23Oracle`: products checked by FMA, sums by
   two-sum, no tolerance) on 4,000 models (3,877 exact): steps 1, 2, 3, 6, 7, 1/2, 1/4, 3/2, 1/64, 3/64, 100, 128, 10⁶;
   sides at, ±1e-10 … ±1e-4 off, and ±0.3g, 0.5g, ±0.999g off a multiple; upper, lower, range, equation; singleton rows;
   fixed integer columns, columns fixed at 2⁴⁸ and 2⁵⁰, a continuous column fixed at a fraction (shift in `.reduceMILP`).
   M3 fired alone on 1,295, gave 948 verdicts; under the default rules it fired on 1,011, in `.reduceMILP` on 1,576.
   Checked: M3 alone in `.boundsOnly` keeps the exact points, loosens no end, keeps the points within 0.9e-7, a verdict
   only where neither exists; the default rules with M1 less P4 with and without M3; `.reduceMILP` with the fixed columns
   (against the run without M3); `.reduceMILP` under `Rules.milp`, the exact optimum by enumeration: 0 differences.
   `BranchAndBound()` with and without M3 on 300 small models: 0 differences, 0 wrong; on UNB-01's family A (40 seeds,
   4 configurations) only A32 changes, `.infeasibleOrUnbounded` → `.infeasible`, right (−x₀ + 4x₁ + 4x₂ = −8.5 over
   integers). `Automatic()` on 60 models of multiples: all exact. The large-value case is finding A.
2. **The snap (open choice 9) is sound against R4 and R5**: R5a_keeps and R4_infeasible_tolerance hold for any t ≥ 0,
   R5b_near_integer for t < 1, R5b_min_keeps gives the min/max; the code takes the min/max and leaves t ≥ 1 alone. Where
   the readings differ: g < 1 (only dyadic g reach the rule: g = 0.01 never does, the exact test refuses 0.01) built reads
   a bound within 1e-7 of a multiple in the row's units as it, HiGHS within 1e-7·g; for g > 100 built is the row's 1e-9 on
   the quotient (≥ 1e-7 in the row's units), HiGHS 1e-7 on the quotient (more). HiGHS 1.16.1 runs (`highs/results.txt`,
   default and 1e-7): `x/64 ≤ 3/64 − 5e-8`, x ∈ [3,10]: infeasible; `0.01x ≤ 0.03 − 5e-8`, x ≥ 3: infeasible;
   `100x + 200y ≤ 300 − 5e-6`: optimal 2; `100x + 200y = 300 + 5e-6`: infeasible; `x + y = 3 + 5e-7`: optimal 3 (default),
   infeasible (1e-7); `x + y = 10⁸ − 5e-7`: optimal 10⁸ (default), infeasible (1e-7). Ours (default search, with M3 /
   without): 1/64 model infeasible / infeasible (rule 6 rounds the singleton's bound 3 − 3.2e-6 to 2 before M3 matters);
   g = 100 `≤`: optimal 2 / **numericalFailure**; g = 100 `=`: infeasible / **numericalFailure** (M3 repairs two
   numerical failures); `x + y = 3 + 5e-7`: infeasible / infeasible; `3 + 5e-8`: optimal 3 / 3. The healthy answer within
   1e-7 is the built one for small magnitudes; at large magnitudes see finding A. No case found where M3 keeps a point
   `IncumbentRule` refuses and that changes an answer (it keeps more than the rule only where a row's largest coefficient
   is below 1, harmless: never loosened).
3. **Open choice 1 (exact integrality): sound, and a missed chance, low.** 200 random rows with one- or two-decimal
   coefficients: a scale for 4, rounded 4; a decimal reading (the decimals as written, their gcd) would round 22 (11 %).
   Refusing keeps every point (it is the rule not firing). HiGHS's `integralScale` takes them with a tolerance and pays
   on the side (`HPresolve.cpp` 3143-3173). Low: MIPLIB integer rows are mostly whole; the sweep decides.
4. **The edits of other groups' tests (12):** each re-read; all keep their sentence. Edits 1, 2, 7 (`sharedByBothRemovingModes`,
   `fixingPathsBare`, `withoutM1`) subtract M3 for the same reason they subtract M1; 3 adds the member to an explicit
   list; 4-6, 8 keep recorded hashes and measured strings under the rules they were recorded with (they no longer cover the
   default path with M3); 9-11 move to twins behind a continuous column, still with their premise checked; 12's new model
   `3(x₁+x₃) + 5(x₂+x₄) = 7` has no non-negative solution and needs ≥ 3 nodes (passes). All edited tests pass in the tree.
   Lost purpose: `theLastBoundEventIsNotAboveTheAnswersBound` (MPR-02 finding 4; twin
   `theLastBoundEventIsNotAboveTheAnswersBoundWithoutIntegerRows`, red: last event 4.4 above 4.3999999999999995) and the
   optimizer's `theRowThreeModelsAreWhatTheAuthorSays` (red; no twin made: it needs a model CP-SAT proves, branch and bound
   does not, and M3 does not decide). UNB-01: see the table below.
5. **Termination and cost: sound.** On 500 oracle models M3 alone is the same at 2 and 5 passes; the default rules of both
   modes are the same at 20 and 21 passes wherever they are without M3 (`theRuleEndsItsPasses`). M3 is idempotent on its
   own ends (an exact multiple re-reads as itself; an inexact product carries its rounding number outward, and the floor
   lands on the same k); row bounds only move inward, by > g/1000 each time. `theSingletonRowAndTheRoundingDoNotTakeTurnsForever`:
   2 issues, as before (PRE-22's). Cost: `integerScale` reads a row at most 7 times, `rowDivisor` once with Euclid per
   entry, O(nonzeros) per pass, no allocation. Overflow: scaled entries ≥ 2⁵³ give `nil` before `Int64(·)`, quotients
   ≥ 2⁵³ leave the side; 2⁴⁸ and 2⁵⁰ fixed columns are in the oracle; no trap.
6. **Done-whens:** PRE-23.1 to .4 as worded pass (the row's examples are in the tests); PRE-23.3's formula is not what is
   built (the author's wording finding). PRE-23.5: **all 200 models enumerated in this debug build**
   (`integerRowsKeepEveryIntegerPointOnAll200`, 30 s): 216,066 points, 0 failed, M3 changed 52 of 200, the planted row
   fired on 199 (one model's first row is empty).
7. **Mutants:** see the table below.

## UNB-01 review suites (coordinator's addition to point 4)

`--filter ZTronLPBranchAndBoundTests.ReviewUNB01` in the tree: **29 issues with M3, 15 with M3 switched off** (a mutant
`return nil` at the top of `integerRows()`, restored; logs `logs/unb01-after.log`, `logs/unb01-without-m3.log`). Every
change is M3 deciding a model at the root; no new answer is wrong in exact arithmetic; none of those files was edited.

| Test (suite) | Pinned | Default answer now | Right (exact)? | Lost its model? |
|---|---|---|---|---|
| `aPointThatMissesARowOfWholeNumbersByOneDoesNotMakeAModelUnbounded` (GroupFinding; red → green) | not `.unbounded` on 2x − 2y = 1, x, y ≥ 1e12 | `.infeasible` at the root | yes | yes; defect not repaired: twin `aPointThatMissesARowByOneBehindAContinuousColumnDoesNotMakeAModelUnbounded` (2x − 2y + s = 1, s ∈ [0, ½]) is red, `.unbounded` at (1e12 + 1, 1e12, 0) |
| `answersBehindARootThatIsNotUnboundedAreThoseFromBeforeTheGroup` (GroupConfirmation, 1) | 111 hashes of whole answers (status, bits, nodes, iterations, events) "as before UNB-01" | 16 differ: A5, A16, A19, A24 × configurations 0, 3, 4, 7; status and optimum the same on all (A16, A24 fewer LP iterations/nodes; A5, A19 only events/bits) | yes | its baseline, not its models: the hash covers M3's work |
| `everyDefiniteAnswerBehindAnUnboundedRootCertifiesItself` (GroupConfirmation, 1) | every definite answer certifies itself; floors unbounded ≥ 500, infeasible ≥ 60, undecided ≥ 250, other ≥ 100 | `wrong` is empty; unbounded 567 (as before), infeasible 280 (was 72), undecided 126 (was 334) | yes: the 280 are kind-1 models insoluble by their gcd | no for its claim (it still holds on 567 + 280 answers); only the undecided floor fails |
| `theSearchForAPointOnTheReviewsFamily` (GroupConfirmation, 1) | kind 1: proved 8, open 17 at 500 nodes | proved 25, open 0 | yes | yes, for the kind-1 count |
| `theReviewersTwoModelsUnderEachRepair` (GroupConfirmation, 2) | step 3's model 2x − 2y = 1: 1,000 nodes, then `.infeasibleOrUnbounded` | 0 nodes; `.infeasible` | yes | yes |
| `nodeLimitsAndARestartOnThePathOfTheSearchForAPoint` (GroupConfirmation, 2) | node limits 0, 1 on step 3's model: `.infeasibleOrUnbounded` | `.infeasible` | yes | yes (the restart part still passes) |
| `whatACallerSeesOfASearchForAPointThatDoesNotEnd` (GroupConfirmation, 3) | step 3's model runs to 0.3 s, then the old answer | `.infeasible` at once | yes | yes |
| `theSearchForAPointHasWhatIsLeftOfTheCallersTime` (Step3Confirmation, 3) | `integerInfeasible` (2x − 2y = 1): old answer near 1.5 s | `.infeasible` at once | yes | yes |
| `aCancellationEndsTheSearchForAPointWithTheOldAnswer` (Step3Confirmation, 2) | the same model, cancelled at 0.3 s: old answer | `.infeasible` before the cancel | yes | yes |

Next session: give the tests that need a search that does not end the model behind a continuous column
(`UnboundedRelaxationTests.infeasibleBehindAContinuousColumn`, as PRE-23.5b did for UNB-01's own suite); give
`answersBehindARootThatIsNotUnboundedAreThoseFromBeforeTheGroup` (`groupFingerprint`) and the kind-1 part of
`theSearchForAPointOnTheReviewsFamily` `presolveRules: Rules.all.subtracting(.integerRows)`; keep the default in
`everyDefiniteAnswerBehindAnUnboundedRootCertifiesItself` (it is about the default) and move its undecided floor (or add
kind-1 twins behind a continuous column); keep the GroupFinding test and add the twin of this review.

## Mutants

14 mutants of `PresolveRules+MILP.swift` (`mutants/mutants.py`, runner `mutants/run.sh`, logs `mutants/*.log`), each
built and run against the group's suite (`ZTronLPCoreTests.PresolveMILPTests`, 105 tests) and this review's
confirmations; the source was put back after each (`cmp` clean, also at the end, with `PresolveWorkspace.swift` and
`Presolve.swift`). No mutant crashed.

| Mutant | Group's suite | This review |
|---|---|---|
| M01 floor/ceil swapped | killed (11 tests) | killed (4) |
| M02 clamp at the other side dropped (`max(·, rl)`, `min(·, ru)`) | killed by `theSnapNeverLoosensARow` alone | survives |
| M03 snap sign | killed (17) | killed (8) |
| M04 divisor doubled | killed (21) | killed (6) |
| M05 t ≥ 1 guard off | **survives** | **survives: equivalent** (finding D) |
| M06 continuous column admitted | killed (11) | killed (2) |
| M07 infeasible verdict off | killed (3) | killed (1) |
| M08 write threshold 0 | killed by `theSnapNeverLoosensARow` alone | survives |
| M09 snap 1e-9 alone (row's letter) | killed (2) | killed (3) |
| M10 snap as HiGHS (feasibility, not /g) | killed (1) | killed (2) |
| M11 shifted bound's rounding number ignored | **survives** | killed by `theShiftedBoundIsReadWithItsRoundingNumber` (added after the run) |
| M12 exactness (FMA remainder) test dropped | killed (2) | killed (1) |
| M13 quotient guard (< 2⁵³) off | **survives** | **survives**; not shown to matter (a representable bound whose exact quotient is a whole number above 2⁵³ that rounds down was not constructed); maybe equivalent |
| M14 end g·k not moved outward where inexact | **survives** | killed by `anEndIsMovedOutwardWhereTheProductIsNotExact` (added after the run; 3x ≤ 3·2⁵² + 10, x fixed at 2⁵² + 3) |

The group's suite lets M05, M11, M13, M14 pass; the doubles branches (rounding numbers, inexact products, quotients near
2⁵³) had no test, as the author said.

## Tests of this review

Run at the end (`logs/final-review-run.log`, debug, sources as found):

- `ReviewPRE23Tests.swift` (Core): 10 tests. `ReviewPRE23ConfirmationTests` 7 of 7 green;
  `ReviewPRE23FindingTests` 3 red, 4 issues (A: 2, B: 1, C: 1).
- `ReviewPRE23SearchTests.swift` (branch and bound): 6 tests. Confirmations 3 of 3 green
  (`ReviewPRE23SearchConfirmationTests` 2, `ReviewPRE23SearchFamilyATests` 1); findings 3 red, 3 issues
  (`ReviewPRE23SearchFindingTests` 1: finding A; `ReviewPRE23SearchTwinFindingTests` 2: the twins of the UNB-01 and
  MPR-02 findings M3 turned green, red for their old reasons).
- `ReviewPRE23AutomaticTests.swift` (optimizer): 2 tests, the confirmation green, the finding red with 2 issues.
- The group's suite `ZTronLPCoreTests.PresolveMILPTests`: 105 of 105 green.

## What I did not check

- No release build; the 200 enumerations ran in debug. No MIPLIB model, no whole-package run (only the filters named here).
- `.reduceMILP` through the search (`presolve: .reduce`) only on family A and the oracle's presolve runs, not on the 300
  search models.
- The MPS reader and explicit zeros (the "stored 0" case).
- Whether M3 makes the search faster or slower (no timing under the machine's load).
- The repair of finding A against the proofs: the proposed t is covered by R4/R5 for t < 1, not built, not measured.
- No twin for the optimizer's `theRowThreeModelsAreWhatTheAuthorSays`.
