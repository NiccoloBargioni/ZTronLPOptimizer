# Review of step PRE-16.1 (`mergedBounds`), Opus 5.5 at high effort, 2026-12-14

Saved by the session from the reviewer's final message (a sub-agent cannot write here).
Cost as the task notification gives it: 93,448 tokens, 19 tool calls, 3,508,361 ms of wall
clock (58 minutes on a machine that slept in between and was building four other copies of
the package; the reviewer stopped at its own 15-minute mark of work). What a reviewer
reports is not the owner's word.

**Count: no findings (0 critical, 0 high, 0 medium, 0 low); 4 test gaps (2 shown red under
their mutant, 2 not run); 1 wording note. The step can stand.**

## What the session ran

- `swift test --filter "ReviewPRE161GapTests|mergedBoundsMatchHandComputation"` in the
  checkout at the state after step 16.1: 5 tests in 2 suites passed
  (`logs/session-gap-run.log`). The gap suite is in
  `Tests/ZTronLPCoreTests/ReviewPRE161GapTests.swift`, unchanged from the reviewer's file.
- Read: the reviewer's log `logs/gap-runs.log` (clean: 5 tests pass; mutant M1: 3 issues in
  `aRatioThatIsNotFiniteIsNoRangeEvenWhenBothColumnsAreFree`; mutant M2: 2 issues in
  `aKeptColumnWithAnUpperBoundOfMinusInfinityOrNaNIsNoRange`) and `logs/search.out.txt`
  (300,000 cases, 34,290 nil, 0 NaN ends, 0 values `fl(x_j + λ·x_k)` outside the range,
  531,079 exact values outside, worst relative miss 7.35e-13).
- **Not run by the session:** the mutants (M1 and M2 are the reviewer's runs; M3 and M4
  were run by nobody: their gap tests pass on the code, and that they fail under their
  mutants is the reviewer's reading); the reviewer's search (Python doubles).
- The wording note: the doc comment of the static `mergedBounds` names
  `Presolve.splitMergedColumn`, which does not exist at step 16.1. It exists from step 16.2
  on and calls this function (kit 16.5: `Presolve.swift`, three calls of
  `PresolveWorkspace.mergedBounds`); nothing to correct once step 2 is applied.

## The reviewer's report

**Wording note (not a finding).** The doc comment of the static `mergedBounds` in
`PresolveRules+DuplicateColumns.swift` says "`Presolve.splitMergedColumn` computes the
range again ... through this function". No such function exists at this step. It describes
a later step.

**Confirmations**

- Which sign of λ picks which bound of x_k (read, and covered by the existing test): the
  code uses x_k's lower bound for z's lower end when λ > 0 and x_k's upper bound when
  λ < 0, and the other way round for the upper end. This is the row's formula and matches
  Lean statement 1 (`merged_lower_pos`, `merged_upper_pos`, `merged_lower_neg`,
  `merged_upper_neg`). The existing test sets λ = ±2 on the same boxes, so a mutant that
  ignores the sign is caught.
- Infinite ends (read, and by the search): an end is infinite exactly when one of its two
  composing bounds is. It is then written as ±∞ with no arithmetic, so −∞ + ∞ and 0·∞ never
  arise. λ = 0 or λ not finite returns nil.
- NaN: no end ever came out NaN in the search (0 of 265,710 non-nil results). A NaN bound
  returns nil through the comparisons, and a NaN ratio through `isFinite`.
- Overflow (covered by the existing test): a finite end that overflows returns nil.
- Negative zero (read): −0 comes out only from −0 + (−0). It compares equal to 0.
- Fixed columns and huge or tiny λ were in the search: λ from 1e-310 to 1e301, and 10% of
  boxes fixed per column. λ·x_k underflowing to 0 stays within one rounding.
- Search, 300,000 random cases (`logs/search.py`, output in `logs/search.out.txt`): both
  signs of λ, each of the four bounds infinite at a rate of 15%, magnitudes up to 1e307.
  34,290 cases returned nil. The computed range never excludes `fl(x_j + λ·x_k)` at any
  corner or interior point (0 cases): rounding is monotone, and Swift does not fuse the
  multiply-add. The exact value of x_j + λ·x_k lay outside the computed range 531,079
  times: the "not rounded outward" the row states. Worst absolute miss 1.8e292, on terms of
  about 1e308; worst miss relative to the end 7.35e-13, from cancellation (a rounding unit
  of the larger term). The lower end was never above the upper end. This does not matter at
  this step, since there are no callers; whether it matters is for 16.2 and 16.3.
- Compared with Lean statement 1 (read): the Lean proves the exact-rational range and the
  absence of an end. The code adds the doubles, nil on overflow, and the guards; the doc
  comment says so.
- The one place the range is computed: at this step yes, and it has no callers.
- The row as amended: everything it asks is built. Its named test covers the four named
  pairs and more (overflow on each end, overflow of the product, the working bounds read
  after `setBounds`, nil for λ = 0, NaN or ∞). It passed in every run.
- Callers who do not name `.duplicateColumns` (read): the step changes nothing for them.
  The diff only adds code and the new function has no caller.

**Gaps: mutants the row's test misses.** Tests in `gaps/ReviewPRE161GapTests.swift`.

- M1, `mutants/M1-no-ratio-isFinite.diff`: drops `ratio.isFinite` from the guard. With both
  columns free and λ = +∞, −∞ or NaN it returns (−∞, +∞) instead of nil. The existing test
  missed it; the gap test `aRatioThatIsNotFiniteIsNoRangeEvenWhenBothColumnsAreFree` failed
  with 3 issues.
- M2, `mutants/M2-no-keptUpper-guard.diff`: drops the `keptUpper > -∞` guard. The existing
  test missed it; the gap test `aKeptColumnWithAnUpperBoundOfMinusInfinityOrNaNIsNoRange`
  failed with 2 issues.
- M3, `mutants/M3-no-removedUpper-guard.diff`, and M4,
  `mutants/M4-keptLower-le-infinity.diff`: **not run** (stopped at the 15-minute limit
  while M3 was building). Their gap tests
  (`aRemovedColumnWithAnUpperBoundOfMinusInfinityOrNaNIsNoRange`,
  `aKeptColumnWithALowerBoundOfPlusInfinityIsNoRange`) pass on the clean code. The
  reviewer's reading is that the existing test misses both mutants and each gap test fails
  under its own; not measured.
- Equivalent mutant, not built: `ratio > 0` made `>=` (the guard already excludes λ = 0).

**Not checked by the reviewer:** the M3 and M4 runs; the search was in Python doubles, not
in the Swift build; mutants of the `isFinite` checks on the composing bounds and of the
overflow guards (by reading, the existing test catches those); the full `PresolveTests`
suite; steps 16.2 to 16.5; `Scripts/lint.sh` on the gap file.
