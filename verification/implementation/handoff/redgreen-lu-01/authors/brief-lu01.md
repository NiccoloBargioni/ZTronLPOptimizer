# Brief: group LU-01 (the active matrix of a sparse LU factorization, from a basis), steps 1 to 5

You are the author of five small steps (LU-01.1 to LU-01.5, all "Fable 5.2 · high") of a
Swift 6 LP/MILP solver package. The group opens a lane of about twenty groups that build
a sparse LU factorization of the simplex basis (`SparseLU`, design §5.2 to §5.7); this
group only builds the workspace the elimination will run on. Build what the five rows
say and nothing of the later groups.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/lu01`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (its `Sources` and
  `Tests` are the repository's as of now; built in debug; a copy of your own: other
  agents build other copies at the same time, so a build can be slower than usual; note
  it, it does not count against a step's clock). `S/base` is the copy `snap.sh` compares
  with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there; design §5.2 "The factorization" and what follows to §5.7;
  the rows in §12 under "##### LU-01"; read also the rows of LU-02 to LU-04 so that what
  you build is what they will extend, without building any of it). No git command that
  changes anything. No downloads. Do not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh LU-01.k`. Finish a
  step before you start the next.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/LU-01.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPNumerics/SparseLU.swift` (new) and
  `Tests/ZTronLPNumericsTests/SparseLUTests.swift` (new, suite `SparseLUTests`). Command:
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
- **Nothing existing changes:** no other file of `Sources` is touched; `SparseLU` is not
  used by any engine yet; the type is not `public` beyond what the rows say (`struct
  SparseLU: Sendable`; `Workspace` and `Entry` internal: the tests reach them with
  `@testable import ZTronLPNumerics`, as the other suites of the target do, if they do;
  if they do not, say how you made them reachable and why).
- There is no new mathematical claim in this group (a matrix is copied into another
  layout); the elimination's claims belong to LU-02 to LU-04 and get their proofs before
  those groups are built.
- Points the rows leave open (build the nearest reading, list each as an open choice):
  - Row 2 and row 3: the order of the entries inside `rows[i]` (by position ascending, or
    as the columns are walked) and inside `positionRows[p]`; duplicates do not occur
    (a basis holds a column once; say what a basis that names a column twice gives: it
    is a caller's error, not yours to repair, but it must not crash: a test).
  - Row 4: `largest` for a basis whose entries are all tiny or that has an explicit zero
    stored in `lp.a` (is a stored 0 an entry? `basisMatrix` writes it; counts "equal the
    nonzeros per row and column of `basisMatrix`": decide what a stored zero counts as
    and say it).
  - Row 5: m = 0.
  - `Int32` positions and rows, as the rest of the package's bases (`basic: [Int32]`).
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPNumericsTests/SparseLUFindingTests.swift` (suite
  `SparseLUFindingTests`), its red output in `S/logs`, named in the report, no repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-lu01.md`, so a stop loses
  nothing. **Your final message is at most 40 lines**: open choices first, then per step
  one or two lines (clock, tests red/green, what was built), findings, names against
  before, what you did not check. Everything longer is in the report file.
