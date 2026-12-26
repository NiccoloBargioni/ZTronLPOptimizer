# Brief: group PRE-23 (MILP presolve rule M3, integer rows), steps 1 to 5

You are the author of five steps (PRE-23.1 to PRE-23.5, all "Fable 5.2 · high") of a Swift 6
LP/MILP solver package. The presolve lane has the MILP rules M1 (bound tightening, PRE-21)
and M2 (PRE-22) and the mode `.reduceMILP` (MPR-01, MPR-02); this group adds M3: a row
whose active columns are all integer and whose coefficients share a divisor g has its
bounds rounded inward to multiples of g (design §7.3, "M3 — Integer rows").

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/pre23`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg` (its `Sources` and
  `Tests` are the repository's as of now; built in debug; a copy of your own: other
  agents build other copies at the same time, so a build can be slower than usual; note
  it, it does not count against a step's clock). `S/base` is the copy `snap.sh` compares
  with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there: design §7.3 and §7.4 (the pass order: "M3 after integer
  rounding"), the rows in §12 under "##### PRE-23", and the rows of PRE-21, PRE-22,
  MPR-01 with their "Built and applied" notes, which say how M1 and M2 were fitted in;
  `verification/implementation/NOTES.md` has the lane's knowledge: search it for "M1",
  "M2", "reduceMILP", "shifted"). No git command that changes anything. No downloads. Do
  not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh PRE-23.k`. Finish a
  step before you start the next.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/PRE-23.k-red.log`), then the
  code, then green (`-green.log`). A test green before the code is a confirmation: say so
  by name. Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` and
  `Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (2,624 lines: if the lint's file limit
  is near, continue in `PresolveMILPTests+IntegerRows.swift` as an extension of the same
  suite; say so). The flag `Presolve.Options.Rules.integerRows` exists already
  (`Presolve.swift`, bit 13) and is not in `.all`; step 5 adds it. Command:
  `cd PKG && swift test --filter ZTronLPCoreTests.PresolveMILPTests`; at each kit that
  filter passes in full. Before step 1 run the whole Core test target
  (`--filter ZTronLPCoreTests`, log `S/logs/core-before.log`) and list its failing names
  with `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` into
  `S/logs/core-names-before.txt` (names in it fail on purpose: findings of earlier
  groups kept red); run it again after step 5 (`S/logs/core-after.log`) and compare: the
  same names, and nothing of yours among them. **Step 5 changes `.all`:** after it run
  also `--filter ZTronLPBranchAndBoundTests` and `--filter ZTronLPOptimizerTests` once
  each before and after (logs `bb-before.log`, `bb-after.log`, `optimizer-before.log`,
  `optimizer-after.log`; they take minutes; they do not count against the step's clock)
  and compare the failing names: a name that is new after step 5 is either a defect of
  the rule (report it; do not bend the test) or an expectation that pinned the reduction
  without M3 (name it and say what it pinned; do not edit it: the session decides).
- "Validity by enumeration" (row 5): `IntegerEnumeration.feasiblePoints(of:)` and the
  `randomMILP` family the suite already uses for M1 and M2 (`PresolveMILPTests.swift`
  near line 472 to 520): take the same family and seeds so the rules compare on the same
  models; **the test compares the rule on and off** (the same presolve with and without
  `.integerRows`), counts how many of the 200 models the rule changed at all, and fails
  if that count is 0 (a test that the rule never fires proves nothing: say the count in
  the report; if the family rarely gives a row with a common divisor, add planted rows
  as the rows of the group allow: "instances with integral data").
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a numeric literal as a tuning constant (the 1e-9, the 10⁶) may stand only in
  a file named `Constants.swift` (`Sources/ZTronLPCore/Constants.swift`; tests are
  exempt).
- **Nothing existing changes** beyond the two files and `Constants.swift`: if the pass of
  `.reduceMILP` or of `.boundsOnly` needs a line to call the rule, that line is in the
  files the pass lives in (`PresolveWorkspace.swift` or `Presolve.swift`): allowed, the
  smallest edit, named in the report.
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The proofs for this group are in the section
  "What the proofs settle" at the end of this brief: where they refute a row's wording,
  build what is proved and list the difference as an open choice.
- Points the rows leave open (build the nearest reading, list each as an open choice):
  - Row 1: "integral to 1e-9" is a test in doubles on `s·a`; the proofs say what an
    almost-integral coefficient costs (R7 (a)): say which reading you build (the row's:
    within 1e-9 of an integer; or exact: `(s·a).rounded() == s·a`), why, and test the
    row's four examples and one coefficient that is integral only within the tolerance.
    "Active columns": the columns the workspace still has in the row (not fixed, not
    removed). A row with no active column, or with every coefficient 0: `nil`.
  - Row 2: Euclid on `Int64`: a scaled coefficient beyond what `Int64` holds exactly
    (|s·a| ≥ 2⁵³ loses integrality in a double before it overflows) must give `nil`, not
    a trap: say the bound you use and test it.
  - Row 3: "on the shifted bounds": find how M1 and M2 read a row's bounds with the fixed
    columns taken out and do the same. The proofs say the tolerance t = 1e-9 can move a
    bound OUTWARD by up to g·t (R5 (b)): a presolve rule must never loosen a row: write
    the new bound only when it is tighter than the old one by more than the workspace's
    own tolerance for "a bound was tightened" (find what M1 uses), and say what you did.
    "Counts as bounds tightened": the record M1 writes (`record(…, boundsTightened:)`).
    An equality row or a range row is rounded on both sides. An infinite side stays
    infinite.
  - Row 4: crossing after rounding is `.infeasible` through the path the other rules use
    (find how M1 reports a crossed row); with the tolerance the claim is still sound
    (R4). A row with a continuous active column is left alone, also when that column's
    coefficient is 0 in the active part (say what "active" means there).
  - Row 5: where `.integerRows` runs in each mode: §7.4 and MPR-01.3 say "M3 after
    integer rounding" in the pass of `.reduceMILP`; say where it runs in `.boundsOnly`
    and in `.reduce` (LP rules: is M3 allowed there? the rule table of §7.7,
    `allows(_:column:)`), build what the specification says, list what it leaves open.
  - Postsolve: M3 changes row bounds only; the reduced problem's solutions are the
    original's (R2), and duals are not promised for MILP modes: say what the postsolve
    record of the rule is (if M1 writes none for a row-bound change, none).
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPCoreTests/PresolveIntegerRowsFindingTests.swift`
  (suite `PresolveIntegerRowsFindingTests`), its red output in `S/logs`, named in the
  report, no repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-pre23.md`, so a stop
  loses nothing. **Your final message is at most 45 lines**: open choices first, then per
  step one or two lines (clock, tests red/green, what was built), findings, names
  against before, how many of the 200 models the rule changed, what you did not check.
  Everything longer is in the report file.

## What the proofs settle (`verification/lean/IntegerRows.lean`, compiled; its report is `/private/tmp/claude-501/s/642156962994/scratchpad/pre23/lean/REPORT.md`: read it first)

- **R1, R6.** If `s·a_j` is an integer c_j for every active column (s > 0) and G divides
  every c_j, then with g = G/s the activity at every integer point is g times an integer.
- **R2.** For g > 0 and an activity g·n: `g·n ≤ ru` exactly when `g·n ≤ g·⌊ru/g⌋`, and
  `rl ≤ g·n` exactly when `g·⌈rl/g⌉ ≤ g·n`: the rounded row holds at exactly the integer
  points of the row as given; the rounded bounds are inside the given ones.
- **R3.** Any common divisor is valid; the gcd gives the tightest rounding.
- **R4.** Crossed rounded bounds mean no integer point; the claim stays sound with the
  tolerance (`⌊ru/g + t⌋ < ⌈rl/g − t⌉` for any t ≥ 0 means no multiple of g in [rl, ru]).
- **R5, the tolerance t = 1e-9.** It never loses a point (the code's bound is never
  tighter than the exact rounding), **but it can move a bound OUTWARD**: when `ru/g` is
  within t below an integer k the row's formula gives g·k > ru (by at most g·t; with
  g = 10⁶ and ru = 2999999.9995 the bound becomes 3000000, outward by 5·10⁻⁴, and x = 3
  passes where the row as given refuses it). **With `min(ru, …)` and `max(rl, …)` the
  row is never loosened and no multiple of g is lost** (`R5b_min_keeps`): build that.
- **R7, where the claims stop.** (a) A coefficient that is integral only within the
  tolerance: `2x + (4 + 1e-10)·y ≤ 7` rounded to 6 loses the point x = 3 − 2·10⁹,
  y = 10⁹ (activity 6.1): the rounding is proved only for coefficients that are EXACTLY
  g times an integer; with `|a_j − g·k_j| ≤ ε` and `|x_j| ≤ X` the activity is within
  n·ε·X of a multiple of g (`R7a_near_multiple`). So either the test of row 1 is exact,
  or the rule needs bounded columns and a margin of n·ε·X in the rounding: the exact
  test is the nearest safe reading (the rows' examples 0.5, 1.5 times 10 are exact in
  doubles; say which decimal coefficients are not, e.g. is `0.1·10 == 1.0` in doubles?
  test it), list it as an open choice against the row's "integral to 1e-9". (b) A
  continuous column in the row: the rounding cuts off points. (c) The shift: the
  rounding applies to the shifted bound and the shift is put back (7.5 with a fixed
  column at 0.5: shifted 7, rounded 6, put back 6.5); rounding the given bound itself
  cuts off points. (d) G = 0 (a zero row) or g ≤ 0: the rule must not divide; guard
  g > 0.
- Not proved: that the rounded bound is attained (Bézout) in general; nothing about
  doubles (the quotient `ru/g` in doubles can be below the exact quotient: that is what
  t is for).
