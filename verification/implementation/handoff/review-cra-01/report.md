# CRA-01 (penalty crash: the sweeps), whole-group review — Opus 5.5 · high, 2026-12-22

Tree: `REVIEW/tree` (frozen, after step 7). Tests: `tree/Tests/ZTronLPSimplexTests/ReviewCRA01Tests.swift`,
14 tests: `ReviewCRA01FindingTests` 7 (all red, 9 issues), `ReviewCRA01ConfirmationTests` 7 (all
green). Final debug run with the group's suite: 31 tests, the group's 17 green, the 7 confirmations
green, the 7 findings red (`review.log`, 14 s wall for the three suites). Nothing repaired.
`Sources/ZTronLPSimplex/PenaltyCrash.swift` was edited only for mutants and is byte for byte the
original (`cmp` against `scratch/PenaltyCrash.swift.orig` after every mutant and at the end). No
other source file was touched.

No critical or high finding: no NaN in `x`, no point outside the box, no trap, every run returned,
on every LP tried (the group's, 60 wide-scale ones, eight extreme ones, 500 of `constructedSuite`).

## Findings

### 1. Medium — `activity` drifts from A·x and is never read anew
`PenaltyCrash.swift:29-30` (doc "The row activities A·x, kept along with `x`"), `:234` (the only
update), `:287-298` (`run` never re-reads it). The activity is a running sum; every rounding of
`activity[i] += a·moved` stays, and every later residual, g, H and measured change is computed on
the drifted value. Two cases (ran it):
- (a) wide-scale random LP (`ReviewCRA01.wideLP(seed: 25)`, 5 × 30, coefficients 1e-3..1e3, bounds to
  1e6): after `run`, row 3 reads −0.69105 where A·x is −0.69179: off by 7.5e-4 (4.4e-4 relative;
  the group's test asks 1e-9 on its own LPs). 6 of 60 such seeds are over 1e-9.
- (b) with open choice 1: a column in [−1e19, ∞) starts at −1e19 though 0 is in its box (MPS keeps
  bounds below 1e20 finite); the column before it moves 0 → 10 in the same row, which −1e19 absorbs
  (spacing 2048); the big column comes back to 0. The row x₀ + x₁ ≤ 5 then reads activity 0 where
  A·x is 10: violated by 5 with `residual(0) == 0`, to the end of the run (CRA-01.7's measure: 5
  against an allowed 0.06). The crash never sees the violation and h as measured is not h.
- Measured change against the true one (judge point 2) is the same root: on a row with activity
  1e15 and residual ~1 (x₀ fixed at 1e15, x₁ with coefficient 0.1, μ = 1e-6) the measured change is
  −281,250 where the exact change at A·x is −345,000: a gap of 6.4e4 against an allowance of 7.8e-7.
  Relative to the stored activities the measured change is exact (finding-free); relative to A·x it
  is off by about (|λ| + |r|/μ)·ulp(activity) per row and move.
- Smallest repair: `activity = lp.rowActivity(x)` at each round's end, before the multiplier update
  (one O(nnz) pass, 1/5 of a sweep's reads), then `resetRunningValue()`; and/or open choice 1's
  other reading (0 when 0 is in the box) for case (b).
- Test: `ReviewCRA01FindingTests.theKeptActivityStaysTheRowActivity` (fails: 4.4e-4 and 0.91
  against 1e-9).

### 2. Medium — rule L1 not met: the gate is asked once per sweep
`PenaltyCrash.swift:259-262`. L1 ("every loop that can run more than ~1 ms calls `gate.tick()`";
latency p99 50 ms / max 200 ms release, 200/800 ms debug). One sweep over 999,502 entries
(20,000 × 50,000, 20 a column) took 2.85 s and 3.53 s in debug (probe), and a deadline 50 ms into
the sweep was passed by 3.1 s to 6.9 s (three runs, load 11-20) before the sweep returned normally;
the stop is seen only by the next sweep's check. A `run` can therefore miss a time limit by one
whole sweep, which grows with nnz without bound. §5.15 itself says "the gate is checked once per
sweep", so the row is met and the package rule is not; release not timed (see below).
Smallest repair: `try await gate.tick()` before each `moveColumn` in `sweep` (a counter decrement;
`moveColumn` leaves a consistent state, so a throw between columns is safe), and amend §5.15.
Test: `aDeadlineThatPassesDuringASweepIsSeen` (fails: 3.1 s after the deadline, bound 0.8 s).

### 3. Medium (wording) — two false sentences in `proposedStep`'s doc
`PenaltyCrash.swift:122-123`: "H = 0 (no violated row in the column, or no row at all; then g =
c_j …)": H is asked of the computed Σa²/μ, which underflows to 0 with a violated row (an entry
1e-170; or entries of 1e-12 when ‖c‖∞ = 1e300 makes μ = 1e300); g ≠ c_j then, and the H = 0 branch
runs (no −g/0 is possible: confirmed). With c = 0 such a column never moves although its row is
violated. `:127`: "a row that changes side, or a multiplier that is not zero, makes the true change
another one": with every row on its side the change is exactly g·t + H·t²/2 whatever λ is
(`model_exact` carries λ; measured exactly in `aMultiplierAloneKeepsTheModelExact`). Reach: (a)
only at absurd scales; (b) misleads a reader about when the measurement matters.
Repair: say "H = 0 (no violated row, no row, or Σa²/μ below the smallest double)"; drop "or a
multiplier that is not zero" (or say: a row inside its range with λ ≠ 0 that leaves it).
Test: `theDocOfTheStepSaysWhenHIsZeroAndWhenTheModelIsExact` (2 issues while the sentences stand).

### 4. Low — `work` does not count the entries visited (open choice 2)
`PenaltyCrash.swift:196-209`, the group's note ("Work is counted in column entries visited") and
§5.15 ("about 30·nnz when no move is undone and 120·nnz at most", SPECIFICATION line 1388). The
read pass of `proposedStep` is not counted: a kept move visits 2 passes and counts 1; a run visits
60·nnz to 150·nnz and counts 30 to 120. §5.15's sentence is true of the counter, not of the
entries visited. The code's own doc says exactly what it counts, the rows' Done-when (CRA-01.5's
nnz..4·nnz, CRA-01.6's ≤ 120·nnz) are met, and nothing reads `work` as a limit: hence low.
Repair: count the read pass (bounds 2·nnz..5·nnz a sweep, `passes_with_reads`) or reword §5.15
and the note. Test: `theWorkCountsTheEntriesVisited` (fails: 1 against 2).

### 5. Low — CRA-01.7's 45 of 50 is not robust across seeds
Seeds 1..10 of `constructedSuite(count: 50)` (debug; seed 7 gives 46 in debug as in release): 48,
46, 48, **41**, 47, 47, 46, 49, 46, 46 (median 46.5, spread 41-49). Seed 4 is over on indices 7,
15, 17, 21, 23, 26, 36, 46, 47 (ratios 1.21-2.63). The row is met as worded (seed 7); the margin is
one instance. Test: `theFeasibilityCountHoldsOnAnotherSeed` (fails: 41 against 45). No repair
proposed (see judge point 6 for what holds them back).

### 6. Low — the undo is not exact when a column holds a row twice
`PenaltyCrash.swift:245-249`: the saved activities are written back in the order they were saved,
so with two entries of one row in a column the row is restored to the value between the two.
`SparseCSC.fromTriplets` merges duplicates; the memberwise `init` does not check (its doc says only
"sorted within a column"). One column, row stored as 1 + 1 (2x ≤ 1), cost −1, [0, 10]: both tries
undone, x stays 0, `activity` reads 15, A·x is 0. Repair: restore in reverse order
(`for p in range.reversed()`, slot counting down). Test: `anUndoRestoresARowHeldTwice`.

### 7. Low (wording; the author's own note, confirmed) — a test comment names the wrong residuals
`Tests/ZTronLPSimplexTests/PenaltyCrashTests.swift:183`: "the residuals 1e8, 1, −1e8"; the test
has 2²⁷ = 134,217,728, 1, 2²⁷, all positive. Test: `theCompensationTestNamesItsResiduals`.

## Judge first

1. **h and the bookkeeping.** Measured over every move of the whole schedule on 60 wide-scale LPs
   (free columns, range/equality/free rows, infinite ends, empty columns, fixed columns, costs
   1e-6..1e6; 28,380 moves): `value()` read anew never rose by more than the allowance (worst 0.56
   of 1e-12·(1 + |h|)); `x` in its box exactly and finite; the running value within 3.4e-10
   relative of `value()` (the drift only scales the allowance; a falling move is never refused for
   it, a rising one passes only if the running value is far larger than |h|). After an undo the
   activities are bit for bit (group test) except with duplicate entries (finding 6). `activity`
   vs `rowActivity(x)`: 1e-9 on the group's LPs, 4.4e-4 relative at wide scale, unbounded after a
   large transient (finding 1). A caller that changes λ or μ and forgets the reset gets the stale
   allowance and nothing else: a rise of 5e-12 kept at |stale h| = 1e6, refused after the reset
   (`aForgottenResetChangesOnlyTheAllowance`); `run` resets (mutant M12 killed).
2. **The measured change.** (r′ − r)(λ + (r′ + r)/2μ) = λ(r′ − r) + (r′² − r²)/2μ = φ(r′) − φ(r) for
   φ(r) = λr + r²/2μ, and φ(0) = 0 is the value inside the range, so it is exact for a row that
   stays, crosses, leaves or enters (exact on dyadic data in
   `theMeasuredChangeIsExactOnEverySide`). In doubles it is exact to rounding relative to the
   stored activities; relative to A·x it is off by the activity's rounding times |λ + r/μ|: 6.4e4
   against an allowance of 7.8e-7 at activities 1e15 (finding 1).
3. **Non-finite and extreme data.** Sound: no NaN in `x`, every point in its box, every run returns,
   on eight extreme LPs (entries 1e-170, 1e-160, 1e-155, 1e-154, 1e-150 with 1e200; bounds ±1e30;
   ‖c‖∞ = 1e300 and 1e-300). H underflowing to 0 with a violated row takes the H = 0 branch (no −g/0
   can happen: H > 0 is tested first); a Newton step of 1e320 is returned as 0; a move whose
   measurement overflows is undone (`twoProduct` of an infinity gives a NaN error term, so the
   compensated change is NaN and refused). Notes, not defects: an activity can become ±∞ on a free
   row (kept, A·x is ±∞ too); h can overflow to NaN, after which every move is refused and the
   crash returns where it stands; μ after six divisions of 1e300 is ~1e294 (fine).
4. **Open choices.** 1 (start at the nearer bound even when 0 is inside): to the letter of §5.15;
   sound in exact arithmetic, but it is what turns finding 1 from 1e-4 into a violation of 5 with a
   large finite bound; the other reading (0 when inside) costs nothing and avoids it — I would take
   it. 2 (`work` counts writes only): §5.15's sentence is true of the counter, not of the entries
   visited (finding 4). 3 (running value): sound; drift 3.4e-10 relative; the reset is needed after
   any outside change and `run` does it. 4 (0.5 as a constant): sound. 5 (update after the last
   round): sound, costs O(m + n), changes nothing returned. 6 (H = 0, preferred bound infinite →
   stay): sound; moving to the other bound would raise c·x; mutant M16 is equivalent (the
   non-finite guard returns 0). 7 (c₀ not in h): sound, a constant.
5. **Cancellation and limits.** One sweep at 999,502 nnz: 2.85-3.53 s in debug; the time limit can
   be missed by one sweep; L1 is not met (finding 2).
6. **Determinism and step 7.** No source of non-determinism in the code (index loops, no
   dictionary, no task); the group's tests pin bit for bit under 1 and 8 tasks. The count: see
   finding 5. What holds the four of seed 7 back is the number of sweeps, not the drop rule: with
   the row's 6 × 5 they drop 25, 1, 11, 25 of 1,155, 1,037, 808, 805 tried moves (≤ 3.1 %) and end
   at 1.61, 1.14, 1.05, 1.48 of the bound; with 6 × 20 they end at 0.135, 0.009, 0.004, 0.166 (all
   within); 10 rounds × 5 brings them to 0.61, 0.48, 0.24, 0.78; 12 × 5 to 0.40, 0.39, 0.11, 0.56
   (`theFourOfSevenAreHeldBackByTheSweeps`). So it is the schedule's sweep budget (coordinate
   descent not converged in 5 sweeps a round), not example (b)'s dropped half steps.

## Checked and found sound (with what ran)

- The start in the box, residual, `value()` compensation, the clipped Newton step, the H = 0 rule,
  the P5 examples: the group's 17 tests (green in the final run).
- Every allowance and box property at wide scale: `wideScaleMovesKeepTheAllowance`.
- The measured change on every side, exactly: `theMeasuredChangeIsExactOnEverySide`.
- λ ≠ 0 with the rows on their sides is the model exactly: `aMultiplierAloneKeepsTheModelExact`.
- Extreme data: `anUnderflowingCurvatureTakesTheFlatBranch`.
- The allowance is relative to the running h (both ways): `theAllowanceIsRelativeToTheRunningValue`.
- A forgotten reset changes the allowance only: `aForgottenResetChangesOnlyTheAllowance`.
- Seed 7 in debug gives 46 as in release; the four are held back by the sweeps:
  `theFourOfSevenAreHeldBackByTheSweeps`.

## Mutants (one-line changes of `PenaltyCrash.swift`; scratch/mutants/mutate.py, logs beside it)

| Mutant | Group's 17 tests | Review confirmations |
|---|---|---|
| M1 sign of g | killed (155 issues) | — |
| M2 H without 1/μ | killed (74) | — |
| M3 clip down to the upper bound | killed (46) | — |
| M4 undo restores x but not the activity | killed (86) | — |
| M5 half step kept without a second measurement | killed (45) | — |
| M6 multiplier update with the new μ | killed (95) | — |
| M7 `work` counted twice | killed (27) | — |
| M8 gate checked after the first move | killed (8) | — |
| M9 measured change without λ | killed (21) | — |
| M10 measured change without the cost term | killed (36) | — |
| M11 measured change over μ instead of 2μ | killed (27) | — |
| M12 no `resetRunningValue()` in `run` | killed (23) | — |
| M13 allowance absolute (1e-12) | **survived** | killed (4 issues: `theAllowanceIsRelativeToTheRunningValue`, `aForgottenResetChangesOnlyTheAllowance`) |
| M14 allowance relative to the change, not to h | **survived** | killed (4, same tests) |
| M15 target not clamped to the box | killed (2) | — |
| M16 H = 0 with c > 0 goes when either bound is finite | survived | survived: equivalent (the step is −∞ and the non-finite guard returns 0) |
| M17 a non-finite step returned unchecked | **survived** | killed (2: `anUnderflowingCurvatureTakesTheFlatBranch`) |
| M18 kept change not added to the running value | killed (22) | — |

Each mutant: applied from the original copy, the filter run, the original copied back, `cmp`
clean (review.log).

## Not checked

- Release: nothing run in release (the sweep latency in release, finding 2's size there, and the
  seeds 1-10 counts are debug numbers; seed 7's debug count equals the release one).
- The whole Simplex target and the other targets' tests (filters only).
- The Lean file (`lean/PenaltyCrash.lean`) was not recompiled; its REPORT was read.
- Crossed column or row bounds, NaN data (no row asks; the author lists them).
- Whether the point helps the primal simplex (CRA-02 / G7).
- HiGHS/Clp's Idiot crash was not read for open choice 1 (no source at hand in the review folder).
