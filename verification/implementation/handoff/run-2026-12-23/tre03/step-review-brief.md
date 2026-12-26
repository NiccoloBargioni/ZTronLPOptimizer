# Brief: review of ONE step of group TRE-03 (dual proofs from the cutoff; the pool)

You are the reviewer the specification names for one step ("Opus 5.5 · high, this step";
the run uses the current Opus) of a Swift 6 LP/MILP solver package. Your step number `k`
(1 to 5) is in the message that sent you here. **State your exact model id in the first
line of your final message.** The owner is away; these rules are fixed.

The group works behind the option `search.dualProofs` of the branch and bound search
(off by default). Group TRE-02 before it made a row from the Farkas ray of every node LP
that is infeasible, kept such rows in a pool and read them at later nodes. This group
makes a row from a node that is closed **by its bound**: with multipliers y of the node LP
and reduced costs d = c − Aᵀy, every point worth at most the cutoff U satisfies
`d·x ≤ U − ρ` in the form the pool keeps (step 1, `DualProofRow.fromCutoff`); the engine
hands out the multipliers of its last solve (2, `lastDuals`); the search makes and keeps
such rows where a node is closed by the cutoff (3); the pool pass reads them at the
current cutoff and closes or tightens nodes with them (4); rows that have done nothing
for a while leave the pool, and a deterministic search stays deterministic (5). Step 6 is
a test and belongs to the group's reviewer. **Three failures to look for above all: a row
that cuts off a point worth having (a point the search's incumbent rule admits, worth at
most the cutoff the row is read at: then the search can return a wrong `.optimal`); a
search that differs by one bit with the option off; and a deterministic search that
depends on timing.**

## Where you read and work

`S` = `/private/tmp/claude-501/s/149215044765/scratchpad/tre03`, `V` = `S/review`,
`G` = `V/step<k>`, `TREE` = `/private/tmp/claude-501/s/149215044765/scratchpad/lanes/t2/pkg`,
`R` = `/Users/admin/Documents/ZTronLPOptimizer` (reading only).

- `G/step.diff`: **your step: what kit k changed against the state before it.**
  `S/kits/TRE-03.<k>` (cumulative whole files after your step), `S/kits/TRE-03.<k-1>`
  (before; for k = 1 `S/base`). Other steps have their own reviewers: a defect wholly in
  another step's lines is one line in your report ("seen in step j"), not a finding of
  yours, unless your step makes it reachable or rests on it.
- `V/spec.md`: design §8.8 and §8.9, and the rows of TRE-02 and TRE-03.
- **The proofs overrule the rows where they say so**, and the author was told to build
  the proofs' way: `R/verification/lean/DualProofs.lean` with its report
  `R/verification/implementation/handoff/redgreen-tre-02/lean/REPORT.md` (section 1: what
  is false as worded, several rows of this group are named; section 3: what the author
  must do differently), and `R/verification/lean/RowTolerance.lean` (header: what the
  allowance of a summed row has to cover). A theorem name the code cites must exist in
  one of these files: check the ones in your step's lines.
- `S/authors/report.md`: the author's account: **read the section of your step and the
  open choices below first.** An open choice is not a finding by itself: judge it, and
  say in one line each whether you would keep it. `S/logs/TRE-03.<k>-red.log`,
  `-green.log`. `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/tre03.md`: what
  the author was asked.
- **`TREE` is shared by the five step reviewers and is at the state after step 6** (all
  six steps; built in debug, warm). The machine is shared with other builds, so there is
  one tree and **one reviewer at a time builds or runs in it**:
  - `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/tre03_lock.sh take <k>`
    before any `swift` command (it waits up to 9 minutes and prints `WAIT` if the lock is
    still held: call it again; give the Bash call a timeout of 600000);
    `… tre03_lock.sh release <k>` right after. **Hold the lock for one build and its
    runs, at most 12 minutes, then release and think without it.** Read, plan and write
    your tests before you take it. A lock older than 25 minutes is broken by the next
    reviewer and the sources put back.
  - Your test file is `Tests/ZTronLPBranchAndBoundTests/ReviewTRE03Step<k>Tests.swift`.
    Write it in `G/` and copy it into `TREE` only under the lock. It stays in `TREE` only
    if it compiles: a build that fails in your file: take your file out before you
    release. A build that fails in another reviewer's file: move that file to
    `V/broken/`, say so in your report, build again.
  - Under the lock: `cd TREE && swift build --build-tests 2>&1 | tail -30` (one build;
    with only a test file changed it takes two to five minutes on this machine: this
    test target is large), then `swift test --skip-build --filter '<suite or test>' 2>&1
    | tail -40`. **Filters only, never a whole test target.** The group's tests:
    `DualProofCutoffTests` (nested in an extension of `DualProofTests`, so the filter
    `DualProofTests` names both), `withDualProofsOffNothingChangesByOneBit`,
    `deterministicRunsWithDualProofsAreIdentical`.
  - **Source mutants**: few (at most four in all), only under the lock, several in one
    build where they do not hide each other, prefer a mutant written in test code;
    `release` puts every source file back from the reference (`V/ref`) and prints
    `RESTORED` for each: after your last mutant build once more before you release, so
    that the next reviewer finds a built clean tree. Never change `V/ref`.
- Because the tree holds all six steps, a test of yours runs the later steps' code too:
  attribute what you see to the step whose lines cause it, by the diffs.
- Do not write to, or run any command in, `R`. Write only under `G` and your one test
  file in `TREE`. No git command that changes anything, no downloads, no sub-agent, no
  background job left, no `lean`/`lake`/`elan`.

## The author's open choices (its final message; each built the proofs' way)

1. Row 1: `reducedCosts` is not read: d is rebuilt from c, the matrix and y
   (`R6e_reported_reduced_costs_cut_a_point`, `R6e_reported_repaired`). The parameter stays.
2. Row 1: a multiplier on a side its row has not is set to zero whatever its size
   (`R6e_missing_bound`, `R6_weak_duality`); `fromRay` refuses such a row, here that would
   lose a healthy one.
3. Row 1: the allowance covers the objective row too (`T1_sum_of_rows`, `T8_stored_row`):
   2·roundoff·|c0| more, and |c_j| in each column's size. The row keeps every point
   `IncumbentRule.admits` whose `internalObjective` is at most the cutoff it is read at.
   Measured on 3,000 edge problems: 2,977 seen, 0 lost, 409 lost without the allowance.
4. Row 3: cleaning at the problem's own bounds, not the tree's global ones
   (`R7_strict_box_fails_at_the_cutoff`), and the kept test once more on the cleaned row
   (`R4g_cleaned_row_may_not_close`, `R6c_kept_rule`).
5. Row 4, more than the row says: a node closed through a cutoff row, or keeping bounds
   one moved, hands the tree the cutoff and not +∞ (`R4e_close`, `R4e_tighten`).
6. Row 3: only the row's two closings make rows (LP `.cutoff`; optimal at or above the
   cutoff). A node closed by the bound it came with, and the closings inside `expand`,
   make none.
7. `DualProofPool.equal` changed: a cutoff row and its multiple are two rows (U is not
   multiplied); without it a healthy row was refused. Ray rows compared as before.
8. Row 5: `now` is the id of the node handed out, as written. Ids count nodes created
   (about two per node processed) and a best-bound search hands out old ids after new
   ones, so "idle for 500 nodes" is not 500 processed nodes. The other reading is not built.
9. Row 5 with the option on and no incumbent: rows 1 to 4 do nothing, but the ageing runs
   on TRE-02's ray rows too, as the row writes.
10. Row 6 (not yours). 11. The suite `DualProofCutoffTests` is nested in an extension of
    `DualProofTests` so that the rows' filter names it.
12. Five tests of earlier groups changed because this group ended their premise:
    `rayRowsHoldAtEveryFeasiblePoint`, `aNodeThatUsedExtraRowsLeavesNoBoundBehind`,
    `threeWorkersFeedOnePoolWithValidRows`, `theFlagsWithoutCodeChangeNothingBesidePropagation`,
    `withBothOptionsOnTheModelsOfTheRowsTestLeaveRowsToCheck`. **Whoever's step.diff holds
    one of these edits judges it: is an expectation weakened, or only its premise restated?**

On determinism the author says: a deterministic search has one worker, and a
deterministic tree holds a row offered for a node that is out and takes it in `finish` of
that node, in the order offered (dropped in `abandon`); the pool changes only between
nodes. The author's numbers (option on against off, 400 models × 4 settings): no
difference in status or objective, values within 1.4e-13, no model with more nodes;
cutoff rows close 4 % of nodes on mixed models and 10 % on pure ones. These are claims:
check the ones your step rests on.

## Grades

- **critical**: with the package's defaults (the option off) a search differs by one bit
  from the state before the group, or returns a wrong answer, because of this group's code.
- **high**: with `dualProofs` on a search returns a wrong answer or can (a row that cuts
  off a point the incumbent rule admits at a value at most the cutoff it is read at:
  give the model, the row and the point; a node wrongly closed; a wrong bound handed to
  the tree, so that a proof of optimality is claimed that does not hold); multipliers
  that are not those of the solve they are said to be of (stale, of a perturbed or scaled
  problem, of the wrong sign for a maximization) where a row is then built from them; a
  deterministic search whose result depends on timing; a healthy case refused (the
  owner's rule: a safety check must not refuse a healthy case: a healthy row thrown away
  wholesale, so that the option does nothing where it should); a test that stays green
  with the thing it names broken, where the thing matters.
- **medium**: false sentences in comments or documentation; a row's "Done when" not met
  as written; a cost in the default path that is measurable (say the seconds, debug).
- **low**: the rest.
Say RAN or read for each, with the command and its output.

## What to do

1. **The row against the code**: every clause of "Do" and "Done when" of row TRE-03.<k>,
   one line each: met, met differently (how, and which theorem carries it), not met.
2. **The mathematics of your step's lines, by hand, in exact terms first:**
   - step 1: weak duality for the row as built (which sign of a multiplier belongs to
     which side of a row, what a multiplier on a missing side does, a maximization, an
     infinite column bound, a free column, an equation, a ranged row, the constant c0);
     ρ and where a node's bounds may and may not enter it; the allowance: what an admitted
     point may miss the summed row by, the objective row included; `atLeastForm(cutoff:)`
     at a cutoff other than the one the row was made at; `cleaned` for a cutoff row.
   - step 2: of which solve the multipliers are (the last one of this worker: after a hot
     start, a warm start, a solve ended by `.cutoff`, by an iteration limit, a failed
     one, a node solved by another worker), in which units and signs (scaling,
     perturbed costs, a maximization, the engine's internal sense), and what an engine
     without them does (the interior point).
   - step 3: at which closings a row is made and at which not; which cutoff, which y,
     which bounds it is made and cleaned with; what happens to a row that fails its
     check; the counters.
   - step 4: a row made at cutoff U₁ and read at a later U₂; no incumbent; what closing
     a node through such a row hands the tree as its bound, and what that does to the
     search's final bound, gap and status; rows that tighten instead of closing.
   - step 5: what `age(now:)` removes and when it runs; that removing a row can change
     nodes but never an answer; the order rows enter the pool in a deterministic search
     (every path: `finish`, `abandon`, a node that is out, a restart of the worker).
3. **Attack your step's own lines** with cases you write (small models by hand, and a
   seeded family: the tests' own generators where they fit; a reference by enumeration
   for the answer): degenerate node LPs, an integer column with a wide box, a column
   whose terms cancel, costs of very different sizes, an incumbent found before and after
   the row was made, an incumbent equal to the node's bound, a model with no incumbent,
   tolerances at the edge both ways, both node engines, two or three workers where your
   step touches shared state.
4. **The step's tests**: for each, one mutant of the step's code that should turn it
   red; say which survive.

## What you hand back

1. Findings as failing tests, confirmations as passing ones (the owner's rule: a test
   for everything found; a claim "this cannot be tested" gets its test attempt too). In
   your one Swift test file: suite `ReviewTRE03Step<k>FindingTests` (one bare failing
   test per finding, red now, named by what should hold, no `#require` before the
   expectation that must be seen red) and `ReviewTRE03Step<k>ConfirmationTests` (green:
   what you checked and found right, the mutants you killed as far as a test can hold
   them). A copy of the file in `G/`. The output of your last run of both suites in
   `G/review.log`.
2. `G/report.md`: findings by grade (file, line, test, RAN or read, the command and its
   output); the table of item 1; your one-line judgment of each open choice that is your
   step's; what is sound; mutants and which survived; the smallest repair seen for each
   finding (NOT built); what you did not check.
3. A final message of at most 30 lines: model id first; findings by grade with test
   names; the row's clauses that are not met; what you did not check.
