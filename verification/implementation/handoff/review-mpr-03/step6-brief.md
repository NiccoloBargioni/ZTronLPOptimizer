# Brief: code review of step MPR-03.6 (the primal postsolve, the rule in the pass, and the six older tests edited when it entered), this step alone

You are the reviewer the specification names for this step (row MPR-03.6: "Opus 5.5 ·
high, this step"). Five other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/review`,
`MINE` = `REVIEW/step6`.

- `MINE/tree/`: your own frozen copy of the package **as step 6 left it** (steps 1 to
  6 of the group and nothing later), built in debug before you start. Read and build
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
- `REVIEW/spec.md`: the rows of MPR-03 and MPR-04 and design §7.8. Your row is MPR-03.6.
- `REVIEW/authors/report-mpr03.md`: the author's report: **read the section of step 6**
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
- **`expandPrimal`**: `x_j = (b − a_k·x_k)/a_j` from the recorded b, a_k, a_j (not the
  original row when an earlier substitution rewrote it): the row's own residual is then
  rounding only; but x_j's OWN bounds and every other row of column j hold only as well
  as the reduced point holds the transferred bounds and substituted rows: with a reduced
  point feasible to 1e-9, what is the worst violation in the original (it scales with
  |q| and with |a_rj|: build the case with q = 1e6: a reduced point inside by 1e-9 gives
  x_j off its bound by 1e-3: is the 1e8 limit what keeps this small, and is the row's
  "maxViolation ≤ 1e-9 on 100 models" a property or luck of well-scaled models)? An
  integral pair is "undone as p̂ − q̂·x_k, not rounded": x_j is then integral only as far
  as x_k is: a reduced x_k = 2.9999999996 with q̂ = 1000: x_j off an integer by 4e-7:
  what do the search's incumbent test and the final answer do with it (an open choice
  of the author: say what rounding x_j would cost and when it would be wrong).
  The order of the steps in the postsolve (reverse), with the P5/P6 rows as recorded.
  `reducePrimal` drops x_j: who calls it (a warm start, an incumbent handed in by the
  user, a heuristic's point), and what happens when the given point does not satisfy the
  doubleton row or the transferred bounds (a user's start outside them)?
- **The rule is in the pass from this step on** (`runPasses`, after P6, behind
  `.doubletonEquations` ∈ `Rules.milp`). **Who takes `Rules.milp` by default?** Follow it
  to the search: does a plain `BranchAndBound()` / `Automatic()` on a mixed-integer model
  now run the rule (then this step changes DEFAULT answers' paths and everything in this
  brief's "critical" applies to the default)? The author did NOT run a search with
  presolve on a model holding a doubleton. Do it: 200 seeded small mixed models that
  each hold at least one doubleton equation (make them: an equality row over two
  columns; pairs continuous/continuous, integer/continuous, integer/integer with
  integral and with non-integral ratios; q of both signs; small boxes so that
  enumeration of the integer part with an LP or a closed form for the rest gives the
  true optimum), solved by the search with the default presolve and with presolve off:
  same status, same objective to 1e-9, and the returned point satisfies the ORIGINAL
  rows, bounds and integrality to the package's tolerances. A difference is critical:
  its bare failing test goes first in your file. Also: an LP (no integer column) under
  `Rules.milp`: the duals and basis that come back are placeholders until MPR-04: can
  any caller today receive them as if they were real (a wrong dual returned to a user
  is high)? Termination: the pass loop with the rule in it ends (a pair of rules undoing
  each other?): the pass counts on the author's models.
- **The six older tests that were edited** (the report's last sections list them with
  lines: three fingerprints, two tests on a withdrawn promise, the probing floor of
  `ReviewPRB01Tests`): the session's rule was: number and assertions untouched, the rule
  set named without `.doubletonEquations`, a comment naming the step, and a TWIN with the
  rule on that pins the new value. Check each against `REVIEW/kits/base` (the diff is in
  `MINE/step.diff`): any assertion or number changed, any test that no longer tests what
  its name says, a twin that pins something weaker than the original? **The probing
  floor**: probing fired on 80 of 150 models before and on 43 with the rule; the author
  concludes the rule honestly took the conclusions away (132 of 147 lost edges join
  columns a substitution now ties; 15 excluded by bounds; optimum right on all 150 with
  enumeration): re-derive it your own way on a sample of the 37 models (is each lost
  edge really implied by the reduced problem: the two columns tied by a substitution
  means the edge is a fact about ONE column now: true?), and say whether an exact pin of
  those counts is a good test (it moves with the next rule) or a floor is better.
- The step stopped once without a kit and was resumed: the tree is the kit; read the
  report's two sections of step 6 for what changed between.
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, another test's description),
   and every edit outside the row's four files (the author lists them): is each what it
   says it is?

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout, on the
   state after step 7, as it is: so use nothing that a later step removes or renames:
   check the names you use against `REVIEW/kits/MPR-03.7`):
   `MINE/tree/Tests/ZTronLPCoreTests/ReviewMPR03Step6Tests.swift` with two suites:
   `ReviewMPR03Step6FindingTests` (one bare failing test per finding, red on the tree as
   it is, with a comment saying what fails and by how much; a finding about a sentence
   gets a test that reads the source file and fails while the sentence stands; a cost
   finding gets a count or a ratio that is robust on a loaded machine) and
   `ReviewMPR03Step6ConfirmationTests` (a green test for each thing you checked and
   found sound that the group's tests do not pin, and one that kills each surviving
   mutant). Use only what the tree's test target can see (`@testable import ZTronLPCore`;
   helpers private to another test file: write your own). Run it (`--filter
   ZTronLPCoreTests.ReviewMPR03Step6`); keep the output in `MINE/review.log`. Under 30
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
