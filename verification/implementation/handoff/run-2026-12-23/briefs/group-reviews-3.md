# Brief: the review of a whole group (MPR-03, DEF-01 or TRE-03; your first message says which)

You are the reviewer the specification names for the group ("Fable 5.2 · xhigh, the whole
group": rows MPR-03.7, DEF-01.8, TRE-03.6) of a Swift 6 LP/MILP solver package. **State your
exact model id in the first line of your final message.** The owner is away; these rules
are fixed.

## Time (the owner's word: a pass must not run for hours)

**Hand back by the clock time in the message that started you, with whatever is finished**
(read the clock with `date -u`). A review that covers points 1 to 3 of your list well is a
good hand-back; say what you did not reach. At most 5 builds in all. The machine is slow
(another project runs simulators on it: a whole build takes 10 to 25 minutes, a test that
reads a clock can fail from the load alone: run such a test alone before you count it).

## Where you read and work

`R` = `/Users/admin/Documents/ZTronLPOptimizer` (the owner's checkout: **read only; run no
command in it, and no program whose log or cache would land in it**). `G` and `TREE` are in
the message that started you.

- `TREE`: `Sources`, `Tests`, `Package.swift` as they are in the checkout at the minute you
  were started. `G/ref` is a copy of `Sources` and `Tests` as you got them. Write only under
  `G`: your test files in the test target a test belongs to under `TREE/Tests/`, everything
  else in `G/scratch`. Change sources only as mutants, restored afterwards (`cmp` against
  `G/ref`).
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (the name is in your first message; take waits up to 9 minutes
  and prints `WAIT`: call it again, Bash timeout 600000; release at once; nothing of yours
  compiles or tests after the release). One build and its runs per hold, at most 20
  minutes. Filters only, never a whole test target (`swift build --build-tests`, then
  `swift test --skip-build --filter …`). Debug builds only.
- HiGHS 1.16.1 (`/opt/homebrew/bin/highs`) is the owner's reference where a model's truth
  is in doubt; **run it only after `cd G/scratch`** (it writes `Highs.log` where it stands).
  `python3 -I` for every Python run; exact fractions as the judge of a numerical claim.
- No git command that changes anything, no downloads, no sub-agent, no background job left
  behind, never `lean`, `lake` or `elan` (they download; to compile a Lean file use
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean <file>` only). Stop only programs
  you started.
- If a message says HOLD: finish the running command, restore the sources, write
  `G/HELD.md` (where you stand, the next three steps), end with a message that starts `HELD:`.

## Grades

- **critical**: a wrong answer leaves as right: `.optimal` with a value that is not the
  optimum beyond the tolerances, `.infeasible` for a model with a point the independent
  checker of §13.4 accepts, a bound handed over that is above the optimum, a row or a
  tightened bound that cuts off a feasible point and changes an answer, a postsolved point
  that violates the problem as given and leaves as `.optimal`; with the group's option on
  or off (anything in a default weighs more).
- **high**: a healthy case refused or lost (the owner's rule: a defense must not refuse a
  healthy case; it is weakened by the measured error instead): a solve that fails, does not
  end, or ends without its proof on a model HiGHS solves; an answer that is not bit for bit
  what the same solve gives with the option off, where the rows promise that; a test that
  stays green with the thing it names broken, where the thing matters; a determinism
  promise broken.
- **medium**: false sentences in comments, doc or the specification's rows; a row's "Done
  when" not met as written; costs (time, memory) nobody measured.
- **low**: the rest.

Say RAN or read for each claim, with the command and the numbers. **Every finding gets a
failing test** (suite `Review<GROUP>GroupFindingTests`, file `Review<GROUP>GroupTests.swift`,
with `<GROUP>` = `MPR03`, `DEF01` or `TRE03`), named for what must hold; every confirmation
a green one (`Review<GROUP>GroupConfirmationTests`). A claim "this cannot be tested" gets
its attempt too. Do not repair anything.

**Known and not to be reported again:** every finding that is a red test in `TREE` today.
The lists of red names of the checkout, by target, are in
`R/verification/implementation/handoff/run-2026-12-23/`: `whole-core-after-spx2-names.txt`
(124), `whole-simplex-after-spx2-names.txt` (86), `whole-ip-after-spx2-names.txt` (13),
`whole-optimizer-after-spx2-names.txt` (11), `whole-bb-after-search5-names.txt` (298: the
branch-and-bound target with group TRE-03, the engine repair and the fifth pass of the
search in). Newer than those lists: the facade repair (item 62 (j); the Optimizer target
has 8 red names since, `whole-optimizer-after-rep-aut-names.txt`, the CP-SAT target 3,
`whole-cpsat-after-rep-aut-names.txt`) and the sixth pass of the search (item 90: two
names gone, `anIncumbentKeepsNoBetterPointOut` and
`theLastLeafsOwnBoundIsNoContradictionToItsPoint` new and red by design;
`searchesWithAnUnresolvedLeafAgree` is red or green by chance: two leaves within the
gap, item 90 (f)). §13.17 items 88 (e),
89 (e) and 90 (d) of the specification sort them. Their open ends
are yours. Six of those names are no finding of yours when they turn up red or green in a
run of your own: five read a clock or a limit and go red on a loaded machine
(`aLooseGapStopsEarlyAndReportsIt`, `propagationChangesNoAnswerOnTheReviewsFamily`,
`theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers`,
`theSearchWithGomoryAndMIREnds`, `aDeadlineReturnsTheCandidatesFoundSoFar`), and
`theObservedEngineIsTheSearchOfSimplexItself` is red in about 3 runs of 5 alone: a
deterministic search is not the same each time in one process, because the dense solve of
the system library rounds by the alignment of its right-hand side (item 77 (i), known,
open). Before you call any difference between two runs of one search a finding, run the
pair again: that defect moves last bits.

## What is yours: MPR-03 (doubleton equations in the MILP presolve; rule `.doubletonEquations`)

Read first, all under `R`: `SPECIFICATION-v0.2.md` §7.8, the rows (grep `^| MPR-03\.`), and
**§13.17 items 76 (the group, its step reviews, the repair), 78 (MPR-04, built on it), 85
(the second repair pass of the presolve: chains, ends that cross, the cost update, a row
that left the problem), 59 (j)**; the step reviews in
`verification/implementation/handoff/review-mpr-03/` and `redgreen-mpr-03/`; the repairs'
reports `handoff/run-2026-12-23/rep-mpr/REPORT.md` and `rep-pre2/REPORT.md` with their
briefs in `handoff/run-2026-12-23/briefs/`; the Lean headers of `DoubletonEquations.lean`,
`DoubletonErrors.lean`, `DoubletonDuals.lean`, `CostLoss.lean`, `SingletonReach.lean`,
`RemovedRows.lean`, `PostsolveQuotients.lean` in `verification/lean/` ("where the claims
stop").

1. The rows MPR-03.1 to MPR-03.7 against the code as it stands after two repair passes,
   clause by clause: what of each row's "Do" and "Done when" is still true. Say where the
   rule runs today (which rule sets hold it, which solves reach it by default).
2. **The two repair passes have had no review of their own: where they touch the rule they
   are yours** (the limits on the ratio of the two coefficients and on what a cost update
   may lose; what a step that a limit refuses costs: a healthy step refused is the owner's
   "defense that refuses a healthy case").
3. **A wrong answer through the rule is the failure to look for.** At least 3,000 seeded
   models of your own with planted doubleton equations: ratios of the two coefficients from
   1e-6 to 1e6, both columns continuous, one integer, both integer (what the substitution
   does to wholeness and to the bounds of the kept column), chains of doubletons, a column
   in many other rows, costs of very different sizes, sides up to 1e9, free columns, bounds
   that cross within the tolerance, infeasible and unbounded models. Solve with the rule on
   and off (explicit `rules`, and every default that holds it) through `Simplex` with
   presolve, the search with `presolve: .reduce`, and `Automatic()`; compare status and
   objective with HiGHS and with the solve without presolve; **check the postsolved point
   on the problem as given** with the independent checker's rule, and where the row's
   promise covers them the duals and the basis. Say for each disagreement which side the
   checker's rule is on.
4. The overlay (MPR-03.1, .2): every reader of a column or a row sees the overlaid values;
   look for a reader that still reads the stored matrix (a rule added since: the repairs,
   PRE-22 to PRE-24, MPR-04), by reading and with a mutant.
5. What the rule costs on a large model (time of presolve with it on and off on a model of
   100,000 entries of your own making), and how often it fires on the MIPLIB 3 models in
   `R/.corpora` (read only; copy a file into `G/scratch` before you read it with a tool).
6. The step reviews' open findings (the journal: `python3 -I R/Scripts/step.py status` is
   not yours to run; read `SPECIFICATION-v0.2.md` item 76 for them): which the repairs
   made worse or moot; any that should have been graded higher.
7. Five mutants of your own on the repairs' code: which tests notice.

## What is yours: DEF-01 (defense D1, the certified postsolve)

Read first, all under `R`: `SPECIFICATION-v0.2.md` §13.1 and §4.2, the rows (grep
`^| DEF-01\.`), and **§13.17 items 83 (an unbounded LP of the corpus answered `.optimal`),
84 (the group: seven step reviews, the repair, and the regression its merge brought: a
false cutoff in a search, repaired by `REP-cutoff`), 86 (the engine repair of 2026-12-24,
which changes when an "infeasible" stands)**; the step reviews in
`handoff/run-2026-12-23/def01/step1` to `step7` and `AUTHOR-REPORT.md`; the repair's
`handoff/run-2026-12-23/rep-def01/REPORT.md` and `REPORT-cutoff-tail.md`; the Lean headers
of `PostsolveQuotients.lean`, `ThinRays.lean`, `RoundedRowDuals.lean`, `PresolveAudit.lean`,
`UnscaledResolve.lean`.

1. The rows DEF-01.1 to DEF-01.8 against the code as it stands, clause by clause.
2. **The repair and the regression's repair have had no review: they are yours in full.**
   The regression matters most: for three hours on 2026-12-23 the engine's `.cutoff` on
   some node LPs was above the node LP's optimum (multipliers up to 5e11; the duals of
   basic rows are set to 0 now: `RoundedRowDuals.lean`). Audit it again on families of
   your own: every `.cutoff` of `Simplex(.dual)` and `Simplex(.primal)` in at least 500
   searches (with and without cuts, 1 and 3 workers) against a reference solve of the same
   node LP; and every bound a search hands over against HiGHS.
3. **The measure itself, both ways.** A wrong postsolved answer that it passes (critical):
   plant faults with the hook of DEF-01.5 at every step kind the presolve has today (the
   rules added since the row was written included: doubleton equations, dominated and
   duplicate columns, free column singletons, slack columns, forcing rows) and count which
   the measure sees; a right answer that it refuses or replaces by a worse one (high): on
   at least 2,000 healthy seeded LPs and on netlib (`R/.corpora`, read only) count the
   second solves, what each cost, and whether the answer returned is the better of the
   two by the independent checker's rule.
4. The contract of §4.1 and §4.2 as the repair changed it (item 84 lists the sentences of
   the specification that are no longer true and were left for the owner): say for each
   whether the code or the sentence is right, with a model.
5. `InteriorPoint.solve` (DEF-01.6): the same measure on a crossover vertex and on an
   interior point; an answer that came without crossover.
6. The audit of DEF-01.7 and .8 (`auditedExpand`): does it name the step that broke the
   answer, on planted faults at every step kind; what it costs in memory on a model of
   100,000 entries; that nothing of it runs with the audit off (bit for bit).
7. What the measure costs with presolve on, in time, on 200 LPs of your own and on netlib.
8. The step reviews' open findings (item 84): which the repairs made worse or moot.
9. Five mutants of your own on the repairs' code: which tests notice.

## What is yours: TRE-03 (rows from nodes closed by their bound, the pool's ageing; option `dualProofs`)

Read first, all under `R`: `SPECIFICATION-v0.2.md` §8.9, the rows (grep `^| TRE-03\.`), and
**§13.17 items 87 (the group, its five step reviews, the repair, what is open and the four
choices left for the owner), 79 (TRE-02, which it is built on)**; the step reviews in
`handoff/run-2026-12-23/tre03/step1` to `step5` and `AUTHOR-REPORT.md`; the repair's
`handoff/run-2026-12-23/rep-tre3-REPORT-final5.md`; the Lean headers of
`CutoffRowRounding.lean`, `DualProofs.lean`, `DualBound.lean`, `CutoffSigns.lean`. **The
review of group TRE-02 is in** (`R/verification/implementation/handoff/run-2026-12-23/grp-tre02/report.md`;
item 79, last two paragraphs; its tests: `ReviewTRE02GroupTests.swift`): what it found is
known, do not report it again. Its finding 1 (with `nodePropagation` and `dualProofs`
together a search loses a point on models at the tolerances' edge, its family `edgeCycle`)
went to a repair pass of the search, the sixth: **§13.17 item 90, in the checkout since
05:04 UTC on 2026-12-24** (the message that started you says whether it is in `TREE`).
Item 89 is the fifth pass of the search, which changed how a point is judged
where the presolve freed a side (`TreeSearch.isFeasible`, `solveWhole(withFreedSides:)`):
it is in `TREE` and is not the group, but the cutoff rows are read beside it.

1. The rows TRE-03.1 to TRE-03.6 against the code as it stands after the repair, clause by
   clause.
2. **The repair has had no review: it is yours in full.** The allowance of a cutoff row now
   reads bounds that the rows of the problem imply at the root (`K1_implied`) and, for a
   column with a cost, the bound that the cutoff gives it, paid for by a share of the cutoff
   in the stored row (`K3_share`, `K4_stored_row`; the constant
   `dualProofAffordablePayment` = 1e-6 is the pass's judgement); the stored row is read at
   every later cutoff (`K4_read_at_any_cutoff`; refuted: a payment fixed at the cutoff of
   the day the row was made). Check the Swift code against each theorem's hypotheses: which
   bounds are read (root level only? never a node's: `K1_a_bound_of_a_node_is_not_one`),
   where every least value exists (`K2_needs_every_least_value`), what happens to a column
   without a cost (`K2_cost_zero_gets_nothing`).
3. **A cutoff row that closes a node holding a point better than the incumbent is the
   failure to look for** (critical: the optimum is lost). `dualProofs` on, with and without
   `nodePropagation`, both node engines and `InteriorPoint` as node engine, 1 and 3
   workers, on at least 1,500 seeded models of your own (pure integer ones by enumeration
   of every point against every stored row read at the final cutoff and at the cutoff of
   its insertion; mixed ones against HiGHS with an exact gap; equality rows, free and
   negative columns, columns without an upper bound, columns that neither the rows nor the
   cutoff bound, coefficients from 1e-6 to 1e6, a long objective, an objective step, a
   maximization, models whose first incumbent is far from the optimum so that the cutoff
   moves a lot): status and objective those of the search without the option; never
   `.infeasible` or a worse optimum.
4. The pool's clock (`uses`), ageing and eviction after the repair: a row that is used
   stays, a row that is not used leaves, with several workers; determinism (three runs to
   the bit with `deterministic` on, 1 and 3 workers).
5. **One place the session merged by hand:** `TreeSearch.swift`, the case `.cutoff` of the
   node's answer: the checkout's comment was kept and row TRE-03.3's block
   (`keepCutoffProof` on the engine's `lastDuals`) put after it, before the `checked`
   bound. Read that the merged code is what both sides meant, and that the duals read
   there are those of the node LP that was cut off (not of an earlier solve).
6. What the group costs with the option off (bit for bit, as the rows promise) and on
   (time per node on a model of 1,000 rows; the pool's memory at capacity; the repair
   measured 1.23 times the time to build a row, in a debug build under load).
7. The step reviews' open findings (item 87 (f)): which the repair made worse or moot;
   any that should have been graded higher. Known, not again: healthy rows still lost on
   columns that nothing bounds (`healthyRowsAreKeptWhereACostHasNoLeastValue` and the two
   tests under the 2 % limit).
8. Five mutants of your own on the repair's code: which tests notice.
9. **The sixth pass of the search has had no review either, and it is code of the option**
   (item 90; `TreeSearch.searchedAgain`, `Node.proofOrigin`, `Node.leavesProofsAlone`,
   `SearchTree.absorb`'s "once", `FinalCheck.provesNoAcceptedPoint`; papers
   `R/verification/implementation/handoff/run-2026-12-23/rep-search6-papers/report.md`).
   With `nodePropagation` and `dualProofs` together a node is now searched a second time
   without the pool. Look for: a second search that does not end or is taken twice (several
   workers); a bound of the tree that is wrong while an origin is searched again (the draft
   carries the origin's bound: is anything the search proved or reported in between taken
   back, and is a bound event ever above the answer); an answer that differs from the
   search with `nodePropagation` alone (the pass: 0 lost of 24,000 pairs with one worker;
   try three workers and families of your own); what a second search costs on a healthy
   model of 1,000 rows; the three closings that the pass says it did not cover (its
   section 5). Its two failing tests are known (`anIncumbentKeepsNoBetterPointOut`, medium,
   older, in the default search; `theLastLeafsOwnBoundIsNoContradictionToItsPoint`, low):
   not again. If time is short, points 2, 3 and 9 come first.

## What you hand back

`G/report.md`: findings by grade, each with its test's name, RAN or read, the command and
the numbers; "the rows against the code"; what is sound, with the counts; the mutants;
**your judgment of each decision the session or a repair pass took alone** (the items of
§13.17 name them: keep, change, or "the owner must say", with the reason in two
sentences); what you did not check. `G/review.log`: the test runs as they printed. Your
test file stays in `TREE` and a copy goes to `G/`. The sources of `TREE` equal `G/ref` when
you end.

The final message: at most 60 lines, plain sentences, the model id first; critical and
high findings first with their numbers, then counts of what is sound, then what was not
checked. No table wider than four columns.
