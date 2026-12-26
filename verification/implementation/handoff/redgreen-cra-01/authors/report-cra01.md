# CRA-01, steps 1 to 6: the author's report

Package: `S/pkg` (S = /private/tmp/claude-501/s/642156962994/scratchpad/cra01). Times are UTC,
2026-12-22. Before the first step: `swift build --build-tests` of the untouched copy, 220 s
(load average 28: other builds on the machine), clean; lint baseline 9 lines
(`S/logs/lint-base.log`), none in the Simplex sources.

The filter is `swift test --filter ZTronLPSimplexTests.PenaltyCrashTests`; `swift test` builds
every test target before it runs, so each green run is also the clean `--build-tests` build
(the logs hold "Build complete" and no warning in the two files).

## CRA-01.1 (06:44:14 → 06:47:30, 3 min 16 s; of it 154 s of build)

- Tests first, against a stub (x = NaN, mu = 0, work = −1): `S/logs/CRA-01.1-red.log`, 3 tests
  red, 166 issues. Then the code: `S/logs/CRA-01.1-green.log`, 3 tests green.
  - `theStartPointIsInsideTheBox` (the row's): 20 random LPs (`CrashLPs.random`: 3–12 rows,
    4–16 columns, columns free / one bound with 0 inside and outside / box around 0 / box on
    either side / an empty column; rows ≤, ≥, range, equality, free): every value in its
    bounds, every value the start the row words, `activity == lp.rowActivity(x)` (array
    equality), λ = 0, `mu ≥ 1` and `mu == max(1, max|c|)`, `work == 0`.
  - `theStartIsTheBoundNearerZero`: 12 columns one by one (P7's five and seven more).
  - `theCostsAreReadInMinimizationForm`: the same `c` with `sense: .maximize` gives the same μ.
- Built: `struct PenaltyCrash` (internal; `lp`, `x`, `activity`, `lambda`, `mu`, `work`, all
  internal `var`s so that a test can set a multiplier), `init(lp:)`,
  `static startValue(lower:upper:)`.
- What the row leaves open, and what was built:
  - "Costs in minimization form": `CompiledLP.c` IS the minimization form (a maximization is
    stored negated; `sense` is kept for reporting only). The crash reads `lp.c` as it is and
    keeps no copy. The objective constant `c0` is not in h (the row's formula has none).
  - The start, to the letter (P7): two finite bounds: the one nearer zero, also when 0 is
    strictly inside ([−2, 3] starts at −2); a tie: the lower; one finite bound: that bound,
    also when 0 is inside ([−5, ∞) starts at −5) and when 0 is outside; free: 0.
    **Open choice 1**: the other reading is 0 whenever 0 is in the box.
  - Not handled (no row asks): crossed column bounds (the rule then gives a point outside),
    a NaN bound, a NaN or infinite cost (a NaN cost is ignored by the max; an infinite one
    makes μ infinite).
- Lint: nothing new. Kit: `S/kits/CRA-01.1` (2 files).

## CRA-01.2 (06:48:16 → 06:49:25, 1 min 9 s; builds 20 s and 5 s)

- Tests first, against a stub (both functions return NaN): `S/logs/CRA-01.2-red.log`: the 2
  new tests red (21 issues), the 3 of step 1 green. Then the code: `-green.log`, 5 green.
  - `theResidualIsTheSignedDistance` (the row's): range [1, 3] at 0, 1, 3, 5 (and 2) gives
    −1, 0, 0, 2 (0), compared exactly; rows with one infinite end and with none (no residual
    on an infinite side, at ±1e300); an equality 2 = 2 at 1, 2, 4.5; `value()` on the 2 × 2 LP
    A = [1 2; 3 −1], c = (2, −3), x = (1, 2), rows a₀ ≤ 3 and a₁ ≥ 4: by hand −4 + 13/6 at
    the start (λ = 0, μ = 3) and 3.125 with λ = (1/2, −3/2), μ = 4, both to 1e-12; a row
    inside its range with multiplier 5 adds nothing.
  - `theValueIsSummedWithCompensation`: cᵀx = 1e16 + 1 − 1e16 gives exactly 1 (a plain sum
    gives 0), and squares 2⁵⁴ + 1 + 2⁵⁴ against a cost term −2⁵⁵ give exactly 1.
- Built: `residual(_:)`, `value()`.
- What the row leaves open:
  - An infinite end gives no residual on its side (P1); `rl == ru`: the signed distance to
    the one value. The upper end is asked first: with crossed row bounds (not a case any row
    names) a row that is above `ru` and below `rl` reads as above. A NaN activity reads as 0.
  - "Compensated sums": the package's own `CompensatedSum` (ZTronLPNumerics/DoubleDouble.swift,
    `twoSum` and `twoProduct` inside it), one sum for the whole of h; no third implementation.
    The term of a row is `λ·r + r·(r/2μ)`: the division `r/2μ` rounds once a row. (The plan
    was to sum the squares apart and divide that sum by 2μ; reading the red test's second
    half while writing the code showed that this rounds the sum's low part away, so it was
    never built.)
  - `value()` reads `activity`, it does not multiply A·x: O(n + m), not O(nnz).
  - Not checked: a value that is not finite (an overflowing product leaves NaN in the
    compensated sum, as `CompensatedSum` does everywhere).
- Lint: nothing new. Kit: `S/kits/CRA-01.2` (2 files).

## CRA-01.3 (06:50:10 → 06:51:51, 1 min 41 s; builds 20, 22 and 6 s)

- Tests first, against a stub (returns NaN): `S/logs/CRA-01.3-red.log`: the new test red (403
  issues in all), the 5 before it green. Then the code: the first run with the code had ONE
  issue left, a mistake of the test, not of the code: the test gave the column the bounds
  [1/4, 1] and expected it at 1, where the start rule puts it at 1/4 (the bound nearer zero).
  The test now sets `x = (1, 2)` and `activity` itself. `-green.log` is the second run, 6 green
  (the run with the one issue was overwritten by it).
  - `theStepIsTheClippedNewtonStep` (the row's): one violated row (2 × 2, λ₀ = 1/4, μ = 2, a
    row inside its range with multiplier 7 that must not count): g = 3, H = 2, step −3/2 to
    1e-12; the same with the lower bound 1/4: exactly −3/4; a column on the bound it would
    pass: 0; upwards 5, clipped to 2, with an infinite upper bound 5; H = 0: cost > 0 to the
    finite lower bound (−5), cost < 0 to the finite upper bound (5), there already: 0, cost 0:
    0, the preferred bound infinite: 0, a free column: 0 (three costs); an empty column goes by
    its cost; then 20 random LPs with random multipliers and μ: every column's step against g
    and H computed apart from `rowActivity`, to 1e-12 relative, and inside `[xl − x, xu − x]`.
- Built: `proposedStep(_:)`, private `clipped(_:column:)`.
- What the row leaves open:
  - "else 0" is a step of 0. A column with `c_j > 0` and an infinite lower bound stays (also
    when its upper bound is finite); `c_j < 0` with an infinite upper bound stays; `c_j = 0`
    stays.
  - H > 0 is asked of the computed `Σa²/μ`: when that underflows to 0 with a violated row in
    the column, the H = 0 rule is taken although g ≠ c_j. Not tested (it needs entries near
    1e-160).
  - A step that is not finite (NaN, or ±∞ with no bound on that side) is returned as 0.
  - g and H are plain sums (the row asks compensation of `value()` only).
- Lint: nothing new. Kit: `S/kits/CRA-01.3` (2 files).

## CRA-01.4 (06:53:05 → 06:56:37, 3 min 32 s; builds 48 s and 83 s)

- Tests first, against a stub (`moveColumn` does nothing, the running value is NaN):
  `S/logs/CRA-01.4-red.log`: the 3 new tests red (59 issues), the 6 before green. Then the
  code: `-green.log`, 9 green.
  - `aMoveNeverRaisesH` (the row's): 20 random LPs × 100 moves of a random column = 2,000
    moves; at moves 34 and 67 of each LP the test updates the multipliers and μ as a round's
    end does, so that two thirds of the moves run with multipliers that are not zero. After
    EVERY move: `value()` after − `value()` before ≤ 1e-9·(1 + |before|); the running value
    equals `value()` to 1e-9·(1 + |value|); the column is in its box; `work` grew by 1, 3 or
    4 times the column's entries; a dropped move left `x` and `activity` bit for bit;
    `activity` equals `lp.rowActivity(x)` to 1e-9·(1 + |activity|) in every row. The run
    prints: 2,000 moves: 1,955 kept (or of step 0), 11 kept at half, 34 dropped.
  - `aMoveThatRaisesHIsUndoneAndTriedAtHalf`: P5 (a) and (b) to the letter (c = −1, [0, 10],
    row x ≤ 1: the column stays at 0, `activity == [0]`, work 4: the rule's own limit, x = 1
    would give −1); upper bound 4: full undone, half kept (x = 2, h = −1.5, work 3); upper
    bound 3: kept (x = 3, h = −1, work 1); a column of step 0: work 1. All exact.
  - `aNewtonStepThatRaisesHIsUndone`: P5 (c), both: the row 0 ≤ x ≤ 1 crossed from x = 2
    (λ = 10, μ = 1, c = −8: step −3, h −5.5 → −1.5, at half −4: both undone, work 4), and the
    row 2x ≤ −2 that held and is left (step 1, h 0.5 → 2, at half 0.625: both undone, work
    8); the same column with the second row out of the way: kept (x = 0, h = 0, work 2).
- Built: `moveColumn(_:)`, private `tryStep(_:column:)`, `runningValue`,
  `resetRunningValue()`, two stored properties (`running`, a `CompensatedSum`; `saved`, the
  activities of one column before a step, as long as the longest column), the statics
  `riseAllowance` and `retryFactor`; in `Constants.swift` `penaltyCrashRiseAllowance = 1e-12`
  and `penaltyCrashRetryFactor = 0.5`, each with where it comes from.
- What the row leaves open, and what was built:
  - **How the change of h is summed.** Along the column only: the cost term `c_j·t` and, for
    each row of the column, `(r′ − r)·(λ + (r′ + r)/2μ)` with r, r′ the residual before and
    after (that is `λ(r′ − r) + (r′² − r²)/2μ`), in a `CompensatedSum`. Every row of the
    column is measured, whichever side it ends on: it is the true change, not the model's
    (P5). The test compares it with the difference of two `value()` calls.
  - **Which h the allowance reads.** A running value (compensated): `value()` once in `init`
    and at each `resetRunningValue()`, plus the measured change of every kept move. The
    CHANGE alone is compared with `1e-12·(1 + |running value|)`; no move calls `value()`.
    `resetRunningValue()` (not in the row) has to follow a change of λ or μ: `run` will call
    it; a caller that sets `lambda` by hand and does not call it gets an allowance from the
    old |h|, and nothing else.
  - **What `t` is.** The column goes to `x_j + step` held in its bounds (so it is in the box
    in doubles too), and what is applied to the rows and the cost is `that − x_j`. When that
    is 0 (a step below the spacing of the doubles at `x_j`) the step counts one pass and is
    kept as it is.
  - **Undo is exact.** The activities of the column's rows are saved in the pass that
    changes them and written back; subtracting `a·t` again would not give the old bits.
  - **`work`.** Counted: the passes over the column that write `activity`: apply (1), undo
    (2), apply half (3), undo (4): 1 when kept, 3 when the half is kept, 4 when dropped
    (P8). A column whose step is 0 counts ONE pass (so that a sweep is "at least nnz").
    NOT counted: the pass of `proposedStep` that reads the column for g and H. **The real
    number of passes over a column is 2, 4 or 5 (1 for a step of 0)**: `work` understates
    the entries read by up to a factor 2 (the rows' "30·nnz … 120·nnz" are 60·nnz … 150·nnz
    really). **Open choice 2**: count the reading pass too (then the rows' bounds become
    2·nnz and 5·nnz a sweep, `passes_with_reads`).
  - A change of h that is NaN undoes the step.
- Not checked: overflow (an activity that becomes infinite); the cost of two `residual`
  calls an entry; no timing.
- Lint: nothing new (the literal 1e-12 and 0.5 stand in `Constants.swift`). Kit:
  `S/kits/CRA-01.4` (3 files).

## CRA-01.5 (06:57:02 → 06:58:30, 1 min 28 s; builds 44 s and 8 s)

- Tests first, against a stub (an empty `sweep`): `S/logs/CRA-01.5-red.log`: the 2 new tests
  red (605 issues in all), the 9 before green. Then the code: `-green.log`, 11 green.
  - `aSweepVisitsEveryColumnOnce` (the row's): 20 random LPs × 6 sweeps (multipliers updated
    by the test after the third): `value()` after ≤ before + 1e-9·(1 + |before|); `work` grew
    by at least nnz and at most 4·nnz; `gate.checks` grew by exactly 1; and `x`, `activity`,
    `work` are bit for bit those of a copy on which the test called `moveColumn(0 … n−1)`
    itself (every column once, in index order).
  - `aStoppedSweepMovesNothing`: a gate whose stop flag is set throws `.cancelled`, a gate
    whose deadline has passed throws `.deadline`; `x`, `activity` are the start's and `work`
    is 0; the same sweep with an open gate does move (so the check can fail).
- Built: `sweep(gate:)`.
- What the row leaves open: nothing in the wording. To say: the gate is asked once a sweep
  and never between the columns, as §5.15 has it, so a stop is seen after at most one sweep
  (up to 5 passes over the matrix: the reading pass and at most 4 counted ones); on a large
  model that is the cancellation latency of the crash. Not measured.
- A test's `WorkGate` stop flag: `gate.stopFlag = flag` after `flag.set()` (`StopFlag` of
  ZTronLPNumerics), as the package's other tests do.
- Lint: nothing new. Kit: `S/kits/CRA-01.5` (3 files).

## CRA-01.6 (06:59:15 → 07:01:10, 1 min 55 s; builds 16, 4 and 42 s)

- Tests first, against a stub (`rounds` = `sweepsPerRound` = 0, `run` returns the start):
  `S/logs/CRA-01.6-red.log`: the 3 new tests red (189 issues), the 11 before green. (A first
  red run had a stub that returned `[]`; the test's `guard` then skipped most of its
  expectations, 49 issues: the stub was changed to return `x` and the red run repeated, so
  that the red is seen in full; the log is the second run.) Then the code: `-green.log`,
  14 green.
  - `theScheduleIsSixRoundsOfFiveSweeps` (the row's): `rounds == 6`, `sweepsPerRound == 5`;
    on 20 random LPs: the point returned is `x`; the final `mu` equals the first × 1e-6
    within 1e-12 RELATIVE (six divisions by 10 in doubles are not that product exactly, P6);
    `30·nnz ≤ work ≤ 120·nnz`; the gate was checked 30 times; every column in its bounds
    (exactly); `activity` equals `rowActivity(x)` to 1e-9 relative. Then the schedule made by
    hand from `sweep` (6 × 5 sweeps, after each round `λ_i += r_i/μ` with that round's μ, then
    `μ /= 10`): within each round `value()` after a sweep ≤ `value()` before it +
    1e-9·(1 + |before|); and `run` ends on the same bits: `x`, `lambda`, `mu`, `work`,
    `activity`, the running value.
  - `theMultipliersGrowByTheResidualOverMu`: one column in [0, 2] in the row x ≥ 5: the point
    is [2], λ ends at −333,333 (to 1e-9 relative), μ at 1e-6, `work == 30` (30·nnz, no move
    undone).
  - `aStoppedRunMovesNothing`: a set stop flag: `.cancelled`, `x`, `mu` the start's, work 0;
    an LP with no column and no row runs (30 checks, the point `[]`).
- Built: `run(gate:)`, the statics `rounds`, `sweepsPerRound`, `shrink`; in `Constants.swift`
  `penaltyCrashRounds = 6`, `penaltyCrashSweepsPerRound = 5`, `penaltyCrashShrink = 10`.
- What the row leaves open:
  - "After each round": after the LAST round too (the row's test wants the final μ to be the
    first × 1e-6: six divisions). That last update costs one pass over the rows and changes
    nothing in the point returned.
  - A row inside its range keeps its multiplier (r = 0), P6.
  - "Does not rise from sweep to sweep": compared is `value()` after a sweep with `value()`
    before it, with 1e-9·(1 + |before|) of room; what can be claimed is k·1e-12·(1 + B) for
    the k ≤ n moves kept in the sweep (P5, `runTol_bound`). From the end of one round to the
    start of the next h is another function (new λ, μ): nothing is compared across it.
  - A stop: `run` throws and returns no point; the state stays where the last finished sweep
    left it. What CRA-02.1 does with a stop is its own.
- Lint: nothing new. Kit: `S/kits/CRA-01.6` (3 files). No `STUB` left in the source.

## The state at the end

- `S/pkg` differs from `S/base` in three files, the three of kit CRA-01.6:
  `Sources/ZTronLPSimplex/PenaltyCrash.swift` (new, 299 lines),
  `Tests/ZTronLPSimplexTests/PenaltyCrashTests.swift` (new, 625 lines, 14 tests),
  `Sources/ZTronLPSimplex/Constants.swift` (five constants added at the end).
- The type is internal and nothing calls it. No engine, no other source file changed.
- Determinism: no dictionary, no set, no randomness, no task, no dependence on the thread
  count; every loop is over an index range.
- What CRA-02 will use: `PenaltyCrash(lp:)`, `run(gate:) async throws(StopSignal) -> [Double]`
  (a point of `lp.n` values inside the column bounds, in the space of the `lp` given).

## Open choices (each built as the nearest reading of the row)

1. **The start (row 1, P7).** Built to the letter: the bound nearer zero even when 0 is
   strictly inside the box, the finite bound of a one-sided column even when 0 is inside.
   The other reading: 0 whenever 0 is in the box.
2. **What `work` counts (row 4, P8).** Built: the passes that write `activity` (1, 3 or 4 a
   column), one pass for a column that does not move; the pass that reads the column for g
   and H is not counted. Real passes: 2, 4 or 5 (1 for a step of 0). The other reading:
   count the reading pass, and the rows' bounds become 2·nnz to 5·nnz a sweep.
3. **The running value (row 4).** Built: a compensated running value gives the allowance;
   the change alone is compared; `resetRunningValue()` (a member the row does not name)
   follows every change of λ, μ. The other way: `value()` before every move, O(n + m) a move.
4. **The half step's constant (D14).** `0.5` is in `Constants.swift` as
   `penaltyCrashRetryFactor`, a fifth constant beside the four the brief names.
5. **The last round's update (row 6).** Made (the row's test asks the final μ); it does
   nothing for the point.
6. **H = 0 with the preferred bound infinite (row 3).** The column stays, also when its other
   bound is finite.
7. **`c0` (row 1, 2).** Not in h.

## Findings

None in code that is not these steps': no `PenaltyCrashFindingTests.swift` was written.

To tell, about the design (not defects of the code):
- §5.15's "so that h never rises between two updates of λ" holds up to the allowance of row 4
  only: k kept moves may raise h by k·1e-12·(1 + B).
- `work` understates the entries read by up to a factor 2 (open choice 2).
- The rule "half once, then drop" leaves a column where a smaller step would lower h (P5 (b),
  pinned by `aMoveThatRaisesHIsUndoneAndTriedAtHalf`).
- On the 2,000 random moves 45 were undone (11 kept at half, 34 dropped): 2.25 %.
- A wording slip in a test comment of step 2 (`theValueIsSummedWithCompensation`: "the
  residuals 1e8, 1, −1e8" where the test has 2²⁷, 1, 2²⁷), left as it is in the kits.

## Not checked

- CRA-01.7's questions: whether the point approaches feasibility on `constructedSuite`, and
  bit-for-bit determinism of two runs (the code has no source of non-determinism; no test of
  it here).
- Any run in release; any timing; any large model (the cost of two `residual` calls an entry
  and of the array accesses through `lp.a`).
- The whole Simplex test target and the other targets' tests (the filter alone was run, as
  the brief says); the build of all test targets is clean.
- Values that are not finite: an infinite or NaN cost, bound or activity; crossed bounds of a
  column or a row; H underflowing to 0.
- The cancellation latency of one sweep on a large model.
- Whether the point helps the primal simplex at all (G7's measurement).
- No review, no mutation run (as the brief says).

## Red and green, in one line

Every one of the 14 tests was red against its step's stub before its code (the red logs name
them); none was green before the code, so there is no confirmation to name. One test was
wrong itself when first run with the code (step 3, the start of a column with bounds
[1/4, 1]); it was corrected in the test, the code was not changed for it.
