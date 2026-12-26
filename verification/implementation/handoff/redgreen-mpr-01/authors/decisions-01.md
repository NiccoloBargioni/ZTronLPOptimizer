# Decisions for steps MPR-01.3 and 01.4 (the session, 2026-12-22; the owner is away and has
# said to go on; each decision is recorded for the owner in §13.17 as an open choice)

Your report of run 1 is read; steps 1 and 2 are applied to the owner's checkout. Go on with
step 3, then step 4, then stop (step 5 is another agent's; step 6 when asked). The brief's
rules hold as before (tests first and seen red, one kit per step, 8 minutes hard stop, the
report appended to `S/authors/report-01.md` after each kit).

## Step 3

1. **The reading `.row` of M1 in a removing mode: it falls back to the reading `.column`.**
   Where `removing` is true, `boundTightening()` takes the `.column` path whatever
   `Options.boundTighteningTolerance` says; in mode `.boundsOnly` the option reads as it
   did. Say so in the option's doc comment and in `boundTightening()`'s (one sentence each:
   the `.row` reading feeds a propagator over the problem as given, which is wrong once P8
   has merged two columns). Test first: your demonstration model through
   `Presolve.run(lp, mode: .reduceMILP, options: …boundTighteningTolerance: .row…)`: the
   expanded optimum of the reduced problem is 1.5 and (0.5, 1, 0) is not cut off (red
   against a stub that lets `.row` run in a removing mode, if you can show it red within the
   clock; else say it is a confirmation of the fallback).
2. **M1 runs in the pass of `.reduceMILP` on every problem, a linear program too** (the row
   says "M1 after P1" and makes no exception; the mode owes no dual postsolve). It stays out
   of mode `.full`. So `reduceMILPIsAMode` cannot hold with the default rules after this
   step, as you measured (41 of 50). The test of row 1 is brought up to date, the step being
   the reason: it names the rules the two modes share (`.all` less `.boundTightening`) and
   asserts the same reduced dimensions there; and a second, new test states the measurement
   with the rules of each mode's default (how many of the 50 planted LPs differ, the totals
   removed), asserting only what must hold: both runs end, and each reduced problem expands
   to a point of the original with `maxViolation` ≤ 1e-9 where the reduced problem is solved
   by the means the tests of mode `.full` already use for these LPs (if no such means is at
   hand in that file, assert that both end and print the numbers). List old and new
   expectation in the report.
3. **M1 in front of P6.** Build it. What answers P6's "Circularity" paragraph: in exact
   arithmetic `p6_expands_implied_box` (the hypothesis is over the reduced problem's box,
   which holds M1's bounds as bounds); with the tolerances, nothing proved: the existing
   check of the implied free promises at the end of a run (`impliedFreePromisesHold()`,
   PRE-12.3) is the guard. Tests first: (a) that check runs in mode `.reduceMILP` as in
   `.full` (a model on which it fires, taken from the tests of PRE-12.3, through
   `.reduceMILP`: same second run); (b) a model where M1 tightens column j from row i and P6
   then takes j as implied free through the same row: the expanded optimum has
   `maxViolation` ≤ 1e-9 on the original and the optimal objective. If (b) is red, it is a
   finding (bare failing test in `ReduceMILPFindingTests`, no repair) and the step is still
   built. Update P6's "Circularity" paragraph to say what now answers it and what is not
   proved. Read how HiGHS handles it (`S`-side path
   `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS/highs/presolve/HPresolve.cpp`:
   `updateColImpliedBounds`, `isImpliedFree`, the bound sources `colLowerSource` /
   `colUpperSource`) and say in three sentences what it does and where the package differs.
4. The row's own test, `theMILPPassReachesAFixedPoint`: 50 planted MILPs (the planted LPs of
   PRE-17.3 with integer marks on a seeded part of their columns, bounds rounded so that
   the plants still fire; say how you planted), `maxPasses` 20 against 40 giving the same
   result bit for bit, and something removed on most of them (print how many).
5. The three places (M3 after integer rounding, doubletons after P6, M4 last) are comments
   and nothing else.

## Step 4

"An integer column leaves only at an integral value" is what is built; "answers
`.infeasible`" only where it is proved.

1. **The judgement is `integerSnap`'s, not `Tolerances.integrality`** (so that a model is
   judged alike with `.integerRounding` on and off: with it on, a column fixed at 2 + 5e-7
   is infeasible today). A value v of an integer column that is about to leave in a
   removing mode: w = the nearest whole number; `|v − w| ≤ integerSnap(v)` → it leaves at w
   exactly (`removedValue` is w; Lean G4 (b), (c) for what that costs a row);
   otherwise by path:
   - **fixed columns** (`xl == xu`): `.infeasible`, the reason naming the column and the
     value (Lean G4 (a), `fixed_fractional_no_mfeasible`);
   - **P3** (mode `.full`'s `forcingRows()`): the row is left alone, nothing removed, no
     firing, as `forcingRowsAsBounds()` does (the exact case is infeasible,
     `forcing_up_fractional_no_mfeasible`, and the engine finds it; within a slack "no
     point" is not proved);
   - **P4 and a column without rows** (rule 4 / P4's empty case): the column is not taken
     at a bound that is not whole and stays in the problem, as
     `dominatedColumnsAsBounds()` does (`leave_alone_keeps_opt`; `.infeasible` is false
     there: `fix_at_fractional_l_loses_optimum`).
   A problem without integer columns is not asked anything (no behaviour change on a linear
   program: a test says the planted LPs of mode `.full` give the same bits as before).
2. Tests first, with `.integerRounding` taken out of the rules so the paths are reached
   (your table's right-hand column is the red state): each path at 2.5 / 0.5, at
   2 + 1e-10 (leaves at 2 exactly), a healthy whole value (leaves as before: not refused);
   and the row's test `integerColumnsLeaveAtIntegers` on the 200 `randomMILP` instances with
   plants (40 in debug) under `Rules.milp` AND under `Rules.milp` less `.integerRounding`
   (the first is a confirmation, as you found; the second should be red before the code:
   say what it showed). "Integral" in the test: `removedValue == removedValue.rounded()`.
3. The gap between `integerSnap` and `Tolerances.integrality` is reported, not built.

## After step 4

Core target once (names against before: the 69, plus your two finding tests, plus any new
finding of yours), lint, the report, and stop.
