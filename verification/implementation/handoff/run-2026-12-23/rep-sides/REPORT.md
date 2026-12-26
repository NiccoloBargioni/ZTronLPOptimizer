# The large-sides repair (rule M1 behind large sides): the agent's hand-back of 09:29 UTC, 2026-12-24

Agent a3a08974bcd079748 (Opus 5.6 · max), started 07:16 UTC; brief `briefs/rep-sides.md`;
S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-sides` (kits, logs, lean,
authors); lane `B/pre/pkg`. Seven builds (five of the brief, two granted by the session:
the seeded family test, the proof run). The text below is the agent's final message,
verbatim. It is a report of a model and was checked by the session only where the note at
the end says so.

---

claude-opus-5-6. REP large sides. Both critical findings are repaired, and their tests are red again without the fix. Kit: `S/kits/REP-final` (5 files), S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-sides`. `REP-wide-do-not-apply` beside it is the 08:51 kit, renamed.

**Read first (a):** the default search leaves HiGHS's answer on two models where HiGHS is not wrong. 8887: −2.375 → −2.875, at a point that misses one row by 1e-16 of it; HiGHS without its presolve gives it too. 1305 (no exact point): 4.25 → 4.0733, at a point that misses a row by 1.3e-6 of 12000. The checker's rule accepts both points; 1305 has a bare failing test.

**(b)** My 08:55 message had wrong numbers. With M1 repaired behind `.reduce` too, one model turned "infeasible" (29719), not two; 8887 moved as above. Of the five, two were wrong by more than the gap (35575, 38647); 78079, 89011 and 96799 were within it and came nearer.

**Cause** (one mechanism, 15 of the 16 seeds): rule M1 takes a column's end as (side − other terms) / entry. Behind a large side that difference is off by the rounding of the stored decimals, and the 1e-7 snap does not cover it. 43507: −0.0020000040531 for the typed −0.002, so x2 ≥ 2.000004 became 3 (exact fractions over the stored doubles: 2.0000084, also 3). 10195: −0.01000022888 for −0.01, so x0 ≥ 1.0000229 became 2 and the search ran empty. No red test named it; §13.17 item 42 (ii) describes it.

**The 16 seeds**, before → after, the same in the default search and `Automatic()`; every "after" but the last is HiGHS's answer:

    1711: −5 → −5.5
    9511: −15.35266 → −22
    19339: 0.454625 → 0.081125
    20887: −0.75 → −4.25225
    43507: 6.5 → 2.5
    48775: −3.51421 → −3.896316
    69691: −18.11607 → −20.713071
    84115: −21 → −23
    101527: −5.142857 → −6
    106543: −11.2125 → −13.4375
    108775: −27.322286 → −28.482429
    120499: −20 → −24
    10195: infeasible → −2500000006.0705
    54199: infeasible → −44999990.40625
    94423: infeasible → −23309999993.5625 (two continuous ends, each rounded to nearest, left no point)
    60706: infeasible → infeasible, HiGHS optimal. Another cause: a row asks x0 ≥ 3.001 against x0 ≤ 3, a question of tolerances (item 80's kind). Still open.

**Repair** (mode `.boundsOnly` only, `Sources/ZTronLPCore/Model/`): new `PresolveRules+EndDoubt.swift` measures how far an end can be off. `PresolveRules+MILP.swift` 175–400, 493–520, 670, 816; `PresolveWorkspace.swift` 98–114, 681–791, 1864; `PresolveVerdict.swift` 71–73 (comment). A whole column's end is moved out by that much before rounding. A continuous end known to 1e-9 is written as before; for a coarser one the engine keeps the old bound and the row.

**Family** (122,400 models, 20,400 of kinds 7 and 10): 34 default answers moved. Exact optimum: 19 wrong → right, 9 stayed right, 5 have no exact point, and 8887. HiGHS: 18 moved to it, 8 stayed, 3 match neither before nor after, 5 left it (35575, 38647, 78427, where exact arithmetic says HiGHS is wrong, and the two in (a)). "Infeasible" among the 10,200 large-side models, which all have a point: 5 → 0.

**Cost:** nodes 113,469 → 113,456. M1 tightens 1,764 fewer bounds (of 1,215,703); the engine gets 15,705 fewer continuous ends (of 482,056) and 523 fewer whole ones (of 248,361). Ten MIPLIB 3 presolves are bit-identical.

**Tests on the kit (build 6):** whole core = the 124 reference names plus my 3 bare failing tests, and both doubleton tests are green again (`S/logs/core-6.log`). Named filter: 35 → 33 red names, only the two findings gone (`lists-6.log`). `miplib3OptimaHoldOnTheReducedProblem` and `miplib3WithCutsDualNodes` pass, each alone. In these runs nothing that was green is red.

**`.reduce`, S/base against the kit, 122,400 models:** status, nodes and presolved problem are identical on all. 4 returned points differ (51208, 69688, 73135, 121735; objective by at most 1.4e-7, or one last place), because there the search drops the reduced run and solves the model as given, on the repaired default path.

**PROOF:** `theDefaultSearchFindsTheOptimumBehindASideOfEightyMillion` and `theDefaultSearchFindsThePointBehindSidesOfBillions`: red on S/base's sources (build 7, `proof-findings-7.log`), green on the kit (`findings-6.log`). Seeded: `theFamilyKeepsItsPlantedPoints` (all 10,200 large-side models, 20 s; the old rule loses 594 points) and `theOptimaThatTheSearchLostAreKept` (25 exact optima; the old rule loses all). They check the presolve, because the core target cannot run a search.

Also red on S/base (`proof-mine-7.log`): those two seeded tests, `noWholeValueIsLostBehindALargeSide`, `aValueBehindATypedBoundIsKeptAndTheBoundIsStillTaken`, `aPairOfContinuousColumnsKeepsItsPoint`, `anEndHandedOnAsItWasComputedIsReadWithWhatItIsKnownTo`, `anEndKnownTooCoarselyIsNotHandedOnAndItsRowStays`, `furtherDownAChainTheEndsAreHandedOnAgain`, `aRowThatLeansOnAnEndTheEngineDoesNotGetIsLeftAlone`.

Green there, and never seen red: `smallNumbersKeepTheirBoundsBitForBit`, `wholeNumbersKeepTheirBoundsAtAnySize` (healthy numbers must not move), `anEndBeyondTheOtherBoundIsJudgedAsItWasComputed` (guards against my first form). The 4 white-box tests name declarations S/base lacks, so I cut them for build 7. All restored; the 5 files `cmp` equal to the kit.

**Bare failing tests** (`LargeSidesRepairFindingTests`): `theOptimumIsKeptWhereColumnsLeave` (M1 in `.reduceMILP`: 35575, 38647, 78079, 89011, 96799), `aColumnWithOneValueLeftIsGivenToTheEngineWithIt` (1305; green on S/base, so this repair brings it), `theEndADoubletonHandsOnHoldsTheValueOfLargeNumbers` (3523: 2.4999995 for 2.5).

**Next pass, 29719** (from code and trace, not run): my wide form moved out only whole columns' ends. x3 ≤ −1.8750190735 (typed −1.875) went to the engine as a bound, and the row `1.5·x0 + 1.5·x1 − 1.5·x3 = 8.8125` then allows x0 + x1 only up to 3.99998 where 4 is needed. So the engine reads it, not another rule. Continuous ends need the same care there; `doubletonBounds` computes the same number.

**Lean:** `S/lean/CancellingEnds.lean`, not compiled yet. Main theorems: `end_moved_out_is_not_inside`, `four_units_cover`, `whole_value_kept`, `inside_ends_add_up`, `outside_ends_fade`, `exact_numbers_ask_for_nothing`. Refuted: `nearest_end_cuts_off_the_point`, `outward_on_the_stored_numbers_is_not_enough`, `the_largest_snap_is_not_enough`, `a_stop_on_the_moved_end`.

**Not checked:** a release build; run time; the full branch-and-bound, CP-SAT, optimizer and integration targets; MIPLIB 2017.

**Decided alone:** an end is handed on up to the existing `coarseEnd` limit; a number counts as stored exactly if it is a multiple of 8192 of its last places (a decimal with over six places passes by chance once in 8192); 1305 left as it is. After build 6 only a test comment changed. The lane's build folder holds build 7, the old sources.

---

## What the session checked (09:30 to 09:37 UTC)

- Read whole: the new file `PresolveRules+EndDoubt.swift` and the diffs of
  `PresolveRules+MILP.swift` and `PresolveWorkspace.swift` against `S/base`.
- The proof logs say what the report says: the two finding tests red on the base's sources
  (`proof-findings-7.log`) and green on the kit (`findings-6.log`); eleven of the pass's
  own tests red on the base's sources; the whole core target on the kit has the 124
  reference names and the pass's three failing tests, none else new and none gone.
- `CancellingEnds.lean` compiles with the 4.36.0 binary: exit 0, 19 theorems on the
  standard axioms, no `sorry`, no warning.
- Not checked by the session: the counts on the 122,400 models; the corpus runs; anything
  in the checkout (the kit is not applied yet: see the ledger).
