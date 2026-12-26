# Brief: code review of step TRE-01.5 (propagation at each node before its LP), this step alone

You are the reviewer the specification names for this step (row TRE-01.5: "Opus 5.5 ·
high, this step"). Five other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/tre01/review`,
`MINE` = `REVIEW/step5`.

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
  TRE-01.5.
- `REVIEW/authors/`: the author's brief (`brief-tre01.md`: read "What the proofs settle")
  and report (`report-tre01.md`: read the section of step 5 with its lettered readings
  (5a, 5b, …), "Findings" (F1: with the option on, 4 of 40 small mixed models end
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
- **A worker propagates before the node's LP**: a `LinearPropagator` per worker (in
  `WorkerScratch`), `mark`, apply the node's bound changes and the newest global bounds,
  propagate (work limit?), read the result, `undo` to the mark. **The undo is the risk**:
  is the propagator after `undo` EXACTLY the propagator before `mark` (PRP-02's review
  left findings on undo, item 53 of the specification's §13.17: "undo takes only a live
  mark" was repaired; (b), (e) open: read `Sources/ZTronLPCore/Model/Propagation.swift`
  in the tree and say whether any open point of its marks can leave state behind across
  nodes: a bound of node A leaking into node B is CRITICAL: it cuts feasible points)?
  Test it: on 100 seeded small models, after every node (or every 50th) compare the
  worker propagator's bounds with a FRESH propagator given only the global bounds: equal,
  value for value. Also after a node that was infeasible in propagation, after one that
  hit the work limit, and after a thrown or cancelled node.
- **A node closed by propagation** (N6 (c)): it hands over the cutoff of the global
  bounds, +inf only while they hold for every point (reading 4/5: `nodesClosedByPropagation`
  counts them). Follow what the tree records for such a node: the pruned bound, the
  node count, the events, the summary: can the final lower bound be too high, or the
  status "infeasible" with an incumbent in hand, or "optimal" claimed with a gap that was
  not proved? Open choice 6: closed without confirmation by an LP (DEF-16 not built): the
  propagator's tolerance decides: can a node with a feasible point be closed (the same
  test as step 3's reviewer runs at the root, here at nodes: 200 seeded models with a
  planted optimal point: with the option on, the planted point's node path is never
  closed by propagation: i.e. the search still returns an objective at least as good)?
- **Global bounds applied at a node**: the snapshot may be stale (fine, N2) and is valid
  only below its cutoff: a node whose LP bound is ABOVE that cutoff is pruned anyway; but
  is the snapshot's box ever used to decide something that must hold for every point
  (the incumbent test of an LP point; a heuristic's start; the cut loop's rows)?
- Cost and the gate: `propagateNode` does not look at the time limit or cancellation (the
  author: at most two propagations of 10·nnz work between ticks): measure on the largest
  model you can build quickly what one node's propagation costs against its LP, in work
  units or iterations, not seconds; is a deadline overshot by more than a node's LP
  already may?
- Determinism: one worker in a deterministic search; the counter and the events are the
  same in 20 runs over 1, 2, 4, 8 threads (the author's test): what does it NOT pin
  (non-deterministic searches: only the answer must agree)?
- With the option off: the propagator is not even built (memory, time)? Confirm.
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (a one-line change; run it if you
   can; say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, another test's description,
   `BranchAndBound`'s documentation of its initializers).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE01Step5Tests.swift` with two
   suites: `ReviewTRE01Step5FindingTests` (one bare failing test per finding, red on the
   tree as it is, with a comment saying what fails and by how much; a finding about a
   sentence gets a test that reads the source file and fails while the sentence stands;
   a cost finding gets a count or a ratio that is robust on a loaded machine) and
   `ReviewTRE01Step5ConfirmationTests` (a green test for each thing you checked and
   found sound that the group's tests do not pin, and one that kills each surviving
   mutant). Use only what the tree's test target can see (`@testable import
   ZTronLPBranchAndBound`; helpers of `NodePropagationTests.swift` that are private to
   that file: write your own). Run it (`--filter
   ZTronLPBranchAndBoundTests.ReviewTRE01Step5`); keep the output in `MINE/review.log`.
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
