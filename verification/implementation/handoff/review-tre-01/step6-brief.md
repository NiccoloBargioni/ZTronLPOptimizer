# Brief: code review of step TRE-01.6 (what the propagation tightened goes to the node's LP and to its children), this step alone

You are the reviewer the specification names for this step (row TRE-01.6: "Opus 5.5 ·
high, this step"). Five other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/tre01/review`,
`MINE` = `REVIEW/step6`.

- `MINE/tree/`: your own frozen copy of the package **after step 6** (steps 1 to 6 of the
  group; step 7, a test of 100 models, is being written elsewhere), with a debug build that
  was warm before the copy. Read and build only here (`cd MINE/tree && swift test --filter
  ZTronLPBranchAndBoundTests.NodePropagationTests`; 27 tests, green). The machine is
  heavily shared with other builds and with an iOS Simulator of the owner's: be patient
  (a build of this target can take ten minutes), run one build at a time, prefer reading
  and test code to source mutants; never run the whole branch-and-bound target (1,269
  tests, 8 minutes): filter. To run a mutant you may edit a file under
  `MINE/tree/Sources` and must put it back byte for byte (originals in `MINE/scratch/`,
  `cmp` at the end; say so in the report).
- `MINE/step.diff`: this step's diff (the kit of the step before against this step's kit).
  `REVIEW/kits/TRE-01.1` … `TRE-01.6`: the files as each step left them (cumulative),
  `REVIEW/kits/base/`: the files before the group. `REVIEW/group.diff`: the whole group's
  diff, for context.
- `REVIEW/spec.md`: the rows of TRE-01, TRE-02 and TRE-04, and design §8.8. Your row is
  TRE-01.6.
- `REVIEW/authors/`: the author's brief (`brief-tre01.md`: read "What the proofs settle")
  and report (`report-tre01.md`: read the section of step 6 with its lettered readings
  (6a, 6b, …), "Findings" (F1: with the option on, 4 of 40 small mixed models end
  `.numericalFailure`; the N5 gap of the OLDER node rule; `Automatic.adding`), "Open
  choices" and "Not checked"); `lean-REPORT.md`: the report of the proofs.
- `MINE/tree/verification/lean/NodePropagation.lean` (compiled): N1 (a box valid for the
  feasible set keeps it; a box valid below the cutoff keeps every better point and the
  minimum is min(c, minimum inside)), N2 (intersections, later cutoffs and stale
  snapshots keep validity; **the global bounds are no feasibility test once a
  cutoff-dependent fixing wrote into them**), N3 (a bound a row implies on a valid box is
  valid, with inward rounding for an integer column), N4 (reduced-cost fixing from ANY
  multipliers through the weak-duality bound of THE SAME multipliers: valid below the
  cutoff and at its edge, also at a bound moved inward since the LP, and with root cuts
  among the rows; a fractional bound: the floor of the sum), **N5 (refuted: the rule with
  the REPORTED objective in place of the multipliers' own bound cuts the optimum when
  another reduced cost has the wrong sign by ε over a wide box; a bound of other
  multipliers cuts it too)**, N6 (a node's derived bounds and the merge into its changes
  keep its points; children stay inside; **a node closed by propagation hands over the
  cutoff, not +∞**), N7 (tightened continuous bounds are for one LP; a node's bound is
  never global), N8 (where the claims stop). Nothing there is about doubles or about the
  propagator's own arithmetic.
- Do not read from or write to `/Users/admin/Documents/ZTronLPOptimizer`. No sub-agent, no
  `git` command that writes, no background job left, nothing in `/tmp`, no download. Do
  not call `lean`, `lake` or `elan`.

## What to look for

The option is **off by default** (`SearchOptions.none`); the group's first promise is that
with the option off nothing changes by one bit. Grade each finding critical, high, medium
or low by what can happen to a user: **anything that changes a search with the option OFF
is at least high** (the default); with the option on: a wrong answer (an optimum cut off,
"infeasible" for a feasible model, a bound reported that the search did not prove) is
critical; a failure or a status that is not an answer where the search without the
option answers (F1's kind), a trap, a search that does not end, or a result that differs
between runs or thread counts where `deterministic` promises one search is high; a cost
that is not what §8.8 and the row say is medium unless you show it is large; a false
sentence in a doc comment or a row not met as worded is medium; the rest low.

1. Does the step do what its row says, as worded? Where the author took another reading
   (the lettered readings of its section), is that reading safe, and what does the other
   reading cost?
2. This step's own risks:
- **Integer bounds the propagation tightened are merged into the node's `changes` and so
  inherited by the children; continuous ones go to this node's LP call only** (N6, N7).
  Check the merge: a child must stay inside its parent (N6); a bound from the GLOBAL
  snapshot (valid only below a cutoff) must NOT be merged into a node's own changes as if
  it were the node's (reading 6a: "only the columns a node's propagation moved go to its
  LP and children; a global fixing reaches a node's LP only for columns the node
  touched": is a globally fixed bound, once merged into `changes`, still treated as
  cutoff-dependent when that node or its children are later closed: N6 (c) again: what
  is handed over when such a node turns out empty?); "nothing into the global bounds"
  from a node (N7): confirm by reading every call of `tightenGlobal`.
- **F1, the author's high finding: with the option on, 4 of 40 small mixed models (6 × 18;
  seeds 27, 35, 37, 57 of 21–60) end `.numericalFailure`; all 40 are `.optimal` without.**
  Cause as the author measured it: the continuous bounds handed to the node LP (written
  1e-7 OUTSIDE the row that gives them; with them dropped at the engine 0 of 40 fail).
  Yours to judge and narrow: reproduce (the red test is in the tree); find the exact
  place where the status is made (which solve returns what: a bound beside a row at
  distance 1e-7: a degenerate vertex the simplex cannot conclude on, a crossed pair of
  continuous bounds within tolerance, an infeasible LP by 1e-7 that the engine calls a
  failure?); say whether the defect is in what this step hands over (bounds that are not
  implied by the rows to the solver's tolerance, or that cross within tolerance: reading
  "continuous bounds that pass each other within tolerance are not given to the LP") or
  in the simplex (then it is reachable WITHOUT the option by a model with such bounds:
  build that model by hand: the same LP with the bounds written in the model: does a
  plain `Simplex` fail on it? If yes that is a finding in the DEFAULT engine and far more
  important than F1: write its bare failing test). **The owner's rule: a defense must not
  refuse a healthy case, and an open choice gets a switch, offered, not built**: say what
  each of the author's two ways costs (drop the continuous half: what is lost in nodes
  and LP iterations on the 12 models of the report's table? keep and repair the simplex
  side: where?), build neither.
- "The first run with the code was not green: three expectations of mine were wrong and
  were corrected, no code line changed" (bound written 1e-7 outward; objectives of two
  searches compared to 1e-9 inside a 1e-4 gap; a zero gap tried and dropped): read the
  three corrected expectations: is each correction right, or was a real difference
  explained away? In particular "the status difference on seed 33 at a zero gap" in the
  report's "Not checked": run it and say what it is: a second finding or F1 again.
- The engine call `engine.solveNode` with tightened continuous bounds: are the bounds
  restored for the next node (the hot start of SPX-04 keeps factors between node LPs: a
  bound that stays tightened in the engine's state after the node is a leak: critical if
  it can cut a point of a sibling)? With an engine whose state is not a `Basis` (the
  author did not check): what happens?
- Mutants: integer bounds not merged (children re-derive: only cost); continuous bounds
  merged into `changes` (N7 violated: must be killed); the global snapshot merged into
  `changes` (N6 (c) violated: must be killed).
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (a one-line change; run it if you
   can; say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, another test's description,
   `BranchAndBound`'s documentation of its initializers).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE01Step6Tests.swift` with two
   suites: `ReviewTRE01Step6FindingTests` (one bare failing test per finding, red on the
   tree as it is, with a comment saying what fails and by how much; a finding about a
   sentence gets a test that reads the source file and fails while the sentence stands;
   a cost finding gets a count or a ratio that is robust on a loaded machine) and
   `ReviewTRE01Step6ConfirmationTests` (a green test for each thing you checked and
   found sound that the group's tests do not pin, and one that kills each surviving
   mutant). Use only what the tree's test target can see (`@testable import
   ZTronLPBranchAndBound`; helpers of `NodePropagationTests.swift` that are private to
   that file: write your own). Run it (`--filter
   ZTronLPBranchAndBoundTests.ReviewTRE01Step6`); keep the output in `MINE/review.log`.
   Under 30 seconds in debug in all, measured on a quiet run (the machine is loaded: say
   the CPU seconds too). If you have neither a finding nor a confirmation worth a test,
   write no file and say so.
2. `MINE/report.md`: findings first, the most serious first, each with a grade, file and
   line, what happens with the numbers, how you know (ran it / read it), the smallest
   repair you would make, and its test's name; then what you checked and found sound; the
   mutants; plainly what you did not check.
3. Your final message: **at most 25 lines**: your model id; one line per finding (grade,
   where, what, its test); the counts of your test file (tests, red, green); what you
   did not check. No finding is an answer too; do not pad. If writing `MINE/report.md`
   is refused, give the whole report in the final message instead and say so.

## To know

- Red on purpose in the tree, known, not to be reported: the author's
  `NodePropagationFindingTests` (1: F1) and about 220 older names of the branch-and-bound
  target (findings of earlier groups kept red; none in `NodePropagationTests`). You may
  confirm, correct or narrow F1 where it falls in your step (step 6's reviewer judges
  it); do not write a second test for the same fact.
- The author's times are wall clock on a heavily loaded machine: do not judge them.
- Step 1 reviews the options; step 2 the global bounds of the tree; step 3 the root
  propagation; step 4 reduced-cost fixing into the global bounds; step 5 propagation at a
  node before its LP; step 6 what goes to the LP and to the children. A point that
  belongs to another step: one line in your report under "for step N", no test.
