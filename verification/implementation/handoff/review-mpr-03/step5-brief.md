# Brief: code review of step MPR-03.5 (the substitution, the step `.doubleton`, the 1e8 limit), this step alone

You are the reviewer the specification names for this step (row MPR-03.5: "Opus 5.5 ·
high, this step"). Five other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/review`,
`MINE` = `REVIEW/step5`.

- `MINE/tree/`: your own frozen copy of the package **as step 5 left it** (steps 1 to
  5 of the group and nothing later), built in debug before you start. Read and build
  only here. The step's tests are in `Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift`
  (find the suite's name there; filter `ZTronLPCoreTests.<that suite>`). The machine is
  heavily shared with other builds: be patient (a build after a source edit rebuilds
  every test product: ten minutes are possible), run one build at a time, prefer reading
  and test code to source mutants (at most five mutants, each a one-line change); never
  run a whole test target: filter. To run a mutant you may edit a file under
  `MINE/tree/Sources` and must put it back byte for byte (originals in `MINE/scratch/`,
  `cmp` at the end; say so in the report).
- `MINE/step.diff`: this step's diff (the step before against this step, file by file).
  `REVIEW/kits/MPR-03.1` … `MPR-03.7`: the files as each step left them (cumulative: a
  file a step did not touch is in the kit of the step that last did), `REVIEW/kits/base/`:
  the files before the group. `REVIEW/group.diff`: the whole group's diff, for context.
- `REVIEW/spec.md`: the rows of MPR-03 and MPR-04 and design §7.8. Your row is MPR-03.5.
- `REVIEW/authors/report-mpr03.md`: the author's report: **read the section of step 5**
  (what was built, the readings the author took where the row leaves a choice, what was
  measured), and at the end "State at the end" and "Not checked".
  `REVIEW/authors/brief-mpr03.md`: what the author was asked ("What the proofs settle").
  `REVIEW/authors/lean-REPORT.md`: the report of the proofs
  (`MINE/tree/verification/lean/DoubletonEquations.lean`, compiled): D1 the row
  `a_j x_j + a_k x_k = b` with `a_j ≠ 0` is `x_j = p − q x_k` (p = b/a_j, q = a_k/a_j);
  D2, D3 another row's activity, both of its sides and the cost under the substitution,
  with fill and with an entry that cancels; D4 the bounds of the removed column become
  bounds of its partner, per end and per sign of q; D5 the two problems have the same
  points, values, infeasibility and optimum, for any number of other rows and columns,
  with inward rounding for an integer partner; D6 two integers with integral p and q keep
  integrality; **where the claims stop**: a ratio that is integral only within a
  tolerance misses the row by up to `|a_j| (|q − q̂| M + |p − p̂|)` (attained); q integral
  and p not: no integer point; neither integral: NOT infeasible; **an integer column
  removed beside a continuous one gains a point**; an inequality treated as an equation
  loses points and the optimum; a bound computed too high loses an integer; the 1e8
  limit is a judgement, not proved. Nothing there is about doubles.
- Do not read from or write to `/Users/admin/Documents/ZTronLPOptimizer`. No sub-agent, no
  `git` command that writes, no background job left, nothing in `/tmp`, no download. Do
  not call `lean`, `lake` or `elan`.

## What to look for

The rule is behind `.doubletonEquations`, a member of `Rules.milp` and not of `.all`:
until step 6 nothing calls it in a pass, and the overlay of steps 1 and 2 is empty on
every run. **Steps 1 and 2 therefore promise that nothing changes by one bit**, and from
step 6 on the rule runs in every presolve that takes `Rules.milp`. Grade each finding
critical, high, medium or low by what can happen to a user: a wrong reduction (a reduced
problem that is not the original's equal by D5: a point or the optimum lost or gained, a
wrong "infeasible", a postsolved point off its row or outside its bounds by more than
1e-9 relative) is critical; a change by one bit where the step promises none, a trap, a
pass that does not end, a healthy case refused where a weaker test would do (the owner's
rule: a defense must not refuse a healthy case: say what it costs in numbers) is high; a
cost that is not what §7.8 and the row say is medium unless you show it is large; a
false sentence in a doc comment or a row not met as worded is medium; the rest low.

1. Does the step do what its row says, as worded? Where the author took another reading,
   is that reading safe, and what does the other reading cost?
2. This step's own risks:
- **The arithmetic of §7.8 against D2, D3** for every other row r of column j:
  `a_rk ← a_rk − a_rj·q`, both row bounds shifted by `a_rj·p`, `c_k ← c_k − c_j·q`, the
  objective constant `+ c_j·p`: the signs, an infinite row bound (stays infinite), a row
  where x_k had no entry (fill: `rowFill` and the column overlay of k both get it), a row
  where the new `a_rk` cancels (dropped "at 4 rounding units": relative to what? an entry
  that is truly non-zero and small beside its neighbours, e.g. 1e-3 − 1e-3·(1 + 1e-13):
  dropped or kept: a dropped true entry is a wrong reduction: bound the error it makes
  in the row over x_k's box and say whether the package's feasibility tolerance covers
  it; an entry kept at 1e-19 beside 1: what do later rules do with it?), column j also in
  the objective only, column k ending EMPTY (then it is a column singleton or an empty
  column for the next pass: are its counts right?).
- **Caches after the substitution**: row and column counts (the next singleton and
  doubleton search reads them), cached row activities of every changed row
  (`RowActivity`: recomputed, updated, or marked dirty?), integer-row marks (a row whose
  every entry was integral may not be after `− a_rj·q`), the duplicate-row hashes, the
  clique table and probing data of an earlier pass. A stale activity after a substitution
  gives a wrong bound later: test: after one substitution on 200 seeded small models,
  every cached quantity equals the one of a FRESH workspace built from `assemble()`'s
  problem.
- **The 1e8 limit** ("not made if a coefficient would break the 1e8 limit"; the author:
  "compares a written coefficient with the smallest and largest entry of its row"): which
  quantity exactly, on which rows (also the cost row, the bounds?), is the refusal total
  (no half-made substitution: some rows rewritten, then refused: check the order: decide
  first, write after), and what was left behind by step 4's bound transfer when it
  refuses? How often does it refuse on the author's 100 models (a count)?
- **The step record** `.doubleton(row:removed:kept:…)`: it must hold b, a_j, a_k AS THEY
  WERE when the rule fired (through the overlay, after earlier substitutions), the
  bounds of x_j before, who supplied each end, and enough for MPR-04's duals (c_j, the
  entries a_rj of column j in the rows as they were). **Rows as recorded**: a P5 (slack
  column) or P6 (free column singleton) step taken EARLIER in a row that this
  substitution rewrites must keep the row it saw (`Presolve.rowsAsRecorded`, a side
  table by step index): is every earlier step that reads "its row" in the postsolve
  covered (also forcing rows, dominated columns, duplicate rows and columns, the
  redundant row's dual, M-rules of the integer presolve), or only P5 and P6? For each
  not covered: can its postsolve read a row this rule changed? A test: such a step, then
  a doubleton in the same row, then the primal postsolve: the original's point.
- A chain: a substitution makes another row a doubleton or a singleton equation; x_k of
  one substitution is x_j of the next; two doubletons sharing a column in one pass; the
  same pair in two rows (parallel rows: after the first substitution the second is a
  singleton equation in x_k: feasible or not by tolerance).
- `Tests/ZTronLPCoreTests/PresolveTests.swift` got `case .doubleton: break` in a helper's
  switch: what does that helper check for the other steps that it now skips here?
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, another test's description),
   and every edit outside the row's four files (the author lists them): is each what it
   says it is?

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout, on the
   state after step 7, as it is: so use nothing that a later step removes or renames:
   check the names you use against `REVIEW/kits/MPR-03.7`):
   `MINE/tree/Tests/ZTronLPCoreTests/ReviewMPR03Step5Tests.swift` with two suites:
   `ReviewMPR03Step5FindingTests` (one bare failing test per finding, red on the tree as
   it is, with a comment saying what fails and by how much; a finding about a sentence
   gets a test that reads the source file and fails while the sentence stands; a cost
   finding gets a count or a ratio that is robust on a loaded machine) and
   `ReviewMPR03Step5ConfirmationTests` (a green test for each thing you checked and
   found sound that the group's tests do not pin, and one that kills each surviving
   mutant). Use only what the tree's test target can see (`@testable import ZTronLPCore`;
   helpers private to another test file: write your own). Run it (`--filter
   ZTronLPCoreTests.ReviewMPR03Step5`); keep the output in `MINE/review.log`. Under 30
   seconds in debug in all. If you have neither a finding nor a confirmation worth a
   test, write no file and say so.
2. `MINE/report.md`: findings first, the most serious first, each with a grade, file and
   line, what happens with the numbers, how you know (ran it / read it), the smallest
   repair you would make (not built), and its test's name; then what you checked and
   found sound; the mutants; plainly what you did not check. Writing this file is part
   of the task: it is a deliverable.
3. Your final message: **at most 25 lines**: your model id; one line per finding (grade,
   where, what, its test); the counts of your test file (tests, red, green); what you
   did not check. No finding is an answer too; do not pad.

## To know

- Red on purpose in the tree, known, not to be reported: 88 older names of the Core
  target (findings of earlier groups kept red). The author wrote no finding file.
- The author's times are wall clock on a heavily loaded machine: do not judge them.
- Step 1 the column overlay; step 2 the row view; step 3 `doubleton(row:)` (which row,
  which column leaves); step 4 the bounds; step 5 the substitution and the step
  `.doubleton`; step 6 the primal postsolve, the rule in the pass and six older tests
  that were edited when it entered; step 7 (the group reviewer's) the generator. A point
  that belongs to another step: one line in your report under "for step N", no test.
