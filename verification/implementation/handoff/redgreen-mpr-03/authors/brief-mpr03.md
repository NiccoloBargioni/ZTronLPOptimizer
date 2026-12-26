# Brief: group MPR-03 (doubleton equations: the column overlay and the reduction), steps 1 to 7

You are the author of seven steps (MPR-03.1 to MPR-03.7, all "Fable 5.2 · xhigh") of a
Swift 6 LP/MILP solver package. The presolve lane has the mode `.reduceMILP` (MPR-01), the
search on the reduced problem (MPR-02) and the MILP rules M1 to M3; this group adds the
rule of design §7.8: an equality row with two active columns removes one of them by
substitution. That changes matrix coefficients, which no rule did before: so the
workspace first gains a column overlay (steps 1, 2), then the rule (3 to 5), its primal
postsolve (6) and a generator plant (7). The dual and basis postsolve is group MPR-04:
build none of it, but read its rows so that the step you record carries what it will
need. **State your exact model id in the first line of your final message.**

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg` (its `Sources` and
  `Tests` are the repository's as of now; its debug build is older than its sources, so
  the first build is long; other agents build other copies and an iOS Simulator of the
  owner's is running: a build that is slow by the machine's load is noted with its
  seconds and does not count against a step's clock). `S/base` is the copy the kit
  script compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: `SPECIFICATION-v0.2.md`:
  design §7.1, §7.7, §7.8; the rows in §12 under "##### MPR-03" and "##### MPR-04", also
  in `S/rows.md`; the rows of MPR-01, MPR-02, PRE-23 with their "Built and applied"
  notes; `verification/implementation/NOTES.md`: the sections "`PresolveWorkspace`
  (PRE-01, PRE-02, PRE-05)", "Mode `.reduceMILP` (MPR-01.1 to MPR-01.6 …)" (it says
  where a rule to come has its place: "doubletons after P6", and that a rule that
  substitutes a column asks `allows(_:column:)`), "The search on the reduced problem
  (MPR-02 …)", "The presolve lane, group PRE-23"). No git command that changes anything.
  No downloads. Do not call `lean`, `lake` or `elan`.
- **Read first:** `S/authors/report-mpr01.md`, `S/authors/report-mpr02.md`,
  `S/authors/report-pre23.md` (the lane's authors before you: their open choices and
  what they left), and `S/authors/lean-REPORT.md` (the proofs; summary at the end).
- **One kit per step:** right after a step is green run
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/149215044765/scratchpad/mpr03 /private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg MPR-03.k`.
  Finish a step before you start the next. A kit is made only on a green tree (do not
  chain the kit command after the test run with `;`).
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; builds and test
  runs count unless slow by the machine's load: then say the seconds). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/MPR-03.k-red.log`), then the
  code, then green (`-green.log`). A test green before the code is a confirmation: say so
  by name (row 1's `anIdentityOverlayChangesNothing` is one by its nature: see below).
  Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`,
  `Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift` (new),
  `Sources/ZTronLPTestSupport/Generators.swift`,
  `Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (3,180 lines: continue in
  `PresolveMILPTests+Doubleton.swift` as an extension of the same suite; say so), and for
  step 7 the file that holds `FixtureTests`; a constant (`doubletonMaxColumn` = 4, the
  1e-9, the 1e8) stands only in `Sources/ZTronLPCore/Constants.swift` (lint rule D14).
  If a reader of a column lives in another file of `Sources/ZTronLPCore/Model/` (a rule
  file `PresolveRules+*.swift`, `Presolve.swift` for the postsolve steps), the smallest
  edit there is allowed and named in the report. Command:
  `cd PKG && swift test --filter ZTronLPCoreTests.PresolveMILPTests`; at each kit that
  filter passes in full.
- **Before step 1** run, once each, `--filter ZTronLPCoreTests`, `--filter
  ZTronLPSimplexTests`, `--filter ZTronLPBranchAndBoundTests` and `--filter
  ZTronLPOptimizerTests` (logs `S/logs/core-before.log`, `simplex-before.log`,
  `bb-before.log`, `optimizer-before.log`; they take minutes and do not count against a
  step's clock) and list the failing names of each with
  `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` into
  `S/logs/<target>-names-before.txt` (names in them fail on purpose: findings of earlier
  groups kept red). **Step 1 touches every reader of a column and `assemble()`: after
  step 2 run the four again** (`-after2`) **and compare: the same names**; a difference is
  a defect of the overlay: repair before step 3 or stop and report. **After step 5 a
  search with `presolve: .reduce` runs the rule** (`BranchAndBound` passes
  `Rules.milp`, which holds `.doubletonEquations`; the default `presolve: .boundsOnly`
  runs `.all` and is untouched): after step 7 run the four once more (`-after7`) and
  compare: a name that is new is either a defect of the rule (report it; do not bend
  the test) or an expectation that pinned the reduction of `.reduce` without the rule
  (name it and say what it pinned; do not edit it: the session decides).
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
- **A linear program is unchanged bit for bit** (mode `.full` does not run the rule: §7.8
  "runs in `.reduceMILP` alone … until its group passes the zero-pivot oracle"; and the
  overlay, empty, must change nothing anywhere: no result, no order of steps, no cost
  that a profile would see on the netlib instances: say what the indirection costs).
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The proofs for this group are
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/DoubletonEquations.lean`
  (compiled; summary at the end): where they refute a row's wording, build what is
  proved and list the difference as an open choice.
- Each of steps 1 to 6 is reviewed alone afterwards ("Opus 5.5 · high, this step") from
  its kit, and the group by a fresh reviewer: make each kit a state that stands by
  itself (compiles, the suite green), and say in the report what each step does NOT yet
  do.
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPCoreTests/DoubletonFindingTests.swift` (suite
  `DoubletonFindingTests`; after the last kit), its red output in `S/logs`, named in the
  report, no repair. The same for a finding about your own steps that you do not repair
  (a row's claim that is false, a limit of the rule).
- **The owner's rule on defenses: a safety test must not refuse a healthy case; weaken by
  the measured error instead, and say the cost with numbers.** It applies to the
  integrality test of step 3 and the 1e8 limit of step 5.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-mpr03.md`, so a stop loses
  nothing. **Your final message is at most 50 lines**: model id, open choices first, then
  per step one or two lines (clock, tests red/green, what was built), findings, the
  names against before, what you did not check. Everything longer is in the report file.

## Points the rows leave open (build the nearest reading, list each as an open choice)

- Row 1 (the overlay): `columnOverlay: [Int: [(row: Int32, value: Double)]]` and
  `entries(ofColumn:)`, "used by every reader of a column": list every reader you
  changed (grep the workspace and the rule files for direct reads of the compiled
  column arrays) and every one you left, with the reason. `assemble()` writes an
  overlaid column from the overlay: in which order are its entries written (the
  reduced problem of an identity overlay must be IDENTICAL: same entries in the same
  order, same bits)? The row's test is green against a stub only if the stub is the
  identity: make it red by a stub whose `entries(ofColumn:)` ignores the overlay while
  `assemble()` reads it (or the other way round), and add tests that an overlay which
  DIFFERS is seen by each reader (a changed value, a dropped entry, a new entry).
  A dictionary's iteration order must never reach a result (determinism).
- Row 2 (the row view): `entries(ofRow:)` reads the original row, takes overlaid values,
  skips dropped entries, appends the fill recorded in `rowFill`. What is `rowFill`
  exactly (per row, the columns that gained an entry there), who keeps it in step with
  the overlay (one function that edits both, so the two views cannot disagree), what
  happens when a fill entry is later dropped, or a dropped entry comes back, and is the
  order of a row's entries deterministic? The activity bounds, row counts and column
  counts the workspace caches (M1's activities, the singleton queues, the hashes of the
  duplicate rules): which of them must be told of an overlay edit, and how (say what you
  invalidate; a stale cache here is the defect to fear: test each cache you find).
- Row 3 (`doubleton(row:)`): which column is removed: "the continuous one (of two: fewer
  other entries, then lower index); two integers only if `a_k/a_j` and `b/a_j` are
  integral to 1e-9"; `doubletonMaxColumn` = 4 other entries. **The proofs (D8) refute
  "integral to 1e-9" as a safe test by itself:** with |x_k| ≤ M and
  d = |q − q̂|·M + |p − p̂| the rounded x_j misses row i by up to |a_j|·d, attained. So
  build: the ratio test of the row (1e-9), AND the miss bound `|a_j|·d` at or below the
  feasibility tolerance with d < 1/2 over the box of x_k (an infinite box passes only
  with exact ratios, q == q̂ and p == p̂ in doubles); say how many of your test models
  the second test refuses that the first accepts (the owner's rule: the cost in
  numbers), and list it as an open choice with the row's bare reading. Both integer, q
  integral and p not: the row has NO integer point (D6 (c)): the row says `nil`; say
  whether you return `nil` (another rule, M3, then finds the row infeasible: check that
  it does) or report infeasible. Neither ratio integral in either role (D6 (d), "x_j is
  the one whose substitution keeps integrality": try both roles): `nil`, and NOT
  infeasible (2x_j + 3x_k = 5 has the point (1, 1)). A mixed pair removes the
  continuous column, never the integer one (D6 (e)). A row that is an inequality or a
  range is not a doubleton (D9 (f)). What "active" means for the two columns (not
  removed, not fixed: a fixed column in the row makes it a singleton for another rule),
  and that `allows(_:column:)` is asked (MPR-01).
- Row 4 (bounds): through `x_j = (b − a_k·x_k)/a_j`, intersected with x_k's own by
  `setBounds`, rounded inward for an integer x_k, "the step remembers which column
  supplied each end" (MPR-04 needs it for the basis). **The proofs: for q = a_k/a_j > 0
  the UPPER bound of x_j gives the LOWER end of x_k (the design's "ends swapped when
  a_k/a_j > 0" is right); for q < 0 lower gives lower. The row's "opposite signs swap
  the ends" is true only relative to its first example: word the test by which bound of
  x_j supplies which end** (the examples: `x + 2y = 4`, x in [0, 2], y in [0, 5]: y in
  [1, 2], lower end from x's upper bound, upper end from x's lower; `x − 2y = −2`, x in
  [0, 2]: y in [1, 2], lower from lower, upper from upper). Rounding: a transferred end
  computed in doubles can be off by an ulp: D9 (e): an end too tight LOSES points (a
  lower end 1 computed as 1 + 1e-12 and rounded up to 2 for an integer x_k loses y = 1):
  round an integer end with the tolerance the workspace already uses for integer bounds
  (`integerSnap` or what `setBounds` does: read it), and say which way a continuous end
  errs and what that costs (x_j may leave its bound by |q|·ε: D9 (e)). An infinite
  bound of x_j gives no end; crossed bounds after the intersection: `.infeasible`, by
  the workspace's own rule.
- Row 5 (the substitution): the other rows of column j through the overlay
  (`a_rk ← a_rk − a_rj·q`: an existing entry changes, a missing one is fill, a result of
  exactly 0 or below what tolerance is dropped? say; D2), both row bounds shifted by
  `−a_rj·p`, `c_k ← c_k − c_j·q`, the constant `+ c_j·p` (D3), row i and column j
  removed, the step `.doubleton(row:removed:kept:…)` recorded with everything `expandPrimal`
  (row 6) and MPR-04 need (the original a_j, a_k, b, the original column j and c_j, which
  column supplied each end). "Not made if a coefficient would break the 1e8 limit": §7.8:
  "no new coefficient differs from the old ones of its row by more than 1e8 in ratio":
  a judgement (D9 (d)), build it as the design says and say what it compares exactly
  (the new |a_rk| against the largest and smallest magnitudes of row r before?); when
  the substitution is not made NOTHING has changed (decide before the first write). The
  order in which doubletons are taken in a pass, a column that is in two doubleton rows,
  a chain (x1 → x2 → x3: the overlay of an overlaid column), the work limit of the pass,
  and where the rule runs in `runPasses` ("doubletons after P6"), gated by
  `.doubletonEquations`.
- Row 6 (`expandPrimal` / `reducePrimal`): `x_j = (b − a_k·x_k)/a_j` with the ORIGINAL
  a_j, a_k, b of the step (after earlier steps: the row as it was when the rule fired,
  i.e. with overlaid values if an earlier doubleton changed a_k: record the values
  used); for two integers x_j is `p̂ − q̂·x_k` rounded (D8): say what you write; steps
  are undone in reverse order. "100 hand-seeded models: `maxViolation` ≤ 1e-9 and the
  objective reproduced to 1e-9": relative or absolute? Say, and report the largest
  seen. Also compare the reduced problem's optimum with the original's on small models
  where both can be solved (the tests of MPR-01/02 show how: `IntegerEnumeration`, or
  the engines the Core tests may call: Core cannot see the simplex: say what you used).
- Row 7 (generator): the planted column kind `.doubleton`: read how the other plants of
  `Generators.swift` keep the known point and objective ("costs and row bounds
  compensated"), `plantedDoubletonsKeepTheKnownPoint` in `FixtureTests` (100 seeds) and
  `plantedDoubletonsAreRemoved` (100 instances, explicit `rules`: count how many plants
  the rule removed and how many it refused and why; fail if none is removed).
- Determinism everywhere: the same reduced problem and the same steps for the same
  input, whatever the dictionary's order.

## What the proofs settle (`verification/lean/DoubletonEquations.lean`, compiled, 78 theorems)

- **D1.** For a_j ≠ 0 the row holds exactly when x_j = p − q·x_k (p = b/a_j, q = a_k/a_j).
- **D2.** Another row's activity under the substitution: `(a_rk − a_rj·q)·x_k + rest +
  a_rj·p`; each side alone shifts by `−a_rj·p`; fill (`a_rk` was 0) and cancellation
  (new coefficient 0: the row no longer depends on x_k).
- **D3.** The objective: `(c_k − c_j·q)·x_k + … + c_j·p`.
- **D4.** The bounds, per end and per sign of q (see row 4 above), with infinite bounds.
- **D5.** For ANY number of other rows and columns: a feasible point of the original,
  x_j dropped, is feasible for the reduced problem with the same value; a feasible
  point of the reduced problem expands to a feasible point of the original with the
  same value; same infeasibility, same attained values (hence unboundedness), optimal
  points map to optimal points; inward rounding for an integer x_k changes no feasible
  point. `D5_example` (usable for row 5's hand model): `x_j + 2x_k = 4`,
  `x_j + x_k + x_l ≤ 10`, `x_k − x_l ≥ −3`, min `3x_j + x_k + 2x_l + 5`, x_j in [0, 2],
  x_k in [0, 5], x_l ≥ 0 reduces to `−x_k + x_l ≤ 6`, the second row unchanged, cost
  `−5x_k + 2x_l + 17`, x_k in [1, 2].
- **D6.** Integrality: (b) two integers with p and q integers keep integrality; (c) q
  integer, p not: no integer point; (d) roles: `2x_j + x_k = 3` must not remove x_j,
  `x_j + 2x_k = 3` may; `2x_j + 3x_k = 5`: neither role, yet feasible; (e) removing the
  integer column of a mixed pair gains a point.
- **D7.** The integers in [lo, hi] are those in [⌈lo⌉, ⌊hi⌋]; crossed means none.
- **D8.** The tolerance: see row 3. Not stated as a theorem: the effect of the rounded
  x_j on the OTHER rows (|a_rj|·d by the same argument): your miss test should take the
  largest |a_rj| of column j into account, or say that it does not.
- **D9, where the claims stop.** (a) a_j = 0; (b) row i rewritten is `0 = 0`: removed,
  not kept; (c) three columns; (d) the 1e8 limit: a judgement, not proved; (e) rounding
  of a transferred end; (f) an inequality treated as an equation loses points and the
  optimum.
- Not proved: anything about doubles; the duals and the basis (MPR-04).
