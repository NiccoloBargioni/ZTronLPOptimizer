# Brief: group LU-06 (singular bases of the sparse LU factorization), steps 1 to 5

Five steps of a Swift 6 LP/MILP solver package, built in a scratch copy by three agents one
after the other: **steps 1 and 2 (Fable 5.2 · high), step 3 (Sonnet 5.5 · high), step 4
(Fable 5.2 · high), step 5 (Sonnet 5.5 · high).** Your prompt says which steps are yours:
build those and nothing else. **State your exact model id in the first line of your final
message.**

The lane builds a sparse LU factorization of the simplex basis (`SparseLU`, design §5.2 to
§5.7). LU-01 to LU-05 built the active matrix (`SparseLU.Workspace`), singleton pivots, the
pivot search, elimination with fill and drops, `factorize`, the type's initializer
`init(basic:lp:pivotThreshold:dropTolerance:singularityTolerance:) throws(NumericalError)`
and the two solves. Short of m pivots the initializer throws an EMPTY
`NumericalError.singular(positions: [], rows: [])`: the placeholder this group replaces.
LU-07 (`SparseLUBasis`, the product-form update) and LU-08 (the wiring into the simplex)
are later groups: build none of them, but read their rows so that what you build is what
they will call.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/lu06`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (built in debug; other
  agents build other copies and an iOS Simulator of the owner's is running, so a build can
  be slow: note its seconds, it does not count against a step's clock). `S/base` is the
  copy the kit script compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: `SPECIFICATION-v0.2.md`:
  design §5.2 to §5.7; the rows under "##### LU-06", and those of LU-05, LU-07, LU-08).
  No git command that changes anything. No downloads. Do not call `lean`, `lake` or
  `elan`.
- **Read first:** `S/authors/report-lu05.md` (the author of LU-05: the three initializers,
  open choices 1 to 3: the type copies the factors out of the `Workspace` and lets it go;
  at the throw the workspace is still a local of the initializer; what is thrown; findings
  G1 and G2), `S/authors/report-lu04.md` (what `factorize` leaves when it ends short of m:
  `rowActive`, `positionActive`, the counts), `S/authors/review-lu04-step5.md` (the
  review of `factorize`: what is consistent at every exit), `S/authors/lean-REPORT.md`
  (the proofs: **S6: a singular basis leaves as many active rows as positions without a
  pivot, and a replaced position with the logical of an active row keeps the pivots taken
  and adds one; the repair NEEDS the pairing with an active row; S8 (b): a tolerance
  relative to the largest entry refuses the −1 of a logical beside a large entry**; the
  file is `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/SparseLUSolves.lean`),
  and in PKG the dense path this group mirrors:
  `Sources/ZTronLPNumerics/BasisFactorization.swift` (`DenseLUBasis`: how it reports
  `.singular(positions:rows:)`, in which order, and what its callers do with it) and
  `Tests/ZTronLPNumericsTests/BasisFactorizationTests.swift`
  (`aRepeatedColumnIsReportedAndRepaired`, `linearlyDependentColumnsAreReportedAndRepaired`,
  `aNearlySingularBasisIsTreatedAsSingularByDenseLU`: the case data your rows name).
- **One kit per step:** right after a step is green run
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/642156962994/scratchpad/lu06 /private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg LU-06.k`.
  Kits are cumulative (a kit lists every file that differs from `S/base`). Finish a step
  before you start the next. A kit is made only on a green tree (do not chain the kit
  command after the test run with `;`).
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; builds and test runs
  count unless a build is slow by the machine's load: then say its seconds). If a step
  is not green at 8 minutes: stop, make no kit for it, report. Note the clock at each
  step's start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles (for a test-only step: against a stub in the TEST, for
  example a wrong expectation, so that the test is seen to fail for the right reason);
  keep the output (`S/logs/LU-06.k-red.log`), then green (`-green.log`). A test green
  before the code is a confirmation: say so by name. Do not use `#require` where a test
  has to be seen red in full.
- The files are the rows': `Sources/ZTronLPNumerics/SparseLU.swift` and
  `Tests/ZTronLPNumericsTests/SparseLUTests.swift` (suite `SparseLUTests`, 96 tests; the
  helpers are private to that file, so continue in it, under "Group LU-06"). No new
  constant is expected; if one is needed it stands only in
  `Sources/ZTronLPNumerics/Constants.swift` (rule D14). Command:
  `cd PKG && swift test --filter ZTronLPNumericsTests.SparseLUTests`; at each kit that
  filter passes in full. The whole Numerics target (`--filter ZTronLPNumericsTests`) has
  twelve names red on purpose (one of `ReviewLU01Tests`, three of `ReviewLU02Tests`, three
  of `ReviewLU03Tests`, five of `SparseLUFindingTests`: findings kept red; leave those
  files alone): the agent of steps 1 and 2 runs it before step 1 (`S/logs/numerics-before.log`,
  names by `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`
  into `S/logs/numerics-names-before.txt`); the agent of step 5 runs it after step 5 and
  compares: the same names, nothing new.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
- **Nothing existing changes** beyond those files; `SparseLU` is used by no engine yet; the
  tests of LU-01 to LU-05 stay green as they are, **with one exception the rows force:** a
  test of LU-05 that expects the EMPTY `.singular(positions: [], rows: [])` now meets the
  filled one: step 2 changes that expectation and nothing else in it, and lists each
  changed line in the report. If a primitive of an earlier group must change, make the
  smallest change, keep its tests green without editing their expectations, and list it
  first in the report.
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** S6 and S8 are the proofs of this group.
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test appended to `Tests/ZTronLPNumericsTests/SparseLUFindingTests.swift`
  (suite `SparseLUFindingTests`; this one kind of edit to that file is allowed, after your
  last kit), its red output in `S/logs`, named in the report, no repair. **The owner's
  rule: a defense must not refuse a healthy case.** A basis that is invertible and
  well-conditioned and is reported singular is such a case: it is a finding with its red
  test, not something to repair here (G1 and G2 of LU-05 are already red: do not write
  them a second time).
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-lu06.md` (one file for
  the three agents: append, do not rewrite), so a stop loses nothing. **Your final message
  is at most 30 lines**: model id, open choices first, then per step one or two lines
  (clock, tests red/green, what was built), findings, what you did not check.

## The steps

- **LU-06.1 (Fable 5.2 · high).** `Workspace.unpivoted() -> (positions: [Int32], rows:
  [Int32])`: positions without a pivot and rows still active, each ascending, paired in
  order. Done when `aZeroColumnIsReportedWithAnActiveRow`: a 3 × 3 matrix with one zero
  column gives one position and one row. To settle and list as open choices: what
  "without a pivot" reads (`positionActive`? a position can be inactive without being
  pivoted? read LU-02 to LU-04); S6 says the two lists have the same length after
  `factorize` at ANY exit: assert it as a precondition, an `assert`, or by construction,
  and test it on singular matrices of several kinds (a zero column, a zero row, two equal
  columns, rank m − 3, the zero matrix, 1 × 1 zero, a matrix cut short by the singularity
  tolerance, by a drop, by a NaN); before `factorize` and after a complete one (empty
  lists).
- **LU-06.2 (Fable 5.2 · high).** The initializer throws `.singular(positions:rows:)`
  with `unpivoted()` when `factorize` ends short of m (replaces the placeholder of
  LU-05.1). Done when `aRepeatedColumnIsReportedBySparseLU`: with the case data of
  `aRepeatedColumnIsReportedAndRepaired`, the reported position is one of the two
  repeats. To settle: **the pairing** (S6: the repair needs the position paired with an
  ACTIVE row; "paired in order" is the row's word: is every pairing of the two ascending
  lists a valid repair, or only some? S6 (b) is proved for ONE replaced position and the
  general case on examples: say what you rely on); which of two repeated columns is
  reported is the pivot order's choice: the row says "one of the two"; the dense path
  reports in its own order: say where the two differ on the same basis (LU-08 will swap
  one for the other behind the simplex's repair: read how the simplex uses the report,
  `grep -rn "singular(positions" PKG/Sources`).
- **LU-06.3 (Sonnet 5.5 · high), test only.** Replacing the reported positions by the
  logicals of the reported rows gives a basis that factors. Done when
  `aRepeatedColumnIsReportedAndRepairedBySparseLU` passes (the sparse twin of
  `aRepeatedColumnIsReportedAndRepaired`: same case data, the repair done as that test
  does it, then `SparseLU(basic:lp:)` does not throw and `ftran` solves the repaired
  basis against `denseSolve` to 1e-8).
- **LU-06.4 (Fable 5.2 · high), tests.** The same check on the two other singular cases of
  `BasisFactorizationTests`, run on `SparseLU`:
  `linearlyDependentColumnsAreReportedAndRepairedBySparseLU`;
  `aNearlySingularBasisIsTreatedAsSingularBySparseLU` (1e-11 times the largest entry of
  B). **Raise S8 (b) here, as the hand-off asks:** the rule "below 1e-11 times the largest
  entry of B is singular" refuses the −1 of a logical beside an entry of 1e12 (G2 of
  LU-05, red in `SparseLUFindingTests`). For this step: (i) run the dense path on G2's
  basis (diag(1e12, −1): a structural column and a logical): does `DenseLUBasis` throw
  too? say what you ran; (ii) on the row's nearly singular case, say what each path
  reports (positions, rows) and whether the REPAIRED basis is the same; (iii) measure, on
  the 40 matrices of LU-04 with one column scaled by 1e±k for k = 6, 9, 12, 15 (an
  invertible, badly scaled basis: the conditioning of the scaled matrix is that of the
  unscaled one after column scaling), how often each path reports "singular": a table in
  the report (k, dense, sparse). No repair and no new rule: the numbers are for the owner
  and for LU-08.
- **LU-06.5 (Sonnet 5.5 · high), test only.** No false alarm. Done when
  `aWellConditionedBasisNeverThrows`: the 40 matrices of LU-04 (`randomSparseFamily()`)
  and 20 diagonally dominant ones (m = 50, seeded) factor without throwing. Do not bend
  the family: if one of them throws, report the seed, m and what was reported, and leave
  the row's test red.

## Added 2026-12-22, after the review of step LU-05.1 (this holds where it differs from the text above)

- `S/authors/review-lu05-step1.md` is that review. **Its finding 1 (high for LU-06 and
  LU-08): the sparse path throws `.singular` on bases the dense path solves today.** The
  sparse floor is `singularityTolerance` × the largest ENTRY of B; the dense one is
  1e-11 × the largest |U_kk|, the largest PIVOT (`Sources/ZTronLPNumerics/Dense.swift`
  lines 194 and 212). Ran by the reviewer: on the big-M basis [[−1, 1e12], [0, 1]] the
  dense path solves exactly and the sparse one throws; G2's own diag(1e12, −1) is refused
  by BOTH (so the LU-05 author's "the same rule" is wrong). It needs an entry above 1e11
  times a pivot: on LP-like bases with entries spread up to 4 decades either side no
  refusal; at 6 decades, 20 of 400. Red already:
  `ReviewLU05Step1FindingTests.aBasisTheDenseFactorizationSolvesIsNotThrownAsSingular`
  (not in your tree; do not write it a second time).
- **What this changes for your steps: nothing is repaired here** (the rule is §5.2's and
  row LU-06.4 names it: "1e-11 times the largest entry of B"; a change is the owner's
  choice, and an open choice gets a switch that is OFFERED, not built). Step 4's table
  (point (iii)) is the measurement the owner will decide with: make it carefully, add the
  big-M basis above and its transpose as rows of the table, and add one column: what the
  REPAIR of the simplex would do with the sparse report on a basis the dense path solves
  (which column is thrown out for which logical: a healthy basis loses a structural
  column: say which).
- For step 2: a `.singular` report on such a healthy basis now carries positions and rows:
  the pairing is still valid by S6 (the factorization stopped short for the rule's reason,
  not for rank), but say in the report that the report then names columns of an
  invertible basis.

## Added 2026-12-22, after steps 1 and 2 (for the authors of steps 3, 4 and 5)

- Steps 1 and 2 are built (kits `S/kits/LU-06.1`, `LU-06.2`; `S/authors/report-lu06.md`:
  read it first: its open choices 1 to 5 and findings H1 to H4). The suite
  `ZTronLPNumericsTests.SparseLUTests` has 103 tests, green. **The whole Numerics target
  now has 13 names red on purpose** (the 12 of `S/logs/numerics-names-before.txt` and
  H1, `SparseLUFindingTests.theDenseReportOfOneRepeatedColumnNamesOnePosition`).
- The initializer now throws `.singular(positions:rows:)` with `Workspace.unpivoted()`:
  positions and rows paired by rank in the two ascending lists. On the row's 12 bases the
  sparse and the dense path report the same positions on 11 and different rows on all
  12, so the REPAIRED basis differs: your tests compare a repaired basis with
  `denseSolve` of ITS OWN matrix, not with the dense path's repaired basis.
- **A repair can need a second round** (`S/authors/review-lu04-group.md`, the review of
  group LU-04, "What LU-05, LU-06 and LU-08 inherit": the logicals of the rows left
  repaired at once on 124 of 124 singular cases, 625 of 626 in a wider run). If a
  repaired basis of your step throws again: that is this case, not a defect of your
  test: repair once more with the new report (say how many rounds each case took, and
  fail only when a round reports nothing new or more than m rounds are needed); the
  row's "gives a basis that factors" is then met in two rounds: say so by name and seed.
- Step 4 also: that review's finding 1 (B = [[1, 2e6], [2e-6, 1]]: 1 pivot of 2, the
  dense path factors it; 10 of 210 LP-like bases of magnitudes 1e-6 to 1e6 end short,
  the dense path factors 8 of them) belongs in your table as rows of its own; the group
  review of LU-05, which is running, measures the same question on bases whose columns
  are scaled by 10^k: your table is the one of the row's 40 matrices; do not widen it.
- Kits are cumulative from `S/base`; the finding file
  `Tests/ZTronLPNumericsTests/SparseLUFindingTests.swift` was edited after kit 2 (H1) and
  will be listed by your first kit: expected.

## Added 2026-12-22, after step 4 (for the author of step 5)

- Steps 1 to 4 are built; the step-4 kit is `S/kits/LU-06.4b` (`LU-06.4` was superseded by
  a wording correction in a test). `ZTronLPNumericsTests.SparseLUTests` has 108 tests,
  green. **The whole Numerics target now has 14 names red on purpose** (the 12 of
  `S/logs/numerics-names-before.txt`, H1 of step 2 and I1 of step 4, both in
  `SparseLUFindingTests`).
- Your kit name is `LU-06.5`.
