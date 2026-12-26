# Brief: code review of step TRE-02.1 (the infeasibility ray of a node LP), this step alone

You are the reviewer the specification names for this step (row TRE-02.1: "Opus 5.5 ·
high, this step") of a Swift 6 LP/MILP solver package. Group TRE-02 builds dual proofs
in the branch-and-bound search: when a node LP is infeasible its Farkas ray y gives the
row `(Aᵀy)·x ≥ Σ(y⁺·rl − y⁻·ru)`, valid at every point that satisfies the rows; the rows
are cleaned, kept in a pool owned by the search tree, and propagated at later nodes.
All behind `SearchOptions.dualProofs`, off by default. **State your exact model id in
the first line of your final message.**

## Where you read and build

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/tre02/review`,
`MINE` = `REVIEW/step1`.

- `MINE/tree/`: your own frozen copy of the package **as step 1 left it** (group
  TRE-01, node propagation, below it; TRE-02's steps 1 to 1; nothing later), built in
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
  TRE-02.1.
- `REVIEW/authors/`: `report-tre02.md` (**read the section of step 1 and the open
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

- **Whose ray is it?** `Simplex` returns "the last outcome's `dualRay` when `.infeasible`".
  The node engine is KEPT between nodes (hot start on kept factors): can a node whose
  run did not end `.infeasible` by a ratio test (closed by the cutoff, by an iteration
  limit, by a bound contradiction before the first pivot, solved by the fallback
  engine, or re-solved after a numerical trouble) still see the ray of an EARLIER
  node's run; is the stored ray cleared at the start of each run. A stale ray would be
  caught later by `farkasCheck` only if it fails on this node's bounds: it may pass.
- The ray's shape: length (rows of the LP the engine solved: with cut rows appended,
  with rows the engine dropped or added), unscaled (the engine scales rows and
  columns: one factor per row), signs as `farkasCheck` wants them, for a minimisation
  and a maximisation. Check on 300 infeasible node LPs of seeded small models, dual
  and primal method as node engine (the author did not run the primal one), default
  scaling and none, perturbation on: the share of rays that pass `farkasCheck` on the
  node's problem (a low share means the feature is dead: high), and, by enumeration,
  that the row `(Aᵀy)·x ≥ Σ(y⁺·rl − y⁻·ru)` from each PASSING ray holds at every feasible
  point.
- The engine's own bound flips, shifted bounds or perturbed costs when it concludes
  "infeasible": is the ray one of the true problem or of the perturbed one.
- `InteriorPoint` as node engine reports no ray (the author's choice): said in a doc.
- The default `nil` and the option off: nothing asked, nothing computed: the
  fingerprint test (84 searches): what it covers (engines, cuts, presolve modes,
  several workers: a deterministic search has one) and what not.
- Mutants in one build: the ray returned after any outcome; the sign flipped; the
  scaling left in. Which of the step's tests go red.

## What you hand back

1. One test file, compiled and run in your tree (use names that exist in
   `REVIEW/kits/TRE-02.8` where you can; say in the report which do not):
   `MINE/tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE02Step1Tests.swift` with two suites:
   `ReviewTRE02Step1FindingTests` (one bare failing test per finding, red on the tree as
   it stands, no `#require` before the failing expectation, named by what should hold)
   and `ReviewTRE02Step1ConfirmationTests` (a green test for each thing you checked and
   found right, and one that kills each mutant the group's tests let through). Run with
   `swift test --filter ZTronLPBranchAndBoundTests.ReviewTRE02Step1`; output in `MINE/review.log`. Under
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
