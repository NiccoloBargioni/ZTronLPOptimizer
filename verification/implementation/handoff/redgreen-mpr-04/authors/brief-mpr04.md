# Brief: group MPR-04 (doubleton equations: the postsolve of duals and basis), steps 1 to 5

You are the author of five steps (MPR-04.1 to MPR-04.5, all "Fable 5.2 · xhigh") of a
Swift 6 LP/MILP solver package. Group MPR-03 built the rule of design §7.8 (an equality
row with two active columns removes one of them by substitution), its column overlay and
its primal postsolve. This group builds what a linear program needs to use the rule: the
dual of the removed row (steps 1, 2), the basis (3), the zero-pivot oracle on planted
instances (4), and then the switch that puts the rule into the DEFAULT rule set of an LP
presolve (5). **State your exact model id in the first line of your final message.**

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/149215044765/scratchpad/mpr04`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg`: the repository's
  sources with group MPR-03 as its author left it (its seven kits; not yet reviewed:
  its step reviews run beside you in frozen copies; a defect you meet in MPR-03's code
  is a finding, see below, not something to repair). Other agents build other copies and
  an iOS Simulator of the owner's is running: a build that is slow by the machine's load
  is noted with its seconds and does not count against a step's clock. `S/base` is the
  copy the kit script compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: `SPECIFICATION-v0.2.md`:
  design §7.1, §7.7, §7.8; the rows in §12 under "##### MPR-04", also in `S/rows.md`;
  `verification/implementation/NOTES.md` on the presolve workspace, the postsolve
  (`expandPrimal`, `expandDuals`, `expandBasis(_:duals:)`), the zero-pivot oracle and
  `usedRulesBeyondV01`). No git command that changes anything. No downloads. Do not call
  `lean`, `lake` or `elan`.
- **Read first:** `S/authors/report-mpr03.md` (MPR-03's author: what the step
  `.doubleton(…)` records, its open choices, its findings), then
  `S/authors/lean-duals-REPORT.md` (the proofs for THIS group: they refute the rows in
  four places: its last section, "What the Swift author must do differently from the
  rows", is part of this brief), then the theorems you build on in
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/DoubletonDuals.lean`
  (compiled by the session; 122 theorems; names Y1 to Y9).
- **One kit per step:** right after a step is green run
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/149215044765/scratchpad/mpr04 /private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg MPR-04.k`.
  Finish a step before you start the next. A kit is made only on a green tree (do not
  chain the kit command after the test run with `;`).
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; builds and test
  runs count unless slow by the machine's load: then say the seconds). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/MPR-04.k-red.log`), then the
  code, then green (`-green.log`). A test green before the code is a confirmation: say so
  by name. Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift`,
  `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`
  (continue in a file of its own as an extension of the same suite if MPR-03's author
  did so; say so), `Tests/ZTronLPSimplexTests/DoubletonRoundTripTests.swift` (new). A
  constant stands only in the target's `Constants.swift` (lint rule D14). The smallest
  edit in another file of `Sources/ZTronLPCore/Model/` is allowed and named in the
  report. Commands: `cd PKG && swift test --filter ZTronLPCoreTests.PresolveTests` (and
  the suite MPR-03 continued in), from step 4 also
  `--filter ZTronLPSimplexTests.DoubletonRoundTripTests`; at each kit both pass in full.
- **Before step 1** run, once each, `--filter ZTronLPCoreTests`, `--filter
  ZTronLPSimplexTests`, `--filter ZTronLPBranchAndBoundTests` and `--filter
  ZTronLPOptimizerTests` (logs `S/logs/core-before.log`, `simplex-before.log`,
  `bb-before.log`, `optimizer-before.log`; they take minutes and do not count against a
  step's clock) and list the failing names of each with
  `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` into
  `S/logs/<target>-names-before.txt` (names in them fail on purpose: findings of earlier
  groups kept red). If MPR-03's author left `-after7` logs of the same four in
  `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/logs` and no source changed
  since, use those as "before" and say so.
- **Steps 1 to 4 change nothing for any caller that does not name the rule** (it is not in
  `.all` until step 5): after step 4 the four targets have the same failing names as
  before. **Step 5 changes the DEFAULT LP presolve** (`Simplex` with presolve on runs
  `.all` in mode `.full`): run the four again after it (`-after5`) and compare by name:
  a name that is new is either a defect of the rule or its postsolve (report it with the
  model; do not bend the test; if the default would give a WRONG ANSWER anywhere, the
  step is not snapped: stop and report: the owner decides), or an expectation that
  pinned the reduction without the rule (name it and say what it pinned; do not edit
  it: the session decides). Also after step 5: a release run of the row's suites if a
  row says "(N in debug)" (row 4: 100 planted instances, 30 in debug: the 100 are
  only checked in release: `swift test -c release --filter
  ZTronLPSimplexTests.DoubletonRoundTripTests`, once, after the kit; its log in
  `S/logs/MPR-04.4-release.log`), and the 13 netlib instances with the rule on: how many
  doubletons the rule takes on each, and that presolve on and off agree (the row's
  `netlibRoundTrips`, "if PRE-19 exists": say whether it does; if not, write the
  comparison as a test of your own in the Simplex tests).
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** Where the proofs refute a row's wording, build
  what is proved and list the difference as an open choice.
- Each of steps 1 to 4 is reviewed alone afterwards ("Opus 5.5 · high, this step") from
  its kit, and the group by a fresh reviewer: make each kit a state that stands by
  itself (compiles, the suites green), and say in the report what each step does NOT
  yet do.
- **A defect you notice in code that is not your step's** (MPR-03's rule, its overlay, an
  older rule's postsolve): finish and snap your step, then one bare failing test in
  `Tests/ZTronLPCoreTests/DoubletonFindingTests.swift` (suite `DoubletonFindingTests`:
  MPR-03's author may have made the file: add to it; after the last kit, or in the kit
  of the step if the file is already in the lane), its red output in `S/logs`, named in
  the report, no repair. The same for a finding about your own steps that you do not
  repair (a row's claim that is false, a limit of the rule).
- **The owner's rule on defenses: a safety test must not refuse a healthy case; weaken by
  the measured error instead, and say the cost with numbers.**
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-mpr04.md`, so a stop loses
  nothing. **Your final message is at most 50 lines**: model id, open choices first, then
  per step one or two lines (clock, tests red/green, what was built), findings, the
  names against before (after 4 and after 5), what you did not check. Everything longer
  is in the report file.

## What the proofs change in the rows (build this, not the rows' wording)

The rows say: "x_j basic (x_k not at a bound that x_j supplied)" takes the first formula,
`y_i = (c_j − Σ_{r≠i} a_rj·y_r)/a_j`; a "transferred bound" takes the second,
`y_i = (c_k − Σ_{r≠i} a_rk·y_r)/a_k`; the basis follows; "without duals: x_j basic".

1. **One "came from x_j" flag does not decide.** When the reduced box of x_k is a point
   whose lower end was supplied by x_j and whose upper end is x_k's own (or the other way
   round), the case depends on the SIGN of the reduced problem's reduced cost of x_k
   (`Y4d_wrong_end_refuted`, `Y4d_choose_is_right`). The rule to build
   (`Y5_choose`, `Y8_choose`): compute d'_k = c'_k − Σ a'_rk·y_r on the reduced problem
   (the same number as d_k after the first formula: Y2). x_k basic, or nonbasic free:
   x_j basic, first formula. Otherwise take the END: where the two ends of x_k's reduced
   box differ, the status names the end (never the sign of a d'_k that rounding could
   flip); where they coincide: lower if d'_k > 0, upper if d'_k < 0, and for d'_k = 0
   either (the two formulae then agree: `Y4d_formulae_agree_iff`): say which you take
   and with what tolerance "= 0" is read. THAT end supplied by x_j: x_k basic, x_j
   nonbasic at the bound of its own that supplied the end, second formula. Otherwise:
   x_j basic, first formula. **The step must carry the supplier of each end separately**
   (MPR-03.4 was briefed to record "which column supplied each end": read what it
   records; a tie of the two suppliers, both bounds give the same end, may go either
   way: Y4 (c)).
2. **"x_k as it was" is false in the fixed case.** The status written for x_k is that of
   the chosen end against x_k's bounds BEFORE the step (`.fixed` only if those are
   equal); never copy `.fixed` or `.atLower` from the reduced basis
   (`Y4d_status_as_it_was_refuted`). The same for x_j (`.fixed` when l_j = u_j).
3. **"Without duals: x_j basic" is false as a usable rule** (`Y7_always_xj_basic_refuted`:
   `x_j + x_k = 4`, x_j in [0, 2], x_k in [0, 5]: the basis is nonsingular, its basic
   solution (4, 0) or (−1, 5) is infeasible). Build the same rule as in point 1 with
   d'_k = 0 (`Y7_without_duals`). In the fixed case the result is a primal feasible
   basis that need not be optimal (`Y7_fixed_case_undecided`): promise no zero
   iterations there, and say so in the doc comment.
4. **A free row whose logical is nonbasic "free, at 0"** (another row r with an entry in
   column j) has activity a_rj·p in the original, not 0 (`Y5_free_row_refuted`): its dual
   is 0 and stays right; the status is wrong. Say what the workspace does with such a
   row today (does a free row survive to the reduced problem at all? P1 removes free
   rows: then show it by a test and say so), and if one can reach the rule, what you
   write.
5. True as the rows say: the identity d_k − q·d_j = d'_k and every other reduced cost
   unchanged for ANY y_i (Y1); first formula: d_j = 0, d_k = d'_k (Y2); second formula:
   d_k = 0, d_j = −d'_k/q with the sign of the bound x_j rests on, in all four cases of
   the signs of q and of the end (Y3); KKT comes back for any number of other rows and
   columns (Y5); the expanded basis has m basic columns, is nonsingular and spans; it
   fails only at a_j = 0 or a_k = 0 (Y6); the expanded basis is optimal, ties included
   (Y8). The logical of row i: nonbasic and `.fixed` (the row is an equation).
6. **Where the claims stop (Y9):** an inequality row; a third column; **a bound rounded
   for an integer x_k: Y3 to Y8 are for the LP** (mode `.full`): in `.reduceMILP` no
   duals or basis are promised: say what `expandDuals` / `expandBasis` do with a
   doubleton step there (return what? the search on the reduced problem, MPR-02, never
   asks: check that it does not, and do not trap). Nothing in the proofs is about
   doubles: the formulae add the rounding of their own sum and one division (Y9 (d)):
   measure the largest |d_j| (first formula) and |d_k| (second) you see on the planted
   instances and say it against the row's 1e-9.
7. Tests the proofs ask for, beside the rows': the instance `x_j + x_k = 4`, x_j in
   [0, 2], x_k in [0, 2] with cost +x_k and with cost −x_k (the fixed case: each must
   end with feasible duals); `x_j + x_k = 4`, x_j in [0, 2], x_k in [0, 5] with and
   without duals; a model with q < 0; both statuses of point 2; `Y8_example` (a model
   with two other rows and one other column: read it in the Lean file and use it as row
   3's hand model). Do not count on random planted models to hit the fixed case: count
   how many of the 100 planted instances reach each branch of point 1 (x_j basic by a
   basic x_k; by an own bound; transferred end; fixed case by sign) and write the counts
   into the report; a branch that no planted instance reaches needs its hand-built test.

## Points the rows leave open (build the nearest reading, list each as an open choice)

- Rows 1, 2: "the original c_j and column j" / "the original c_k and column k": after
  earlier steps the column as it was WHEN THE RULE FIRED (with overlaid values if an
  earlier doubleton changed it), and the y_r of the rows as they are when this step is
  undone (steps are undone in reverse order: the duals of rows removed by LATER steps
  are already back; rows removed EARLIER are not yet: their entries in column j count
  as what? Read how the other dual postsolves of `Presolve.swift` treat this (a row
  singleton's, a free column singleton's, P6's) and do the same; say it). Rows whose
  bounds the substitution shifted by −a_rj·p: their duals are unchanged (Y1); the
  constant c_j·p does not touch duals. The sign convention of duals and reduced costs
  in this package (min/max, `d = c − Aᵀy`): read it where `expandDuals` documents it;
  do not guess.
- Row 3: where `expandBasis(_:duals:)` gets the reduced cost from when duals are given,
  and the tolerance for "d'_k = 0" (the dual feasibility tolerance of
  `Constants.swift`, or exact 0: say; a tolerance here cannot give a wrong basis, only
  a different admissible one: Y4 (c) and `Y4d_formulae_agree_iff` say the tie is free
  only AT 0: so with |d'_k| ≤ tol and the "wrong" end you get a dual infeasibility of
  at most tol·max(1, 1/|q|): say the number). `doubletonsPostsolveTheBasis`: "m basic
  columns, and duals feasible and complementary, on 100 planted doubleton instances":
  to what tolerance, relative or absolute: say, and report the largest seen. Core
  cannot see the simplex: where do the reduced problem's optimal duals and basis come
  from in a Core test (MPR-01/02 and the older postsolve tests show how: a tiny exact
  solver, enumeration of bases, or hand models)? If the row's test can only be written
  in the Simplex tests, write it there and say so.
- Row 4: "the zero-pivot oracle with `rules: .all` plus `.doubletonEquations`, mode
  `.full`, both methods": read the oracle the other rules passed (PRE-19 or the round
  trips of `PresolveRoundTripTests` in the Simplex tests) and use its helper; "presolve
  on and off agree to 1e-9" (objective; relative or absolute: say); "the postsolved
  basis warm-starts `Simplex(method, presolve: false)` to `.optimal` in 0 iterations":
  **the proofs promise this only outside the fixed case WITH duals** (point 3): if an
  instance needs iterations, find out which branch it is: a fixed case without duals is
  the row's claim refuted (then the test asks 0 iterations where the proofs promise
  them and counts the others, and the row's wording goes to the finding suite as a red
  test); anything else is a defect to repair before the kit. Does MPR-03.7's generator
  plant doubletons whose reduced box is a point? If not, add hand-built ones.
- Row 5: `.doubletonEquations` joins `.all`; `usedRulesBeyondV01` covers it (read what
  it is for: the report of rules a result used). "The two invariant suites of
  `PresolveTests`": name them. **What changes for a user with this step:** the default
  LP presolve takes doubletons: on the 13 netlib instances, how many per instance, the
  objective with and without to the last digit, iterations and factorizations with and
  without, and the time of the presolve itself; MPR-03's 1e8 limit: how many
  substitutions it refuses there. If an instance gets a different status or an
  objective different beyond 1e-9 relative: do not snap step 5; report.

## What MPR-03 left for this group

MPR-03 is built: seven kits, the lane is its kit 7 (`S/base` is that state). Read
`S/authors/report-mpr03.md` in full before the clock (580 lines and two sections added at
the end for steps 6 and 7): it says what the step `.doubleton(…)` records. What matters
most here:

- **Placeholders you replace:** `expandDual` leaves 0 for the removed row's dual and the
  basis has x_j basic for a doubleton step ("duals and basis are placeholders until
  MPR-04"). The primal side is done: `expandPrimal` undoes a continuous pair from b, a_k,
  a_j as recorded when the rule fired, an integral pair as p̂ − q̂·x_k (not rounded).
- **Rows as recorded:** P5 (slack column) and P6 (free column singleton) steps taken in a
  row that a substitution rewrote keep that row in a side table
  (`Presolve.rowsAsRecorded`, by step index; empty on every run without a doubleton).
  THEIR dual and basis postsolve must read the recorded row too wherever it reads the
  row of the original problem: check each (a test: a P5 or P6 step after a doubleton in
  the same row, duals and basis back, KKT on the original); a place that still reads
  the original row is a defect of MPR-03.6 in code you now extend: repair it in the step
  that needs it, test first, and name it in the report.
- **The supplier of each end** (your point 1 needs it per end): read in the report of
  step 4 what the step records ("the step remembers which column supplied each end") and
  say in your report whether it is enough or what you added.
- **The rule is in the pass since MPR-03.6** (`runPasses` calls it after P6), gated by
  `.doubletonEquations`, which is in `Rules.milp` and NOT in `.all`: so mode `.full`
  under `.all` (every LP solve with presolve) does not run it until your step 5.
- **How older pins were treated when the rule entered `.reduceMILP` (the session's
  decision; the same holds for your step 5 when the rule enters `.all`):** a test that
  pins "what it was before a group" or whose subject is another rule KEEPS ITS NUMBER
  AND ITS ASSERTIONS and names the rule set without the member (`.all` minus
  `.doubletonEquations`), with a comment naming the step and a TWIN with the rule on
  that pins the measured new value; each such test is listed in the report with its
  line. Six tests were treated so in MPR-03.6 (three fingerprints, two tests on
  `withdrawnAndFeasible`, the probing floor): look at how, and do the same. **Not
  covered by that decision: a status that changes, an objective that moves by more
  than 1e-9 relative, a postsolved basis that no longer warm-starts in 0 iterations
  where a test asked it, a round trip that fails: stop without the kit of step 5 and
  report.** Step 5 will move many pins (every LP test with presolve on a model that
  holds a doubleton equation): count them first (the four targets against "before"),
  and if more than about 20 tests need the edit, stop before editing and report the
  list: the session decides whether the default changes in this run.
- The generator's `.doubleton` plant (MPR-03.7) is outside `allCases` and `everyKind`
  (a list `plantable`): 400 plants on 100 instances were all substituted; the planted
  instances were NOT yet run in a search, under `Rules.milp`, or through the simplex:
  your row 4 is the first to do it.
- Open choices of MPR-03 that touch you: the integral pair is undone without rounding;
  a cancellation is dropped at 4 rounding units; the 1e8 limit compares a written
  coefficient with the smallest and largest entry of its row; continuous ends are not
  widened (about 2 ulp): a transferred end can therefore be off by ulps from the bound
  the basis status names: your tests of "x_j at the bound that supplied the end" must
  read the primal value from `expandPrimal`, not assume the bound to the last bit.
