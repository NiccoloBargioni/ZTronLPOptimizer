# Brief: group TRE-02 (dual proofs from infeasible nodes), steps 1 to 8

You are the author of eight steps (TRE-02.1 to TRE-02.7 "Fable 5.2 · xhigh", TRE-02.8
"Fable 5.2 · high": do all eight) of a Swift 6 LP/MILP solver package: when a node LP of
the branch-and-bound search is infeasible, its Farkas ray gives a row valid for every
feasible point; the rows are kept in a pool and propagated at later nodes. Everything is
behind `SearchOptions.dualProofs`, off by default. **State your exact model id in the
first line of your final message.**

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/149215044765/scratchpad/tre02`. The package is
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg`: the repository's
  sources as of today with group TRE-01 (node propagation, seven steps) on top, a warm
  debug build. `S/base` is the copy the kit script compares with: do not touch it. Other
  agents build other copies: a build that is slow by the machine's load is noted with
  its seconds and does not count against a step's clock.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes in `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: `SPECIFICATION-v0.2.md`:
  design §8.8 and §8.9; the rows under "##### TRE-02", also `S/rows.md` with TRE-03 so
  that you see what reads your pool next; `verification/implementation/NOTES.md`). No
  git command that changes anything. No downloads. Do not call `lean`, `lake` or `elan`.
- **Read first, in this order:**
  1. `S/authors/lean-REPORT.md`: the report of the proofs
     (`PKG/verification/lean/DualProofs.lean` if present, else
     `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/DualProofs.lean`:
     compiled, 66 theorems). **Its section "What the Swift author must do differently
     from the rows" overrules the rows and is part of this brief.** The points that are
     yours (TRE-02): for any multipliers y whose constant exists the row
     `(Aᵀy)·x ≥ Σ(y⁺·rl − y⁻·ru)` holds at every point that satisfies the rows: no box and
     no certificate is needed for VALIDITY (the `farkasCheck` decides only whether the
     row closes the node); **zero the negligible multipliers first, then build p AND ρ
     from the same y; refuse the row when a multiplier that is not negligible stands on a
     missing (infinite) row bound**; give `fromRay` THE LP THAT WAS SOLVED, cut rows
     included (a row built from the root's rows with a ray of the node LP with cuts is
     wrong); a cut row is valid on the integer-feasible set, so the proof row is too, at
     every node: assert that the node LP's rows are the root LP's (or carry them);
     **cleaning (TRE-02.3): a small term is dropped at a bound of a box that is valid for
     EVERY feasible point: the problem's original bounds, or global bounds only while
     they hold for every point: once a cutoff-dependent fixing wrote into the global
     bounds (TRE-01.4) a row cleaned at them is valid below that cutoff only: clean at
     the original bounds, or mark the row `usesCutoff`/"valid below" and treat it so**;
     the wrong end or a missing bound in cleaning fails at a feasible point: a dropped
     term on an unbounded column rejects the row (the row says so); relaxing the
     constant keeps validity; **a cleaned row may no longer close its own node: repeat
     the "closes" test after cleaning if anything relies on it**; `farkasCheck` does not
     see a sign error in the row built from the ray: **test the row, not only the ray**
     (at enumerated feasible points); a ray with a skipped column closes nothing;
     `tightenExtra` (TRE-02.5): rule M1 on a pool row closes or tightens validly with
     inward rounding and any outward tolerance; **a missing bound in ONE column still
     gives a bound for that column** (the maximum activity without it is finite); a node
     closed through anything cutoff-dependent hands over the cutoff, not +∞ (TRE-01's
     N6 (c)): with ray rows that are valid everywhere a closed node hands over +∞ only
     if the box it was closed on is valid for every point of the node.
  2. `S/authors/report-tre01.md` (the author of the group below you: what
     `SearchOptions`, the global bounds with their cutoff, `propagateNode`,
     `nodesClosedByPropagation` and the worker's propagator with `mark`/`undo` are), and
     the three step reviews `S/authors/review-tre01-step4.md` (**two wrong answers by
     reduced costs that do not belong to the multipliers used: the same trap as "d from
     the engine": never take a vector the engine reports where the proofs ask for the
     one computed from y**), `review-tre01-step5.md` (the undo is sound; its mutants: the
     group's tests never reached a work limit) and `review-tre01-step6.md` (F1: with
     `nodePropagation` on, some mixed models end `.numericalFailure` because a node
     solve is not refined: known, not yours to repair; your tests on mixed models may
     meet it: say so, do not pin it).
- **One kit per step:** right after a step is green run
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/149215044765/scratchpad/tre02 /private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg TRE-02.k`.
  Finish a step before you start the next; a kit only on a green tree.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; builds and runs
  count unless slow by the machine's load: say the seconds; the whole-target runs never
  count). Not green at 8 minutes: stop, no kit, report. Note the clock per step.
- **Test first, seen red, then green**: each step's tests against a stub that compiles
  (`S/logs/TRE-02.k-red.log`), then the code (`-green.log`). A test green before the code
  is a confirmation: say so by name. No `#require` where a test must be seen red in full.
- Files: the rows': `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift`,
  `DualProofPool.swift` (new), `Sources/ZTronLPCore/Model/Propagation.swift`,
  `TreeSearch.swift`, `SearchTree.swift`, `Tests/ZTronLPBranchAndBoundTests/DualProofTests.swift`
  (new, suite `DualProofTests`), and for step 5 the existing propagation tests' file
  (filter `PropagationTests`). A constant stands once, in the target's `Constants.swift`
  (lint D14). Commands: `cd PKG && swift test --filter ZTronLPBranchAndBoundTests.DualProofTests`
  (and `ZTronLPCoreTests.PropagationTests` for step 5); at each kit the filter passes in
  full. Row 8 says "100 models (debug 25)": run it once in release at the end
  (`swift test -c release --filter …`, log `S/logs/TRE-02.8-release.log`; if the release
  build would take more than 25 minutes on the loaded machine, say so and leave it).
- **Before step 1** run once `--filter ZTronLPBranchAndBoundTests` and `--filter
  ZTronLPCoreTests` (logs `S/logs/bb-before.log`, `core-before.log`) and list the failing
  names with `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`
  into `S/logs/<target>-names-before.txt` (about 230 and 90 names fail on purpose:
  findings of earlier groups kept red; a few read a clock and move under load: rerun
  such a name alone before you count it). **After step 5** (Core changed) the Core
  target again, **after step 7** both: the same names; a new name is yours to explain
  before the kit.
- **With `dualProofs` off nothing changes by one bit** (row 6: "the deterministic results
  equal those recorded before this step"): record, before step 6, a fingerprint of
  deterministic searches on at least 40 seeded models (status, objective bits, nodes,
  node LPs, LP iterations) and pin it in a test that passes after steps 6 and 7.
- Each of steps 1 to 7 is reviewed alone afterwards from its kit, and the group by a
  fresh reviewer: make each kit a state that stands by itself, and say in the report
  what each step does NOT yet do.
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPBranchAndBoundTests/DualProofFindingTests.swift`
  (suite `DualProofFindingTests`; after the last kit), its red output in `S/logs`, named
  in the report, no repair. The same for a claim of a row that is false as worded and
  that you did not build as worded (the proofs overrule the rows: build what is proved,
  test what is proved, and list each such place as an open choice).
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-tre02.md`. **Your final
  message is at most 50 lines**: model id, open choices first, then per step one or two
  lines (clock, tests red/green, what was built), findings, the names against before,
  what you did not check.

## Points the rows leave open (build the nearest reading the proofs allow, list each)

- Row 1: `infeasibilityRay(_ w: borrowing Worker) -> [Double]?`: the engine's
  `lastDualRay` "converted as `SimplexAnalysis.dualRay` is (unscaled, `farkasCheck`'s
  signs)": find that conversion and reuse it; which LP does the ray belong to: the node
  LP as the engine solved it (bounds changed, cut rows appended, scaled): its length and
  the rows it covers; a node found infeasible by a bound contradiction without a pivot;
  a node ended by presolve or by the cutoff (no ray: nil); the hot-started engine
  (SPX-04: factors kept between nodes): is `lastDualRay` the ray of THIS node's run.
- Row 2: `fromRay(_ y:lp:)`: "compensated sums" (which routine of the package); the
  point above on negligible multipliers and missing bounds; the row's example.
- Row 3: `cleaned(globalLower:globalUpper:n:)`: "the dropping rule of CUT-03.4" (find it
  in the cuts code and say what it is); the point above on WHICH bounds: the row's
  signature says global bounds: build what is proved (original bounds, or global bounds
  with the row marked as cutoff-dependent when the global bounds are), and say which.
- Row 4: the pool: "refuses a row equal to a stored one (to 1e-9 relative)": equal up to
  a positive factor, or entry for entry (say; a scaled copy is the same row); "the row
  idle longest leaves"; a struct owned by the `SearchTree` actor (the note).
- Row 5: `tightenExtra`: τ is which tolerance; through `accepted` and `setBounds` (the
  propagator's own gates: read them); the trail: a tightening by an extra row is undone
  by `undo` like any other (step 5 of TRE-01's review tested the undo: extend that test
  to a node that used extra rows: REQUIRED: a bound of one node leaking into another is
  critical); `work` grows by the row's length.
- Row 6: "a ray failing the check is counted only" (a counter in the summary).
- Row 7: "the worker's pool snapshot (refreshed with the global bounds)"; "`false` closes
  the node": what the closed node hands over (above); `lastActive`; with `dualProofs`
  on and `nodePropagation` off "the node step of TRE-01.5 runs with the pool's rows
  alone" (the note): build and test that combination too.
- Row 8: every pool row with `usesCutoff == false` holds to 1e-7 at every enumerated
  feasible point; the optimum equals the enumeration's: on models where the search ends
  in F1's numerical failure the row cannot be met: count them, name the seeds, and pin
  what holds (as TRE-01.7 did: read its section in the report).
