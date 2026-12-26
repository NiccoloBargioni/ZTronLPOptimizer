# Review of step LU-04.2 (`eliminate`, first half), this step alone

Reviewer: Opus 5.6 (`claude-opus-5-6`). The row names Opus 5.5 · high; this session runs 5.6.
Tree: `MINE/tree` (frozen after step 5), debug builds only. Test file:
`tree/Tests/ZTronLPNumericsTests/ReviewLU04Step2Tests.swift`: one suite,
`ReviewLU04Step2ConfirmationTests`, 4 tests, green. There is no finding suite: nothing here
needs a red test. Output: `review.log`.

## Findings

**None.** The step does what its row says and `pivotRowSingleton` is unchanged. Two notes that
are not graded:

1. **Three orders the doc comments promise are not pinned by `SparseLUTests`** (a gap of the
   tests, not a defect of the code; mutants M1, M2, M19 below, all run). They are the order in
   which one pivot queues several rows, in `eliminate` and in `pivotRowSingleton`, and the order
   of the eta (the position's list, not ascending rows). They decide the order in
   which singletons are pivoted and the order inside an eta. I read no wrong factor out of any
   of the three; on a singular matrix the pivots themselves can change (the author's F3). My tests pin all three, so nothing more is owed.
2. **The row's own test compares two callers of one function.** `eliminate` and
   `pivotRowSingleton` both call `takePivot`, so
   `eliminationOnASingletonRowEqualsTheSingletonPivot` cannot see an error inside it by the
   comparison alone. The author's written-out pivots, multipliers and U rows can, and they do
   (M4 to M6 die). My comparison is against LU-02's body restated in the test.

## The questions of the brief

- **Is `pivotRowSingleton` the same function, state for state? Yes (ran).** Against the body of
  `kits/base-ZTronLPNumerics`, restated in the test: every stored field (by `Mirror`) and the
  order inside both queues, on every row of 120 random workspaces (400 in a first run, also
  equal), orders 2 to 9, after 0 to 3 elimination steps, at two floors, with stale and second
  names, shuffled lists, stored zeros and NaNs. Moving the queueing behind the loop is safe
  because a row enters an eta once, so its count is final at once.
  - One case differs: a row that holds the pivot's position **twice** (probe, not kept): it is
    in the eta twice, so a row left with one entry is queued twice where the old loop queued it
    once. The second is skipped as stale. No reader makes such a row: `fromTriplets` sums
    duplicates and both file readers use it (read).
  - The restated body calls today's `canBePivot`, so step 5's change (an infinity is refused)
    is outside this comparison.
- **Refusals: exactly `canBePivot` on an active entry (ran).** At every (row, position) of 40
  random workspaces, at the floors 0, the entry's own magnitude (accepted) and the next number
  above (refused). A refusal changes no stored field.
- **A row that holds the position twice (ran, probe not kept).** The first entry is the pivot
  and the other stays in the U row. Rows (0: 2, 0: 3, 1: 1), (0: 5, 1: 4) read as the matrix
  (5, 1), (5, 4): the multiplier is 5/2 where 5/5 is right, and the active entry is 1.5 where 3
  is right. So the factors are wrong there. It is not reachable from the readers (above); only
  a `SparseCSC` built by hand with a repeated row could do it. The author lists it as not
  checked. If LU-08 wants a guard, the place is `init(basic:lp:)`, not the step.
- **The kit after this step alone.** The doc comment says that the second half is not built and
  that the rows of the eta keep their other entries. Nothing in that kit's sources calls
  `eliminate` (grep), and its tests assert only the first half's records there (read).
- **Counts and queues (ran).** Recomputed from the entries after every step: right. Positions
  of the U row first, then rows of the eta, each left with exactly one entry; a count of 0 is
  not queued (M9, M10, M17 die).
- **The eta (ran).** Once for every other active row with an entry in j, and only those, in the
  order in which the list first names them; stale, second and inactive names give nothing. A
  stored zero gives the multiplier 0 or −0, which is pushed. The solves of §5.3 then subtract 0:
  harmless for finite numbers, one wasted term. No stored zero arises from the build or, since
  step 4, from an update.
- **"Value for value" on singletons (ran)**: `eliminate` equals `pivotRowSingleton` and
  `pivotPositionSingleton` in every stored field, on 400 random workspaces and later states.
- **The open choices of this step (2 and 3).** `Bool` with a `floor` is safe: `factorize` stops
  on a refusal instead of looping. Queueing at the end is needed, since step 4's drops change
  the counts; queueing inside the first half would queue on counts the fill then raises.
- **The row's "done when" is met** as worded. The tests of LU-01 to LU-03 in `SparseLUTests` are
  the same bytes in the five kits; I had no copy of the tests from before the group to compare.

- **The whole Numerics target after the restore** (`scratch/numerics-all.log`): 215 tests in 19
  suites, 10 issues, exactly the ten the brief lists as red on purpose (1 + 3 + 3 + 3).

## Mutants

One build with a switch read from the environment; each ran on `SparseLUTests` (74) and on my
suite. Switch 0 (no mutant) is green on both. Afterwards `SparseLU.swift` was put back:
`cmp` with `scratch/SparseLU.swift` and with the step 5 kit is identical, and `Constants.swift`
was never edited. Logs: `scratch/mut/g<n>.log` (group), `r<n>.log` (mine).

| # | Mutant (all ran) | `SparseLUTests` | Mine |
|---|---|---|---|
| M1 | `eliminate` queues the rows of the eta in reverse | **survived** | killed |
| M2 | `pivotRowSingleton` queues them in reverse | **survived** | killed |
| M3 | a stale name ends the walk (`break` for `continue`) | killed | killed |
| M4 | `colCount[p]` not lowered per row of the eta | killed | killed |
| M5 | `colCount` lowered at the pivot's position only | killed | killed |
| M6 | multiplier as `a · (1 / v)` | killed | killed |
| M7 | positions queued in reverse | killed | killed |
| M8 | `positionActive` dropped where positions are queued | survived (equivalent: the pivot's count is 0) | survived |
| M9 | `eliminate` queues rows at `rowCount <= 1` | killed | killed |
| M10 | `pivotRowSingleton` queues rows at `rowCount <= 1` | killed | killed |
| M11 | `rowActive` dropped in the walk | killed (hand-set flag) | survived (equivalent by the invariant) |
| M12 | swap-remove in the rows of the eta | killed | killed |
| M13 | a multiplier of 0 not pushed | killed | killed |
| M14 | `eliminate` ignores the floor | killed | killed |
| M16 | `positionActive` guard dropped | killed (hand-set flag) | survived (equivalent by the invariant) |
| M17 | `eliminate` queues positions at `colCount <= 1` | killed | killed |
| M18 | the pivot row's `rowCount` not set to 0 | killed | killed |
| M19 | the eta in ascending row order, not the list's | **survived** | killed |
| M20 | the U row sorted by position | killed | killed |
| M21 | the U row without its pivot | killed | killed |
| M22 | `rowActive` guard dropped | killed (hand-set flag) | survived (equivalent by the invariant) |

There is no M15.

## For other steps (one line each, no test)

- For step 5: `factorize` can return m with a NaN in U: rows (0: 1, 1: NaN), (1: 2) and rows
  (0: 1), (0: NaN, 1: 2) both give 2 of 2 (ran). Its comment says "m when B is factored" and
  gives non-finite entries as a cause of fewer than m; these two show that it is not
  always so. The model's coefficients are checked finite at compile, so it needs
  an overflow.
- For step 5: the refusal list in the comment of `eliminate` (stored zero, NaN, below the floor)
  does not name the infinity that `canBePivot` has refused since that step.

## Not checked

- `verification/lean/SparseLUElimination.lean` is **not in my tree** (nor in the other step
  trees), though the brief says it is. The labels E1 to E8 were compared with the brief's
  summary only.
- No release build, no timing, no order above 9 in my own matrices (the group's tests go to 160).
- The cost of `takePivot` on long rows (search and shift) is the review of LU-02's finding, not
  measured again.
- Arguments out of range (they trap), a NaN or negative floor, infinite entries.
- F1 to F3 of the author: none falls in this step's code; neither confirmed nor corrected.
