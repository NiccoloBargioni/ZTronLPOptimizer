# Brief: code review of step TRE-02.6 (a row is made and kept when a node LP is infeasible), this step alone

You are the reviewer the specification names for this step (row TRE-02.6: "Opus 5.5 ·
high, this step") of a Swift 6 LP/MILP solver package. Group TRE-02 builds dual proofs
in the branch-and-bound search: when a node LP is infeasible its Farkas ray y gives the
row `(Aᵀy)·x ≥ Σ(y⁺·rl − y⁻·ru)`, valid at every point that satisfies the rows; the rows
are cleaned, kept in a pool owned by the search tree, and propagated at later nodes.
All behind `SearchOptions.dualProofs`, off by default. **State your exact model id in
the first line of your final message.**

## Where you read and build

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/tre02/review`,
`MINE` = `REVIEW/step6`.

- `MINE/tree/`: your own frozen copy of the package **as step 6 left it** (group
  TRE-01, node propagation, below it; TRE-02's steps 1 to 6; nothing later), built in
  debug before you start. Read and build only here. The group's tests:
  `Tests/ZTronLPBranchAndBoundTests/DualProofTests.swift` (suite `DualProofTests`; filter
  `ZTronLPBranchAndBoundTests.DualProofTests`), `DualProofFingerprint.swift`, from step 5
  also `Tests/ZTronLPCoreTests/PropagationTests.swift`. The machine is shared: one build
  at a time, be patient, **never run a whole test target**, leave no background job.
- `MINE/step.diff`: what this step changed (against the step before it).
  `MINE/scratch/`: the step's source files as they are in the tree: after any source
  mutant put them back and `cmp` (few mutants, several in one build where they do not
  hide each other; prefer test code).
- `REVIEW/kits/TRE-02.1` … `TRE-02.8` (cumulative); `REVIEW/base/Sources`, `REVIEW/base/Tests`:
  the state before the group.
- `REVIEW/spec.md`: the rows of TRE-02 and TRE-03 and design §8.8, §8.9. Your row is
  TRE-02.6.
- `REVIEW/authors/`: `report-tre02.md` (**read the section of step 6 and the open
  choices**), `brief-tre02.md` (what the author was asked), `lean-REPORT.md` and
  `DualProofs.lean` (the proofs; **its section "What the Swift author must do
  differently from the rows" overrules the rows**), `NodePropagation.lean`,
  `report-tre01.md` and three reviews of TRE-01, `DualProofFindingTests.swift` (the
  author's four findings, in no kit). `REVIEW/author-logs/`: failing names per target.
- Do not read from or write to `/Users/admin/Documents/ZTronLPOptimizer` (a test may
  read the corpus through the tree's `.corpora` link). Write only under `MINE`. No git
  command that changes anything, no downloads, no sub-agent.

## What a finding is, and its grade

A claim of the author is not a fact until you have run or read it yourself.
- **critical**: a row, a tightening or a closed node that loses a feasible point beyond
  the tolerances the package admits a point with, so that a search can return a wrong
  status or a worse value as optimal; anything that changes with `dualProofs` off;
  a bound of one node that is still there at another.
- **high**: a healthy model refused or ended in a failure; the option on and the
  feature dead where the row promises it works (no row ever kept, every ray refused);
  a test that would stay green with the thing it names broken, where the thing matters.
- **medium**: a false sentence in a doc or comment; a cost nothing bounds; an older
  test re-read to a weaker statement.
- **low**: the rest.
Say for each finding whether you RAN it or only read it, and the numbers. Validity is
tested against ENUMERATION on small integer models (every feasible point satisfies
every row; the optimum is the enumeration's), not against another run of the search.

## What to look at in this step

- **The LP that was solved.** `keepProof`: the ray, `farkasCheck` on the node's problem,
  `fromRay` on the worker's problem, `cleaned`, `addProof`. The proofs: `fromRay` must
  get the rows the ray belongs to, CUT ROWS INCLUDED, and the node LP's rows must be
  the root LP's. Is "the worker's problem" that LP: with cuts on (the author did not
  run a search with cut rows): 200 small integer models with the cut loop on and
  `dualProofs` on, deterministic: by enumeration every pool row holds at every
  feasible point and the optimum is the enumeration's; count `proofsAdded` and
  `proofRaysRejected` (all rejected, or none added, with cuts on = the feature is dead
  there: high; a row that fails = critical).
- **The bounds it cleans at** (the author's choice 3: "the searched problem's own
  bounds"): are they valid for every feasible point of the searched problem for the
  whole search: does anything write tightened bounds INTO that problem (root
  propagation, TRE-01's `rootFixings`, which depend on a cutoff; presolve
  `.boundsOnly` before the search is fine). Read every writer.
- A node whose LP was solved with bounds tightened for that LP only (TRE-01.6), or
  after propagation at the node: the ray may lean on those bounds: the ROW does not
  (it is built from rows only), so validity stands: confirm by the enumeration test
  with `nodePropagation` on as well; what falls is only how often `farkasCheck`
  passes: count.
- `await tree.addProof` inside `solveAndExpand`: a suspension point: what of the
  worker's state is read after it (the ray's storage, the node): two deterministic
  runs give the same pool (ids, order, bits).
- **Mixed models** (the author ran none with `dualProofs`): 300 small mixed models,
  `dualProofs` on against off: status equal, objective to 1e-6; a difference with the
  option on is yours unless it is there with it off too.
- Cost with the option on: the share of time in `keepProof` on 50 models with many
  infeasible nodes; with the option off: nothing is asked of the engine (read).
- "A ray failing the check is counted only": and a ray of the wrong length, a `nil`
  from `fromRay` or `cleaned`: counted where.
- The author corrected six expectations of its own in this step: read those tests
  against the row once more.

## What you hand back

1. One test file, compiled and run in your tree (use names that exist in
   `REVIEW/kits/TRE-02.8` where you can; say in the report which do not):
   `MINE/tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE02Step6Tests.swift` with two suites:
   `ReviewTRE02Step6FindingTests` (one bare failing test per finding, red on the tree as
   it stands, no `#require` before the failing expectation, named by what should hold)
   and `ReviewTRE02Step6ConfirmationTests` (a green test for each thing you checked and
   found right, and one that kills each mutant the group's tests let through). Run with
   `swift test --filter ZTronLPBranchAndBoundTests.ReviewTRE02Step6`; output in `MINE/review.log`. Under
   60 s in debug.
2. `MINE/report.md`: findings by grade with file and line, the test's name, RAN or read,
   numbers; what you found sound; mutants; the smallest repair you can see for each
   finding (NOT built); what you did not check.
3. The sources of the tree restored (`cmp` against `MINE/scratch`), say so.
4. A final message of at most 25 lines: model id first, findings by grade with the
   test names, the count of tests red and green, what you did not check.

## Known, not to be reported again

- The author's four findings (`REVIEW/authors/DualProofFindingTests.swift`): a pooled row
  propagated with one feasibility tolerance can cut a point the incumbent rule admits
  (the row sums rows with weights y: its honest tolerance is Σ|y_i| times the rows');
  row TRE-02.3 as worded (cleaning at the tree's global bounds) misses a feasible point;
  with both options on almost no row is left to check in the row-8 test; a comment in
  `BranchAndBound.swift`. Do not repeat them; DO say what they mean in your step where
  you can show a number (above all the first: can a search LOSE its optimum by it).
- Group TRE-01 below has open findings of its own: with `nodePropagation` on, a
  reduced-cost fixing can cut the optimum on rare models, and some mixed models end
  `.numericalFailure`; a default search can end `.numericalFailure` on a bound written
  with seven decimals. If a probe of yours meets them with `dualProofs` OFF as well,
  they are not yours.
- About 230 names of the branch-and-bound target and 88 of Core are red on purpose.
- The steps: 1 the ray from the node LP; 2 the row from a ray; 3 cleaning; 4 the pool;
  5 `tightenExtra` in the propagator; 6 a row is made and kept when a node LP is
  infeasible; 7 the pool's rows are propagated at each node; 8 a test over 100 models
  (reviewed with the whole group, not by you).
