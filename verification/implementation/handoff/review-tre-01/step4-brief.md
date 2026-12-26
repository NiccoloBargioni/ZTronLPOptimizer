# Brief: code review of step TRE-01.4 (reduced-cost fixing into the global bounds after an improving incumbent), this step alone

You are the reviewer the specification names for this step (row TRE-01.4: "Opus 5.5 ·
high, this step"). Five other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/tre01/review`,
`MINE` = `REVIEW/step4`.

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
  TRE-01.4.
- `REVIEW/authors/`: the author's brief (`brief-tre01.md`: read "What the proofs settle")
  and report (`report-tre01.md`: read the section of step 4 with its lettered readings
  (4a, 4b, …), "Findings" (F1: with the option on, 4 of 40 small mixed models end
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
- **The step the proofs changed.** The row says the fixing starts from the root's
  objective; N5 refutes that (the rule with the REPORTED objective cuts the optimum when
  another reduced cost has the wrong sign by ε over a wide box). Built instead: z =
  min(root objective, CHECKED dual bound of the root LP), and the fixing is skipped
  without a checked bound (reading 4a). Check against N4 exactly: N4 needs the
  reduced costs d and the bound z to come from THE SAME multipliers y, with z the
  weak-duality value of y over the box the fixing is applied on. Is the "checked dual
  bound" of the tree computed from the same y whose reduced costs the rule reads, over
  the same box (the root LP's own bounds, reading "the rule is applied at the root LP's
  own bounds and the tree intersects"), with the same rows (cuts among them: reading 4b
  skips the global fixing when a cut round finished: why, and is the skip exactly as wide
  as it must be)? If the checked bound comes from other multipliers, or from a safe
  rounding of other reduced costs than the rule reads, N5's second half applies: the
  optimum can be cut. This is the point of the review: write the exact arithmetic of
  what the code computes, name the lines, and say which theorem of N4 covers it, or build
  the counterexample (N5's instances are in the Lean file: a wide box, one reduced cost
  of the wrong sign by ε) and run it through `rootFixings(below:)` at the unit level.
- **The rule itself** (`rootFixings(below:)`, `tightenGlobal(_:below:)`): for a column
  nonbasic at its lower bound with d_j > 0: new upper = lower + floor((cutoff − z)/d_j)
  for an integer column (N4: the floor of the sum, not a rounded quotient with a
  tolerance added: the OLDER node rule has `(slack / d + 1e-9).rounded(.down)`: what does
  the new one do, and can the +1e-9, if copied, cut a point: an instance with slack/d
  just below an integer?); "a bound that is not whole is not fixed from"; at upper with
  d_j < 0 mirrored; a continuous column: tightened or left? "valid below the cutoff AND AT
  ITS EDGE" (N4): which cutoff is used: the incumbent's value, or the incumbent minus the
  gap/objective step (the tree's `currentCutoff()`), and does the fixing keep points that
  are exactly as good as the incumbent when the search still needs them (it need not:
  say which)?
- **N2 and N6 (c):** once this fixing writes into the global bounds they are valid only
  BELOW the cutoff they were derived with (`GlobalBounds.cutoff`, `globalCutoff`). Every
  reader must then treat "crossed" or "node empty" as "nothing better than that cutoff",
  never as "infeasible" (reading 4g: the tree records the cutoff itself in its pruned
  bound, not `handedOver(cutoff)`, which is +inf under an objective step): follow the
  pruned bound to the final answer: can the search report a bound ABOVE the true optimum,
  or "infeasible" for a model with an incumbent, by any path (an incumbent found, the
  fixing written, the incumbent then the only point)? Later, better incumbents: the
  recorded cutoff only falls (N2): confirm.
- The incumbent itself: "kept apart from the global bounds (never tested against them)":
  confirm that an incumbent outside the tightened global bounds stays the answer.
- Determinism with several workers: "every write to the global bounds is awaited before
  the worker's next node" in a deterministic search: read the code path; without
  `deterministic` a race only changes speed, never the answer: argue or refute.
- Tests: mutants for the sign of d, lower against upper, the floor, `z` replaced by the
  reported objective (THE mutant: do the step's tests kill it? If not, write the test
  that does, from N5's instance).
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (a one-line change; run it if you
   can; say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, another test's description,
   `BranchAndBound`'s documentation of its initializers).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE01Step4Tests.swift` with two
   suites: `ReviewTRE01Step4FindingTests` (one bare failing test per finding, red on the
   tree as it is, with a comment saying what fails and by how much; a finding about a
   sentence gets a test that reads the source file and fails while the sentence stands;
   a cost finding gets a count or a ratio that is robust on a loaded machine) and
   `ReviewTRE01Step4ConfirmationTests` (a green test for each thing you checked and
   found sound that the group's tests do not pin, and one that kills each surviving
   mutant). Use only what the tree's test target can see (`@testable import
   ZTronLPBranchAndBound`; helpers of `NodePropagationTests.swift` that are private to
   that file: write your own). Run it (`--filter
   ZTronLPBranchAndBoundTests.ReviewTRE01Step4`); keep the output in `MINE/review.log`.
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
