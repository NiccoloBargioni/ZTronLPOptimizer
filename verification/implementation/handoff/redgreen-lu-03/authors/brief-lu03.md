# Brief: group LU-03 (the pivot search with a threshold, of the sparse LU factorization), steps 1 to 5

You are the author of five steps (LU-03.1 to LU-03.5, all "Fable 5.2 · high") of a Swift 6
LP/MILP solver package. The lane builds a sparse LU factorization of the simplex basis
(`SparseLU`, design §5.2 to §5.7). Group LU-01 built the active matrix
(`SparseLU.Workspace`), group LU-02 the singleton pivots (`pivots`, `rowActive`,
`positionActive`, the etas and U rows, the queues, `runSingletons()`); this group adds
the choice of a pivot in the nucleus: Markowitz count among the four sparsest positions,
with threshold pivoting (§5.2, "Phase 2"). The elimination (LU-04) is the next group:
build none of it; `choosePivot` only returns a row and a position.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/lu03`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (its `Sources` and
  `Tests` are the repository's as of now; built in debug; a copy of your own: other
  agents build other copies at the same time, so a build can be slower than usual; note
  it, it does not count against a step's clock). `S/base` is the copy `snap.sh` compares
  with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there; design §5.2 "The factorization" and what follows to §5.7;
  the rows in §12 under "##### LU-03"; read also the rows of LU-04 so that what you build
  is what it will call, without building any of it; the reports of the groups before are
  `/private/tmp/claude-501/s/642156962994/scratchpad/lu01/authors/report-lu01.md` and
  `/private/tmp/claude-501/s/642156962994/scratchpad/lu02/authors/report-lu02.md` (and
  `report-lu02.6.md` beside it, if it is there): read their open choices, they are the
  layout and the invariants you build on, above all how a removed entry is represented
  (at once or lazily) and what `rowCount`, `colCount` count). No git command that
  changes anything. No downloads. Do not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh LU-03.k`. Finish a
  step before you start the next.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/LU-03.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPNumerics/SparseLU.swift` and
  `Tests/ZTronLPNumericsTests/SparseLUTests.swift` (suite `SparseLUTests`; if the file
  grows past what the lint allows for a file, continue in
  `SparseLUTests+PivotSearch.swift` as an extension of the same suite). Command:
  `cd PKG && swift test --filter ZTronLPNumericsTests.SparseLUTests`; at each kit that
  filter passes in full. Before step 1 run the whole Numerics target
  (`--filter ZTronLPNumericsTests`, log `S/logs/numerics-before.log`) and list its failing
  names with `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`
  into `S/logs/numerics-names-before.txt` (names in it fail on purpose: findings kept
  red); run it again after step 5 (`S/logs/numerics-after.log`) and compare: the same
  names, and nothing of yours among them.
- The test helpers the rows name are in `Tests/ZTronLPNumericsTests/Support.swift`:
  `matrixLP(rows:groups:density:seed:)`, `mixedBasis(_:structural:seed:)`,
  `basisMatrix(_:_:)` (the dense columns `basic` of [A −I]: a logical column n + i is the
  single entry −1 in row i). "The `mixedBasis` cases" are the ones
  `BasisFactorizationTests.swift` uses (sizes, densities, the structural shares 1.0, 0.7,
  0.4, 0.1, the seeds): read that file and take the same family, so that later groups
  compare on the same bases.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a numeric literal as a tuning constant may stand only in a file named
  `Constants.swift` (`Sources/ZTronLPNumerics/Constants.swift`; tests are exempt). The
  −1 of a logical column is the model's convention, not a tuning constant.
- **Nothing existing changes:** no other file of `Sources` is touched (a tuning constant
  goes to `Sources/ZTronLPNumerics/Constants.swift`); `SparseLU` is not used by any
  engine yet; LU-01's tests stay green as they are.
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The lane's proofs for this group are in
  `verification/lean/SparseLUElimination.lean` (the section "What the proofs settle" at
  the end of this brief).
- Points the rows leave open (build the nearest reading, list each as an open choice):
  - Row 1: "in one scan": one pass over the positions, no sort of all of them; fewer than
    four active positions returns those there are; a position with count 0 that is still
    active (can it exist? after LU-02 a position whose rows were all pivoted is either
    pivoted or has no active entry): say what the scan does with it (it is not a
    candidate: it can never be pivoted; row 5's `nil` covers "none is left").
  - Row 2: `columnMax` over the ACTIVE rows of the position, skipping what LU-02 left
    stale in `positionRows`; `entry(row:position:)` is `nil` for an absent or dropped
    entry and for an inactive row or position (say which).
  - Row 3: the threshold test is `abs(value) >= pivotThreshold * columnMax` (the largest
    entry always passes: E6); `rowCount` and `colCount` are the active counts; the
    Markowitz count `(rowCount − 1)·(colCount − 1)` in `Int` (no overflow at m ≤ 2³¹).
    The default 0.1 goes to `Constants.swift` (D14) with a comment naming §5.2.
  - Row 4: the ties, in this order: smaller Markowitz count; then larger magnitude; then
    lower row; and if two candidates in different positions tie on all three (same
    count, same magnitude, same row cannot be: one row, two positions) say what decides
    (the lower position) and test it.
  - Row 5: `singularityTolerance·largest` with `largest` the workspace's (of B, fixed at
    the build: §5.2); a position below it is not a candidate even when it is the
    sparsest (then fewer than four candidates are looked at, or the scan goes on to the
    next sparsest: decide which, say it, and test `noUsablePositionGivesNil` on a matrix
    where the four sparsest are all unusable and a fifth is usable: is `nil` then a
    false "singular"? The nearest safe reading is that the four are chosen among the
    usable positions; if that needs a second scan say what it costs).
  - "The choice does not depend on insertion order": the order of entries inside a row
    or a position list must not decide a tie.
  - NaN: a NaN entry must not be chosen and must not hide a usable entry (say what
    `columnMax` does with one).
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPNumericsTests/SparseLUFindingTests.swift` (suite
  `SparseLUFindingTests`), its red output in `S/logs`, named in the report, no repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-lu03.md`, so a stop loses
  nothing. **Your final message is at most 45 lines**: open choices first, then per step
  one or two lines (clock, tests red/green, what was built), findings, names against
  before, what you did not check. Everything longer is in the report file.

## What the proofs settle (`verification/lean/SparseLUElimination.lean`, compiled; its report is `/private/tmp/claude-501/s/642156962994/scratchpad/lu/lean/REPORT.md`: read it first)

- **E1.** For the pivot (i, j) with value a_ij ≠ 0, multiplier ℓ_k = a_kj / a_ij and
  row k ← row k − ℓ_k·row i: the entry of row k in position j becomes 0; every row of B
  is recovered from the reduced row, its multiplier and the U row
  (a_kp = a'_kp + ℓ_k·a_ip); the other entries are the Schur complement.
- **E2.** A step keeps the solutions of Bx = b when the right-hand side of row k becomes
  b_k − ℓ_k·b_i (proved for a list of pivots, by induction): this is what the solves of
  later groups rest on, and what a test of the factors may check.
- **E3, a position singleton** (one active entry in position j, in row i): every
  multiplier is 0 and no row changes: the eta is empty, no fill.
- **E4, a row singleton** (one active entry in row i, in position j): the other rows lose
  their entry in j and nothing else changes; the multipliers are the column below the
  pivot divided by it; the U row is the pivot alone.
- **E5.** An entry changes only in a row with an entry in the pivot position and in a
  position where the pivot row has an entry; the fill of one step is at most
  (rows with an entry in j − 1)·(entries of row i − 1): the Markowitz count.
- **E6.** With |a_ij| ≥ u·|a_kj| for every active k (u = 0.1) every multiplier is at most
  1/u = 10 in magnitude, and the largest entry of a position always passes (u ≤ 1): a
  position with a nonzero active entry always has a candidate.
- **E7, examples you may use as tests (exact in doubles):** rows (2,1,1), (4,3,3),
  (8,7,9) with pivot (row 0, position 0): multipliers 2 and 4, Schur complement
  [[1,1],[3,5]]; rows (2,1,0), (4,2,1), (0,1,1) with pivot (0, 0): row 1 becomes
  (0,0,1) (an exact cancellation that leaves a row singleton); the lower triangular
  (2; 1,3; 4,5,6; 7,8,9,10) pivots by row singletons with etas (1/2, 2, 7/2), (5/3, 8/3),
  (3/2) (1/2, 2, 7/2 and 3/2 are exact in doubles; 5/3 and 8/3 are not: compare those
  with the division the code makes, or pick another matrix).
- **E8, where the claims stop.** (a) A position whose active entries are all zero while a
  row is still active: the matrix is singular (proved for the 2 × 2 example and in
  general for the first step only). (b) The tolerance rule refuses an invertible matrix
  (rows (1,0), (0,1e-12)): it is a judgement, as in `DenseLUBasis`. (c) A dropped entry
  is an error of exactly its size in the recovered row: the factors reconstruct B only
  up to the drops. (d) **A pivot of value 0 eliminates nothing** (the row is still
  "recovered", but the pivot column is not cleared and U gets a zero pivot): the code
  must never pivot on a stored zero: a singleton whose one entry is 0 (or below the
  singularity tolerance) is not a pivot. The rows of LU-02 do not say this: decide what
  the singleton phase does with such an entry (leave it for the pivot search of LU-03,
  which refuses it by its tolerance, is the nearest reading), build that, and list it
  as an open choice with a test. (e) Without the threshold a multiplier is unbounded.
