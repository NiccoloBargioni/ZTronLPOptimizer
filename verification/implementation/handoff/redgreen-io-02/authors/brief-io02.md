# Brief: group IO-02 (indicator constraints as big-M rows), steps 1 to 7

You build seven steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in
a scratch copy. You are the author the specification's rows name (Fable 5.2 at high
effort, all seven steps). The owner is away and has said to go on without asking: **do not
stop to ask.** Where a row's letter does not hold on the code, take the reading nearest to
the row that is safe (never a wrong answer, never a healthy case refused), build it, and
put it first in your report as an open choice with the other reading named. Stop only
where every reading would build on an unproved mathematical claim, or where a step is not
green at its hard stop.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/io02`. The package is
  PKG = `S/pkg` (its `Sources` and `Tests` are the repository's as of now; built in debug;
  a copy of your own: other authors build other copies at the same time, so a build can
  be slower than usual; note it, it does not count against a step's clock). `S/base` is
  the copy `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there; design §9.3, the bullet "Indicator constraints"; the rows
  in §12 under "##### IO-02"; `verification/implementation/NOTES.md` for what group IO-01
  (`$` comments) and X-06 (`RowActivity`) left). No git command that changes anything. No
  downloads. Do not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh IO-02.k` (it takes
  `.swift`, `.mps` and `.lp` files under `Sources` and `Tests`). Finish a step before you
  start the next.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/IO-02.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The new suite is `Tests/ZTronLPCoreTests/MPSIndicatorTests.swift` (suite
  `MPSIndicatorTests`). Commands: `cd PKG && swift test --filter ZTronLPCoreTests.MPSIndicatorTests`;
  at each kit that filter passes in full. Before step 1 run the whole Core target
  (`--filter ZTronLPCoreTests`, log `S/logs/core-before.log`) and list its failing names
  with `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` into
  `S/logs/core-names-before.txt` (names in it fail on purpose: findings kept red). Row 7
  asks that `swift test --filter ZTronLPCoreTests` passes: read it as "the same failing
  names as before, and nothing of yours among them"; run it after step 7
  (`S/logs/core-after-02.7.log`) and compare. An existing test that expects the section
  `INDICATORS` to be refused changes with step 6: bring it up to date in the step that
  changes it, and name it in the report.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a numeric literal as a tuning constant may stand only in a file named
  `Constants.swift` (`Sources/ZTronLPCore/Constants.swift`; tests are exempt).
- Build what the rows say. Add nothing they do not ask for. **A file without the section
  `INDICATORS` must read exactly as before** (a test of yours: the golden files and a few
  written models parse to the same problem, taken before step 1).
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The group's proofs are
  `verification/lean/IndicatorRows.lean` (report: `S/lean/REPORT.md`, read it first). What
  they settle for the code:
  - I2 to I5: with M = max(maxActivity − b, 0) for a `≤` row (M = max(b − minActivity, 0)
    for a `≥` row), activities over the box of the row's other columns, the rewritten row
    holds exactly when z differs from the value or the row holds; an equality is its two
    halves, each with its own M.
  - I6: **any larger M is as good; a smaller one cuts off a vertex of the box.** So the M
    the code computes in doubles must never be below the exact one. `RowActivity` gives
    its sums in doubles: read what it promises about their rounding (its doc comments and
    `verification/lean/CompensatedRowActivity.lean`), and make the M one that is not
    below the exact value (the row's examples must still give exactly 16 and 4: those sums
    are exact). How you do it is your reading: say it first in the report, with what it
    costs (an M larger by how much), and a test on a row whose sum is not exact.
    The right-hand side `b + M` of the value-1 form is rounded too: at z = 1 the row then
    reads `aᵀx ≤ fl(b + M) − M`, not `≤ b`: say by how much that can differ from b and
    which way, and choose the rounding that never cuts off a point of the row.
  - **I8, refuted as worded: the binary in its own row.** If the indicator's binary has
    a coefficient a_z in the row, the M "over the row without the binary" is right for
    value 1 and WRONG for value 0 when a_z > 0 on a `≤` row (and when a_z < 0 on a `≥`
    row): `x + z ≤ 4`, x in [0, 10], value 0 gives M = 6 and cuts off (x, z) = (10, 1).
    Proved instead: M ≥ maxActivity + a_z − b (`≥` row: b − minActivity − a_z), the
    activity with z at its off value. Nothing in row IO-02.2 keeps the binary out of its
    row. Build the proved M (the activity with the binary fixed at the value that
    switches the indicator off) and say so as an open choice; the other reading is to
    refuse such a row as unsupported.
  - I9: the rewrite is sound only for a column that is integer with bounds [0, 1] (row
    IO-02.2's check is what keeps it sound: check the bounds as they are when BOUNDS are
    known, not as declared in COLUMNS), only on the box, and only with a finite activity
    bound (`nil` → unsupported, row 6).
- HiGHS does not read this section (its reader refuses `INDICATORS`), so there is no
  reference run; the semantics are the format's: `IF row column value` means the row
  must hold when the column has that value.
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPCoreTests/MPSIndicatorFindingTests.swift` (suite
  `MPSIndicatorFindingTests`), its red output in `S/logs`, named in the report, no repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-io02.md`, so a stop loses
  nothing. **Your final message is at most 60 lines**: open choices first, then per step
  one or two lines (clock, tests red/green, what was built), findings, names against
  before, what you did not check. Everything longer is in the report file.

## The rows (read them in the specification; the points below are what they do not say)

1. **The section's lines** (row 1): read how `MPSFormat` splits fields in the other data
   sections (fixed and free format, names, `$` comments of group IO-01, the line numbers
   in errors) and do the same; a line with fewer or more fields than `IF row column value`
   is a syntax error naming the line. "The section is still refused after parsing" until
   step 6: the error of today stays word for word through steps 1 to 5.
2. **Validation** (row 2) needs ROWS, COLUMNS and BOUNDS: the section can stand anywhere
   after ROWS and COLUMNS in a file; validate when the whole file is read. An unknown
   column or row, a column that is not integer or whose bounds are not exactly [0, 1], the
   objective row (or any row of type N), a second indicator on one row: each an
   `invalid model` error naming the row. What a row of type N other than the objective is
   to the reader: read it and say.
3. **Ranged rows** (a row with a RANGES entry, lower and upper side both finite and
   different): the rows speak of `≤`, `≥` and equalities only. The nearest safe reading
   is the equality's: the `≤` half in place and the `≥` half as the new row `<name>_ge`,
   each with its own M (each half is I2 to I4). Say it as an open choice.
4. **The new row's name** (row 5): `<name>_ge` can already be a row's name in the file:
   an `invalid model` error naming both, or a name that cannot collide: your reading, say
   it. Where the new row is appended (after the file's last row) and what that does to
   row indices anything else holds (RANGES, RHS entries read before): check that every
   table the parser fills by row index is still right after an append.
5. **The objective and `RHS` of the objective, `OBJSENSE`, negative RHS on N rows**: not
   touched; say that the rewrite leaves the objective alone (a binary's objective
   coefficient is unchanged).
6. **Row 6**: the conversion runs once BOUNDS are known; the bounds of the row's other
   columns are the file's final bounds (after BOUNDS, with the integer defaults the reader
   applies: an integer column declared by a marker has the default upper bound the reader
   gives it; read which). A `nil` `bigM` throws `unsupported` with the row's text to the
   letter. `LAZYCONS` and the other refused sections keep today's error word for word.
7. **The corpus** (39 files of MIPLIB 2017 have the section, says §9.3): after step 6,
   if the corpus is at hand (`PKG/.corpora/miplib2017`; read how the integration tests or
   the runner open a file from it), try to read each file that has the section, with a
   bound of 10 minutes in all, and report: how many read, how many stay unsupported for
   an infinite activity bound, any other error with its file and line. No solve. If the
   files are not at hand in a form you can read within the bound, say so.
8. **Row 7's golden file**: write it by hand, with the M computed by hand in a comment
   line of the file or beside the test.
