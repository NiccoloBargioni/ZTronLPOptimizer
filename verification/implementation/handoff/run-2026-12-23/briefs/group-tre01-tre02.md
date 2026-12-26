# Brief: the review of a whole group of the search (TRE-01 or TRE-02; your first message says which)

You are the reviewer the specification names for the group (rows TRE-01.7 and TRE-02.8:
"Fable 5.2 · xhigh, the whole group") of a Swift 6 LP/MILP solver package. **State your
exact model id in the first line of your final message.** The owner is away; these rules
are fixed. Another reviewer has the other group at the same time, in a tree of its own.

## Where you read and work

`R` = `/Users/admin/Documents/ZTronLPOptimizer` (the owner's checkout: **read only; run no
command in it, and no program whose log or cache would land in it**),
`G` = `/private/tmp/claude-501/s/149215044765/scratchpad/grp/<tre01|tre02>`, `TREE` = `G/pkg`.

- `TREE`: `Sources`, `Tests`, `Package.swift` **as they are in the checkout now**
  (2026-12-23, 18:25 UTC): the two groups, four repair passes of the search and
  everything else in the checkout today. NOT built: your first build is a whole debug
  build. `G/ref` is a copy of `Sources` and `Tests` as you got them. Write only under `G`:
  your test files in `TREE/Tests/ZTronLPBranchAndBoundTests/` (or the target a test
  belongs to), everything else in `G/scratch`. Change sources only as mutants, restored
  afterwards (`cmp` against `G/ref`).
- **Every `swift` command goes through the build lock** (the owner wants few builds at
  once on this machine, and four repair passes share the two places with you):
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <g-tre01|g-tre02>`
  before it (it waits up to 9 minutes and prints `WAIT`: call it again, Bash timeout
  600000), `… release <same name>` right after. One build and its runs per hold, at
  most 20 minutes. **Plan for at most six builds in all**: collect your tests and
  mutants, do the reading, HiGHS runs and hand computation while you wait. Filters only,
  never a whole test target (`swift build --build-tests`, then
  `swift test --skip-build --filter …`). HiGHS 1.16.1 is installed
  (`/opt/homebrew/bin/highs`): the owner takes it as the reference where a model's truth
  is in doubt; **run it only after `cd G/scratch`** (it writes `Highs.log` where it
  stands). `python3 -I` for every Python run.
- No git command that changes anything, no downloads, no sub-agent, no background job
  left behind, never `lean`, `lake` or `elan` (they download; to compile a Lean file use
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean <file>` only). Stop only
  programs you started.
- If a message says HOLD: finish the running command, restore the sources, write
  `G/HELD.md` (where you stand, the next three steps), end with a message that starts
  `HELD:`.

## What to read first (all under `R`, reading only)

- `SPECIFICATION-v0.2.md`: §8.8 and §8.9 (the design), the rows of your group (grep
  `^| TRE-01\.` or `^| TRE-02\.`), and **§13.17 items 75 (TRE-01 and the three repair
  passes of the search), 79 (TRE-02), 80 (f) to (i) (the final check)**: they are the
  record of what is known.
- The step reviews: `verification/implementation/handoff/review-tre-01/` or
  `review-tre-02/` (`step<k>-report.md`), the red/green papers in `redgreen-tre-01/`,
  `redgreen-tre-02/`.
- The repair passes, each with `REPORT.md` and its brief, in
  `verification/implementation/handoff/run-2026-12-23/`: `rep-tre1`, `rep-tre1b`,
  `rep-search3` (the default search: an unresolved leaf, the final check carried into
  the tree, a second whole solve; all three matter to TRE-01), `rep-tre2` (TRE-02).
- Proofs in `verification/lean/`: `NodePropagation.lean`, `NodeKeepsItsBounds.lean`,
  `NodeBound.lean`, `NodeReach.lean`, `FixPropagateCovering.lean`,
  `FractionalFixing.lean`, `FinalCheckAcceptance.lean` (TRE-01); `DualProofs.lean`,
  `RayCheck.lean`, `DualBound.lean` (TRE-02). Read the headers ("where the claims stop").
- **Known and not to be reported again:** every finding that is a red test in `TREE`
  today (the journal counts them per step; `R/verification/implementation/handoff/run-2026-12-23/filter-rep-search3-names.txt`
  lists the 31 red names of the search filter with the last repair in); the findings of
  the five step reviews of group TRE-03, which is NOT in your tree (it is being repaired
  in another copy): `…/run-2026-12-23/tre03/step1` to `step5` (among them: healthy
  cutoff rows lost to rounding on columns without an upper bound; node ids used as a
  clock by the pool's ageing and, in TRE-02.4, by the eviction of a full pool). Their
  open ends are yours.

## Grades

- **critical**: a wrong answer leaves as right: `.optimal` with a value that is not the
  optimum beyond the tolerances, `.infeasible` for a model with a point the independent
  checker of §13.4 accepts, a bound handed over that is above the optimum, a row or a
  tightened bound that cuts off a feasible point and changes an answer; with the group's
  option on OR off (off is the default: anything there weighs more).
- **high**: a healthy case refused or lost (the owner's rule: a defense must not refuse
  a healthy case; it is weakened by the measured error instead): a search that fails,
  does not end, or ends without its proof on a model HiGHS solves; with the option off,
  an answer that is not bit for bit what the same search gives without the group's code
  paths, where the rows promise that; a test that stays green with the thing it names
  broken, where the thing matters; a determinism promise broken.
- **medium**: false sentences in comments, doc or the specification's rows; a row's
  "Done when" not met as written; costs (time, memory) nobody measured.
- **low**: the rest.

Say RAN or read for each claim, with the command and the numbers. **Every finding gets a
failing test** (suite `ReviewTRE0<g>GroupFindingTests`, file
`ReviewTRE0<g>GroupTests.swift`), named for what must hold; every confirmation a green
one (`ReviewTRE0<g>GroupConfirmationTests`). A claim "this cannot be tested" gets its
attempt too. Do not repair anything.

## What is yours: TRE-01 (global bounds, propagation at the root and in nodes, `nodePropagation`)

1. The rows TRE-01.1 to TRE-01.7 against the code as it stands, clause by clause, after
   three repair passes: what of each row's "Do" and "Done when" is still true.
2. **The three repair passes of the default search have had no review: they are yours
   in full**, and they change what the search answers with every option off:
   (a) `rep-tre1`, `rep-tre1b`: a leaf the incumbent rule refuses is solved once more
   whole and, if still refused, closed with its bound kept; the search then ends
   `.feasible(searchExhausted)` and not `.optimal`; reduced-cost fixing from a bound of
   an integer column that is not whole (`FractionalFixing.lean`).
   (b) `rep-search3`, **built on a decision the session took without the owner**: before
   the tree gives up on a leaf it takes the leaf's point as an incumbent if its integer
   columns are whole and the checker's rule (`FinalCheck`) accepts it on the problem as
   given; the bound handed over is the lower of the leaf's checked bound and the point's
   objective. And: an LP whose checked bound is more than 1e-6 (relative) below its
   objective is solved once more, whole (at a leaf, at a pure LP's root, at a node the
   dual simplex cut off); the closer of two solves of a pure LP is returned; a new
   public case `DefenseEvent.Kind.pointRulesDisagreed`.
   Attack both ways. A false `.optimal`: seeded families at the edge of the tolerances
   (wide rows, cancelling terms, integer columns a hair off whole, sides of 1e4 to 1e9,
   planted models that are exactly infeasible but have points within 1e-6), both node
   engines, 1 and 3 workers, against HiGHS with an exact gap and, where the model is
   small, against enumeration: at least 3,000 searches; say for each disagreement which
   side the independent checker's rule is on. A healthy search lost: the same sets,
   counting failures, searches that do not end, and `.feasible(searchExhausted)` where
   HiGHS proves the optimum.
   (c) **A known consequence without a test, yours to turn into one:** on a planted
   model with no exact point (the repair's report, section A: model 63 of the family
   `plantedmixed`) the search answers `.optimal` 9.0 in two configurations and 5.0 in
   three. Each point is one the checker accepts; two values for one model are not one
   optimum. Reproduce it, write the failing test that says what must hold (your
   judgment: the same value in every configuration, or the better of the two, or
   `.infeasible` as HiGHS says at 1e-9: say which and why, with what HiGHS answers at
   its default tolerances), grade it, and count how often it happens on 1,000 planted
   models. Seeds 52, 155 and 183 of the same report are the same question from another
   side (`.optimal` 16.42 where HiGHS says 12 and the exact optimum is 22.82).
   (d) The second whole solve: can it replace a right answer by a wrong or worse one;
   its cost on healthy models (the repair measured: none on 212 LPs and 9,730 searches;
   check on a family of your own); a clock or iteration limit that ends inside it.
3. `nodePropagation: true` against `.none` on at least 500 seeded models of your own
   (pure integer, mixed, with equality rows, with wide coefficient ranges, infeasible
   ones): status and objective equal to 1e-9, never a point lost, never `.infeasible`
   for a feasible model; with cuts on; with 3 workers; determinism (three runs to the
   bit with `deterministic` on).
4. What the group costs with the option off: is the default search bit for bit what it
   is without `SearchOptions` (the rows promise it); read the diff of the hot path and
   say what runs per node that did not before.
5. The step reviews' open findings (journal: TRE-01.1 to .6, eleven open): which of them
   the repairs made worse or moot; any that should have been graded higher.
6. Five mutants of your own on the repairs' code (not on the rows' code the step
   reviews already mutated): which tests notice.

## What is yours: TRE-02 (rows from the rays of infeasible nodes, the pool, `dualProofs`)

1. The rows TRE-02.1 to TRE-02.8 against the code as it stands after `rep-tre2`, clause
   by clause.
2. **`rep-tre2` has had no review: it is yours in full** (its `REPORT.md`, its brief,
   `needed-in-search.diff`).
3. **A row that cuts off a feasible point is the failure to look for** (critical):
   `dualProofs` on, with and without `nodePropagation`, on at least 1,500 seeded models
   of your own (pure integer ones checked by enumeration of every point against every
   pooled row; mixed ones by an LP over the row; equality rows, free and negative
   columns, columns without an upper bound, coefficients from 1e-6 to 1e6, sides of
   1e6, infeasible models, an objective step, a maximization): every pooled row holds at
   every feasible point up to the allowance the code states, the answers are those of
   the search without the option, no `.infeasible` for a feasible model. Both node
   engines; `InteriorPoint` as node engine gives no ray (known, TRE-03's review): say
   what the option then does and whether its doc says so.
4. The verification of a ray (`farkasCheck`, `RayCheck.lean`) against the Swift code:
   which tolerance, on which problem (the node's, with its bounds and cut rows), what a
   ray that is wrong by a rounding error does both ways (accepted although wrong:
   critical if a row follows; refused although right: count them on your models, the
   step reviews measured about a third lost).
5. `tightenExtra` and the reading of pool rows in a node (§8.8 step 2): the allowance,
   a row with a huge coefficient, a row whose columns are all fixed, a snapshot that is
   older than the global bounds; rows read by several workers (determinism: three runs
   to the bit with `deterministic` on, 1 and 3 workers).
6. The pool: capacity, equality of rows to 1e-9, eviction (the clock is known: do not
   report it again; say only whether TRE-02's own tests hold what they name).
7. What the group costs with the option off (bit for bit, as the rows promise) and on
   (time per node on a model of 1,000 rows; the pool's memory at capacity).
8. The step reviews' open findings (journal: TRE-02.1 to .7, fourteen open): which the
   repair made worse or moot; any that should have been graded higher.
9. Five mutants of your own on `rep-tre2`'s code: which tests notice.

## What you hand back

`G/report.md`: findings by grade, each with its test's name, RAN or read, the command
and the numbers; "the rows against the code"; what is sound, with the counts; the
mutants; **your judgment of each decision the session took alone** (keep, change, or
"the owner must say", with the reason in two sentences); what you did not check.
`G/review.log`: the test runs as they printed. Your test file stays in `TREE` and a
copy goes to `G/`. The sources of `TREE` equal `G/ref` when you end.

The final message: at most 60 lines, plain sentences, the model id first; critical and
high findings first with their numbers, then counts of what is sound, then what was not
checked. No table wider than four columns.
