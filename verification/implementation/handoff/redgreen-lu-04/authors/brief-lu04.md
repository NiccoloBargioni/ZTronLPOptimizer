# Brief: group LU-04 (elimination and fill, of the sparse LU factorization), steps 1 to 5

You are the author of five steps (LU-04.1 to LU-04.5, all "Fable 5.2 · xhigh") of a Swift 6
LP/MILP solver package. The lane builds a sparse LU factorization of the simplex basis
(`SparseLU`, design §5.2 to §5.7). LU-01 built the active matrix (`SparseLU.Workspace`),
LU-02 the singleton pivots, LU-03 the pivot search (`choosePivot`); this group adds the
elimination step with fill and drops, and `factorize`, which alternates the singleton
phase with the search until m pivots or none is left. Step 6 (a test helper and the
random family) is another agent's: build none of it. The solves are group LU-05.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/lu04`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (built in debug; a copy
  of your own: other agents build other copies at the same time, so a build can be
  slower than usual; note it, it does not count against a step's clock). `S/base` is the
  copy `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: `SPECIFICATION-v0.2.md`:
  design §5.2 and what follows to §5.7; the rows in §12 under "##### LU-04"; read also
  the rows of LU-05, LU-06 and LU-10 so that what you build is what they will call,
  without building any of it). No git command that changes anything. No downloads. Do
  not call `lean`, `lake` or `elan`.
- **Read first, they are the layout and the invariants you build on:** the reports of
  the groups before, `/private/tmp/claude-501/s/642156962994/scratchpad/lu01/authors/report-lu01.md`,
  `…/lu02/authors/report-lu02.md`, `…/lu03/authors/report-lu03.md` (their open choices),
  and the review of LU-02, `…/lu02/review/report.md` (what `expectConsistent` does not
  check; **`runSingletons()` does not seed the queues: `factorize` must call
  `seedSingletonQueues()` before its first `runSingletons()`**, the review's finding 3;
  the cost of row singletons, finding 1: not yours to repair).
- **One kit per step:** right after a step is green run `zsh S/snap.sh LU-04.k`. Finish a
  step before you start the next. A kit is made only on a green tree (the author before
  you made one on a red tree by a chained command: do not chain `snap.sh` after the
  test run with `;`).
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; builds and test
  runs count: keep the test cases small enough). If a step is not green at 8 minutes:
  stop, make no kit for it, report. Note the clock at each step's start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/LU-04.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPNumerics/SparseLU.swift` and
  `Tests/ZTronLPNumericsTests/SparseLUTests.swift` (suite `SparseLUTests`; 48 tests, 1,602
  lines: continue in `SparseLUTests+Elimination.swift` as an extension of the same suite
  if you prefer; say so). Command: `cd PKG && swift test --filter ZTronLPNumericsTests.SparseLUTests`;
  at each kit that filter passes in full. Before step 1 run the whole Numerics target
  (`--filter ZTronLPNumericsTests`, log `S/logs/numerics-before.log`) and list its failing
  names with `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`
  into `S/logs/numerics-names-before.txt` (four names fail on purpose: one of
  `ReviewLU01Tests.swift`, three of `ReviewLU02Tests.swift`: findings kept red; leave
  those two files alone); run it again after step 5 and compare: the same names, and
  nothing of yours among them. If a finding test of LU-02's review turns GREEN by your
  work (for instance the unseeded run, once `factorize` seeds), say so; do not edit it.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a tuning constant (the drop tolerance 1e-14) stands only in
  `Sources/ZTronLPNumerics/Constants.swift`.
- **Nothing existing changes** beyond those files; `SparseLU` is not used by any engine
  yet; the tests of LU-01 to LU-03 stay green as they are. If a primitive of LU-02 or
  LU-03 must change for the elimination to keep its invariant (for instance what a
  removed entry leaves in `positionRows`), make the smallest change, keep its tests
  green without editing their expectations, and list it first in the report.
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The proofs for this group are in
  `verification/lean/SparseLUElimination.lean` (summary below; its report is
  `/private/tmp/claude-501/s/642156962994/scratchpad/lu/lean/REPORT.md`).
- Each of your steps is reviewed alone afterwards ("Opus 5.5 · high, this step") from its
  kit: make each kit a state that stands by itself (compiles, the suite green), and say
  in the report what each step does NOT yet do (so the step reviewer does not report
  the next step's work as missing).
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPNumericsTests/SparseLUFindingTests.swift` (suite
  `SparseLUFindingTests`), its red output in `S/logs`, named in the report, no repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-lu04.md`, so a stop loses
  nothing. **Your final message is at most 45 lines**: open choices first, then per step
  one or two lines (clock, tests red/green, what was built), findings, names against
  before, what you did not check. Everything longer is in the report file.

## Points the rows leave open (build the nearest reading, list each as an open choice)

- Row 1: `scatter` and `scatterMark` by position, sized m once; `loadPivotRow` and
  `clearPivotRow` walk the row's entries, never m. What `loadPivotRow` does with a row
  that holds a position twice (LU-01 copies a column named twice: can a row hold a
  position twice? say, and test what the scatter does then).
- Row 2: the first half must equal `pivotRowSingleton` on a singleton row, value for
  value (same pivot, eta, U row): reuse its code rather than writing it twice if that
  keeps both tests as they are. A pivot of value 0, NaN or below the floor is refused
  as LU-02 refuses it (E8 (d): a zero pivot eliminates nothing): `eliminate` returns
  what LU-02's primitives return (a `Bool`?) or traps on a precondition: say which and
  why; `factorize` never passes one because `choosePivot` never returns one.
- Row 3: the update `row k ← row k − multiplier·row i` over the positions of the pivot
  row other than j; an existing entry changes in place; fill is appended to row k and
  to `positionRows[p]` with the counts. `positionRows` is lazy since LU-02 (a stale
  row may be listed): fill must not list a row twice in a position's list in a way
  that makes `columnMax`, `colCount` or `choosePivot` wrong: say what the invariant is
  after a fill into a position where the row was listed stale, and test it.
- Row 4: "magnitude falls below `dropTolerance`" (strict; an exact cancellation gives 0,
  which is below): the entry is removed with its counts; a row or a position that
  reaches count 1 goes to its queue; one that reaches 0 while still active is the
  singular case LU-06 reports (it stays active; nothing is queued): test it. A drop is
  an error of exactly the dropped value in the recovered row (E8 (c)): the absolute
  1e-14 against entries of any scale is the row's; say what HiGHS or a textbook code
  does if you know it from a source you can read
  (`/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS`, `HFactor`), without
  changing the row's rule.
- Row 5: `factorize(pivotThreshold:dropTolerance:singularityTolerance:) -> Int` returns
  the number of pivots; it seeds the queues, then alternates `runSingletons` (with the
  same tolerance) with `choosePivot` and `eliminate` until m pivots or `choosePivot`
  returns `nil`; `fillRatio` = nonzeros of etas and U rows over nonzeros of B (does a U
  row count its pivot? LU-02's `uRows[t]` holds the pivot's own entry: say what you
  count, and what the ratio is for a matrix with no entry, m = 0). Is `factorize`
  callable twice? (Say: a second call returns the count and changes nothing, or it is
  a precondition.)
- Determinism: the same factors for the same input whatever the order of entries
  inside a row of the input (the pivots chosen do not depend on it since LU-03; the
  order of fill inside a row may: say whether anything observable depends on it).
- Non-finite values: an entry that becomes infinite or NaN by an update must not be
  chosen as a pivot later (LU-03 passes over a NaN) and must not trap; say what
  `factorize` returns then.

## What the proofs settle (`verification/lean/SparseLUElimination.lean`, compiled)

- **E1.** For the pivot (i, j) with value a_ij ≠ 0, multiplier ℓ_k = a_kj / a_ij and
  row k ← row k − ℓ_k·row i: the entry of row k in position j becomes 0; every row of B
  is recovered from the reduced row, its multiplier and the U row
  (a_kp = a'_kp + ℓ_k·a_ip); the other entries are the Schur complement.
- **E2.** A step keeps the solutions of Bx = b when the right-hand side of row k becomes
  b_k − ℓ_k·b_i (for a list of pivots, by induction).
- **E3, E4.** A position singleton changes nothing (empty eta); a row singleton only
  clears its column (the multipliers are the column divided by the pivot, the U row is
  the pivot alone): so `eliminate` on a singleton row equals `pivotRowSingleton`.
- **E5.** An entry changes only in a row with an entry in the pivot position and in a
  position where the pivot row has an entry; the fill of one step is at most
  (rows with an entry in j − 1)·(entries of row i − 1).
- **E6.** With the threshold 0.1 every multiplier is at most 10 in magnitude, and an
  updated entry is at most |a_kp| + 10·|a_ip|.
- **E7, examples exact in doubles:** rows (2,1,1), (4,3,3), (8,7,9) with pivot
  (row 0, position 0): multipliers 2 and 4, Schur complement [[1,1],[3,5]]; rows
  (2,1,0), (4,2,1), (0,1,1) with pivot (0, 0): row 1 becomes (0,0,1), an exact
  cancellation that leaves a row singleton (row 4's test).
- **E8, where the claims stop.** (a) A position whose active entries are all zero while
  a row is still active: the matrix is singular (proved in general for the first step
  only). (b) The tolerance rule refuses an invertible matrix: a judgement. (c) A
  dropped entry is an error of exactly its size in the recovered row: the factors
  reconstruct B only up to the drops. (d) A pivot of value 0 eliminates nothing: never
  pivot on a stored zero. (e) Without the threshold a multiplier is unbounded.
