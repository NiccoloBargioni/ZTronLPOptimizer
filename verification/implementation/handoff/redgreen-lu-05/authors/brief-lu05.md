# Brief: group LU-05 (the factors in solve order, `ftran`, `btran`), steps 1 to 5

You are the author of five steps (LU-05.1 to LU-05.5, all "Fable 5.2 · xhigh") of a Swift 6
LP/MILP solver package. The lane builds a sparse LU factorization of the simplex basis
(`SparseLU`, design §5.2 to §5.7). LU-01 to LU-04 built the active matrix
(`SparseLU.Workspace`), the singleton pivots, the pivot search, the elimination with fill
and drops and `factorize`; this group adds the type's initializer from a basis and the two
solves. Step 6 (the all-logical basis and m = 0) is another agent's: build none of it.
The singular repair is LU-06, the product-form update LU-07, the wiring into the simplex
LU-08, flat storage LU-10: build none of them, but read their rows so that what you build
is what they will call. **State your exact model id in the first line of your final
message.**

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/lu05`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (built in debug; a copy
  of your own; other agents build other copies and an iOS Simulator of the owner's is
  running, so a build can be slow: note its seconds, it does not count against a step's
  clock). `S/base` is the copy the kit script compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: `SPECIFICATION-v0.2.md`:
  design §5.2 to §5.7; the rows in §12 under "##### LU-05", and those of LU-06, LU-07,
  LU-08 and LU-10). No git command that changes anything. No downloads. Do not call
  `lean`, `lake` or `elan`.
- **Read first:** `S/authors/report-lu04.md` (the author of LU-04: the layout of the etas
  and U rows, `factorize`, `fillRatio`, its 13 open choices, its findings F1 to F3) and
  `S/authors/report-lu04.6.md` (the test helpers `denseFactors()`, `denseProduct()` and
  the family `randomSparseFamily()` that your tests may use: "the matrices of LU-04" in
  your rows are that family and `mixedBasisCases()`).
- **One kit per step:** right after a step is green run
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/642156962994/scratchpad/lu05 /private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg LU-05.k`.
  Finish a step before you start the next. A kit is made only on a green tree (do not
  chain the kit command after the test run with `;`).
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; builds and test runs
  count unless a build is slow by the machine's load: then say its seconds). If a step
  is not green at 8 minutes: stop, make no kit for it, report. Note the clock at each
  step's start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/LU-05.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPNumerics/SparseLU.swift` and
  `Tests/ZTronLPNumericsTests/SparseLUTests.swift` (suite `SparseLUTests`, 75 tests; the
  helpers are private to that file, so continue in it, under "Group LU-05"), and
  `Sources/ZTronLPNumerics/Constants.swift` for a constant (rule D14: a tuning constant
  stands only there; the three defaults of row 1 are 0.1, 1e-14, 1e-11: use the
  constants LU-03 and LU-04 already put there, add none twice). Command:
  `cd PKG && swift test --filter ZTronLPNumericsTests.SparseLUTests`; at each kit that
  filter passes in full. Before step 1 run the whole Numerics target (`--filter
  ZTronLPNumericsTests`, log `S/logs/numerics-before.log`) and list its failing names
  with `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` into
  `S/logs/numerics-names-before.txt` (ten names fail on purpose: one of
  `ReviewLU01Tests.swift`, three of `ReviewLU02Tests.swift`, three of
  `ReviewLU03Tests.swift`, three of `SparseLUFindingTests.swift`: findings kept red; leave
  those four files alone); run it again after step 5 and compare: the same names, and
  nothing of yours among them.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
- **Nothing existing changes** beyond those files; `SparseLU` is not used by any engine
  yet; the tests of LU-01 to LU-04 stay green as they are. If a primitive of an earlier
  group must change, make the smallest change, keep its tests green without editing
  their expectations, and list it first in the report.
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The proofs for this group are in
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/SparseLUSolves.lean`
  (compiled; its report is `S/lean/REPORT.md`; summary below).
- Each of your steps is reviewed alone afterwards ("Opus 5.5 · high, this step") from its
  kit: make each kit a state that stands by itself (compiles, the suite green), and say
  in the report what each step does NOT yet do.
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test appended to `Tests/ZTronLPNumericsTests/SparseLUFindingTests.swift`
  (suite `SparseLUFindingTests`; this ONE edit to that file is allowed, after the last
  kit, as the author before you did), its red output in `S/logs`, named in the report, no
  repair.
- The five step reviews of LU-04 are running now; their findings are not known. Build on
  LU-04 as it is; do not repair it.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-lu05.md`, so a stop loses
  nothing. **Your final message is at most 45 lines**: model id, open choices first, then
  per step one or two lines (clock, tests red/green, what was built), findings, names
  against before, what you did not check. Everything longer is in the report file.

## Points the rows leave open (build the nearest reading, list each as an open choice)

- Row 1: what is the type? `SparseLU` holds `Workspace` (LU-01); the row's initializer
  `init(basic:lp:pivotThreshold:dropTolerance:singularityTolerance:) throws(NumericalError)`
  is the type's that LU-08 will call as it calls the dense `BasisFactorization` today
  (read `Sources/ZTronLPNumerics/` for that type's interface: `ftran`, `btran`, how a
  singular basis is thrown, what `NumericalError` cases exist: "an empty `.singular` until
  LU-06.2" means the case's payload stays empty until LU-06 fills in which positions and
  rows are left: say what you throw exactly). It keeps "the pivots, `etas`, `uRows`,
  `fillRatio` in pivot order": does it keep the `Workspace` or copy the factors out of it
  (LU-10 flattens them; LU-06 needs what is left active when the count is short; LU-07
  appends product-form etas)? Say which and why. The test: "rows and positions are each
  a permutation" of 0..<m.
- Rows 2 to 5: the loops are §5.3's, with y indexed by row and x by basis position, **in
  one `inout [Double]`**: `ftran` takes the right-hand side by row and returns the
  solution by basis position in the same array; `btran` takes c by basis position and
  returns w by row. The Lean file proves the sweeps in the IDENTITY pivot order (S1 to
  S4) and the general order only on an example (S5 (a): 4 × 4 with rows 2, 0, 3, 1 and
  positions 1, 3, 0, 2: use exactly that example as the rows' "4 × 4 hand example", with
  its exact results) and for the all-logical basis (S5 (b)). So the permutation is the
  part that is yours to get right and to test: a scratch array or an in-place cycle;
  say what it costs (LU-18 will want no allocation per solve: where would a scratch
  vector live?). `btran`'s first loop in the Lean file keeps v_t in c[t]: say what yours
  keeps where.
- "A zero pivot value is skipped": S8 (a) of the proofs: a skipped zero pivot does NOT
  solve the system, and S3: B is invertible exactly when all pivots are nonzero. Since
  `canBePivot` never takes a zero pivot, can a zero pivot be in the factors at all
  (after `init` succeeded)? If not, the skip is dead code that the row asks for: build
  it as the row says, say that it cannot be reached through `init`, and test it on a
  workspace written by hand if that is possible without bending the type.
- Accuracy: "1e-8 relative against `denseSolve`" on the family: relative to what (the
  largest magnitude of the solution; per entry)? Say, and report the largest miss seen
  (the proofs say exact arithmetic solves exactly up to the DROPS: S8 (d): a dropped
  entry leaves a residual of its size times x, spread over its eta).
- Non-finite and special right-hand sides: zeros (a zero y[i_t] may skip its eta: an
  optimisation that must not change a bit of the result: say if you do it), NaN,
  infinity (no trap); a right-hand side of the wrong length (precondition or throw: as
  the dense type does).
- Determinism: the solves are plain loops in pivot order; the result must not depend on
  the order of entries inside an eta or a U row beyond rounding: does it, bit for bit?
  (Summation order inside a U row is the order of storage: say so; LU-10 fixes the
  storage order.)
- F3 of the LU-04 author (the pivots of a singular matrix depend on the order inside a
  row) matters to LU-06, not to you; F1 (`fillRatio` below 1) and F2 (the absolute drop
  tolerance refuses a well-conditioned matrix of tiny entries: `init` will THROW
  `.singular` for it: say so in the report with the example, no repair).

## What the proofs settle (`verification/lean/SparseLUSolves.lean`, compiled)

- **S1.** The column sweep over the etas is the forward substitution: L·y = b (L unit
  lower triangular in pivot order).
- **S2.** With every pivot nonzero the back substitution solves U·x = y.
- **S3.** With B = L·U the result of `ftran` solves B·x = b and is the only solution; the
  first zero pivot gives a null vector (B invertible exactly when all pivots are
  nonzero).
- **S4.** The two loops of `btran` solve Uᵀv = c and Lᵀw = v: Bᵀw = c.
- **S5.** (a) The 4 × 4 example in a general pivot order (rows 2, 0, 3, 1; positions
  1, 3, 0, 2): `ftran(1, 2, 3, 4) = (−2, 29/2, 12, −24)`, `btran(1, −1, 2, 0) =
  (−7/6, −2/3, 2, 1)`: take the matrix from the Lean file. (b) The all-logical basis:
  x[j_t] = −b[i_t], w[i_t] = −c[j_t] (step 6 tests it). (c) m = 0.
- **S8, where the claims stop.** (a) A skipped zero pivot does not solve. (d) A dropped
  entry of U is an error spread over its eta.
- Not proved: S1 to S4 for a general pivot order (a relabelling; only the example and
  the logical basis): **your tests against the dense solve on the families carry it.**
