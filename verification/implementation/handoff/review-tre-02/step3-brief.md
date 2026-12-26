# Brief: code review of step TRE-02.3 (cleaning a row), this step alone

You are the reviewer the specification names for this step (row TRE-02.3: "Opus 5.5 ·
high, this step") of a Swift 6 LP/MILP solver package. Group TRE-02 builds dual proofs
in the branch-and-bound search: when a node LP is infeasible its Farkas ray y gives the
row `(Aᵀy)·x ≥ Σ(y⁺·rl − y⁻·ru)`, valid at every point that satisfies the rows; the rows
are cleaned, kept in a pool owned by the search tree, and propagated at later nodes.
All behind `SearchOptions.dualProofs`, off by default. **State your exact model id in
the first line of your final message.**

## Where you read and build

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/tre02/review`,
`MINE` = `REVIEW/step3`.

- `MINE/tree/`: your own frozen copy of the package **as step 3 left it** (group
  TRE-01, node propagation, below it; TRE-02's steps 1 to 3; nothing later), built in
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
  TRE-02.3.
- `REVIEW/authors/`: `report-tre02.md` (**read the section of step 3 and the open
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

- **Which end, which sign.** For `p·x ≥ ρ`, dropping a term `p_j x_j` is valid when ρ falls
  by the term's LARGEST value over a box valid for every feasible point: `p_j·u_j` for
  p_j > 0, `p_j·l_j` for p_j < 0; a missing bound there means `nil` (or keeping the
  term: what does the code do, and the row's text). All four cases by hand, then by
  enumeration: 2,000 random rows valid for a small integer model, cleaned: every
  feasible point still satisfies the cleaned row. Mutants: the other end; the missing
  bound treated as 0.
- **Whose bounds.** The row says "the global bounds"; the proofs say a row cleaned at
  bounds that hold only below a cutoff is valid only below it; the author's finding
  shows a miss of 5e-6 and step 6 passes "the searched problem's own bounds". In THIS
  step the function takes bounds as arguments: does its doc say what the caller owes;
  does `usesCutoff` exist for the other case and is it set by anyone.
- The limits: "drop below 1e-12": absolute, or relative to the row's largest
  coefficient (a row scaled by 1e-6 loses everything; a row scaled by 1e6 keeps
  noise); the support limit max(50, n/5) and the span limit 1e8 measured before or
  after dropping; a row that becomes empty (0 ≥ ρ: with ρ > 0 it proves infeasibility:
  what is returned); integer columns (may the row be strengthened: not asked: say so).
- **The relaxation** "the constant falls by 1e-9·(1 + |constant|)": the right direction
  for a ≥ row; is it enough against step 2's rounding and the dropped terms' rounding
  (their products `p_j·u_j` at u_j = 1e9).
- **"A cleaned row may no longer close its own node"** (the proofs): nothing in this
  step relies on it? Read on in kit 7 whether anything assumes a kept row closes the
  node it came from.
- Five constants: each once, in `Constants.swift`, named.

## What you hand back

1. One test file, compiled and run in your tree (use names that exist in
   `REVIEW/kits/TRE-02.8` where you can; say in the report which do not):
   `MINE/tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE02Step3Tests.swift` with two suites:
   `ReviewTRE02Step3FindingTests` (one bare failing test per finding, red on the tree as
   it stands, no `#require` before the failing expectation, named by what should hold)
   and `ReviewTRE02Step3ConfirmationTests` (a green test for each thing you checked and
   found right, and one that kills each mutant the group's tests let through). Run with
   `swift test --filter ZTronLPBranchAndBoundTests.ReviewTRE02Step3`; output in `MINE/review.log`. Under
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
