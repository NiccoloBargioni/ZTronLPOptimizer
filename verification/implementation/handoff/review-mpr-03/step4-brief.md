# Brief: code review of step MPR-03.4 (the bounds of the removed column become bounds of its partner), this step alone

You are the reviewer the specification names for this step (row MPR-03.4: "Opus 5.5 ·
high, this step"). Five other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/review`,
`MINE` = `REVIEW/step4`.

- `MINE/tree/`: your own frozen copy of the package **as step 4 left it** (steps 1 to
  4 of the group and nothing later), built in debug before you start. Read and build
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
- `REVIEW/spec.md`: the rows of MPR-03 and MPR-04 and design §7.8. Your row is MPR-03.4.
- `REVIEW/authors/report-mpr03.md`: the author's report: **read the section of step 4**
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
- **Per end and per sign** (D4): with `x_j = p − q x_k` and x_j in [l, u]: for q > 0,
  x_k in [(p − u)/q, (p − l)/q]; for q < 0 the ends swap. Check the four cases with
  finite ends and the eight with one infinite end (an infinite end of x_j gives NO bound
  on that side of x_k: never ±inf arithmetic turned into a finite or NaN bound: 0 · inf,
  inf − inf), and q tiny or huge (a bound of 1e30: written, or treated as infinite by
  the package's convention: which constant?).
- **Rounding.** For a continuous x_k the transferred end is computed in doubles: it can be
  INSIDE the true bound by an ulp or two ("continuous ends are not widened": the author's
  open choice): then a point with x_j exactly at its bound has x_k outside the new box by
  ulps and the expanded x_j of a reduced optimum at that end violates its own bound by
  ulps: harmless at 1e-9 or not: measure the worst over 10,000 random rows (both the
  point lost, in ulps, and the bound violation after expansion). For an integer x_k
  `setBounds` rounds inward: with which tolerance (ceil(v − 1e-9)? a bound computed too
  high loses an integer: the Lean report): build the row where the true bound is the
  integer 3 and the computed one 3.0000000000000004: is 3 kept?
- **Crossing.** The intersection with x_k's own bounds can be empty: what happens (the
  model is infeasible by D5: reported how, with which tolerance; a crossing by 1e-12 from
  rounding on a feasible model, e.g. x_j fixed and x_k's own bound equal to the
  transferred one: refused as infeasible (critical) or accepted as a fixed column)?
- **"The step remembers which column supplied each end"** (MPR-04's dual postsolve
  chooses its case by it): what is recorded when the transferred end EQUALS x_k's own
  bound (a tie: both supplied it; the Lean report of MPR-04 says a tie may go either
  way: fine, but say which is recorded), when the end was rounded inward for an integer,
  when the end is infinite; is the record made from the comparison of the values that
  were actually written?
- Does this step already change the workspace's bounds when called alone (order of
  effects if step 5 then refuses the substitution for the 1e8 limit: are tightened
  bounds on x_k left behind without the row being removed: valid by D4 but then the
  record of "who supplied" belongs to no step: can a later rule's postsolve be confused)?
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, another test's description),
   and every edit outside the row's four files (the author lists them): is each what it
   says it is?

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout, on the
   state after step 7, as it is: so use nothing that a later step removes or renames:
   check the names you use against `REVIEW/kits/MPR-03.7`):
   `MINE/tree/Tests/ZTronLPCoreTests/ReviewMPR03Step4Tests.swift` with two suites:
   `ReviewMPR03Step4FindingTests` (one bare failing test per finding, red on the tree as
   it is, with a comment saying what fails and by how much; a finding about a sentence
   gets a test that reads the source file and fails while the sentence stands; a cost
   finding gets a count or a ratio that is robust on a loaded machine) and
   `ReviewMPR03Step4ConfirmationTests` (a green test for each thing you checked and
   found sound that the group's tests do not pin, and one that kills each surviving
   mutant). Use only what the tree's test target can see (`@testable import ZTronLPCore`;
   helpers private to another test file: write your own). Run it (`--filter
   ZTronLPCoreTests.ReviewMPR03Step4`); keep the output in `MINE/review.log`. Under 30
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
