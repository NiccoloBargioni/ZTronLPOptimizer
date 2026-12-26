# Brief: one model, one optimum; and no "optimal" that is worse than a point the search's own rule admits (group review of TRE-01, finding F1; critical by the letter, narrow in reach; the default search)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. Hand back the pieces that
  are finished and proven; an unfinished piece is taken out of the kit and described. At
  most 5 builds, and one more for the proof run of the rules.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`, 1.16.1) only after `cd` into
  `S/authors/scratch`. No sub-agents. No downloads; never call `lean`, `lake` or `elan`
  (the session compiles a Lean file you write into `S/lean`; no Mathlib).

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- A safety fix must not refuse a healthy case; weaken by the measured error
  (2026-12-03): a model that the search answers rightly today keeps its answer, its
  status and, where nothing is on the edge of a tolerance, its nodes and iterations.
- HiGHS is the reference for a numerical pick (2026-12-14). Here it does not decide: on
  the twelve models of the table below HiGHS at its defaults agrees with none of the
  three readings on all of them. **The reading is therefore fixed by the session (a
  decision taken without the owner, to be told once): `.optimal` promises the optimum
  among the points that the search's own rule for incumbents admits on the problem as
  given** (`IncumbentRule.admits`; the column "own rule" of the table). It is the one
  reading under which both finding tests can hold with `.optimal`, it is the rule by
  which the search takes its points, and it is HiGHS's default answer on five of the
  seven models where HiGHS has an optimum at all.
- An open choice gets a switch only when the owner asks for one: build one way, say
  which other ways you measured.

## Read first

- `R/SPECIFICATION-v0.2.md` §13.17 item 75: the review of the whole group (grep "F1,
  critical by the letter") and what the fourth search pass measured and left (grep "C,
  the older part"); items 91, 93 and 97 (how a side of a row of whole numbers, and of a
  row with a continuous column, is read since 2026-12-24: one function for the search,
  CP-SAT and rule M3; `Sources/ZTronLPBranchAndBound/IntegerRows.swift`, `MixedRows.swift`).
- The fourth pass's report, section "C. One model, two optima: the table":
  `/private/tmp/claude-501/s/149215044765/scratchpad/rep-search4/authors/report.md`
  (lines 76 to 126), and its scripts beside it in `authors/scratch/`: `ownrule.py` (the
  optimum of the own rule's reading: HiGHS at 1e-9 on the model with every row side
  moved out by 1e-7 of the row's unit, the bounds of the continuous columns by 1e-7 and
  the bounds of the integer columns at the last whole number within 1e-7), `agree.py`,
  `models/hostile.txt` (2,200 hostile models and 1,300 healthy ones). Use `ownrule.py`,
  or enumeration where the model is small, as the independent reference: never the
  package's own answer.
- The review's papers: `R/verification/implementation/handoff/run-2026-12-23/grp-tre01/report.md`.
- The code: `Sources/ZTronLPBranchAndBound/TreeSearch.swift` (`solveAndExpand`,
  `case .infeasible`: a node whose LP the engine calls infeasible is closed with nothing
  kept), `BranchAndBound.swift` (`nothingBetterPassesTheFinalCheck`, line 1266: the
  second search that the fourth pass built for a leaf point of the wider rule; the event
  `pointRulesDisagreed`), `IncumbentRule.swift`, `NodeLPStrategy.swift` (what a node
  engine hands back with an "infeasible": its ray), and the root presolve's ends of
  integer columns (`PresolveRules+MILP.swift`: `wholeEnd`, `PresolveWorkspace.integerSnap`).

## The finding (do not edit its tests; `Tests/ZTronLPBranchAndBoundTests/ReviewTRE01GroupTests.swift`)

`ReviewTRE01GroupFindingTests`:
- `oneModelHasOneOptimumWhicheverEngineSolvesItsNodes` (red on 155 without presolve
  rules, and on 85 and 778 with every default): two deterministic searches of one model
  that differ only in the method of the node engine both answer `.optimal`, further
  apart than the gap (778: 10.7202 primal, 4.6926 dual; 85: −13.6985 and −16.7012).
- `anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits` (red on 63, 85, 406, 793, 980;
  52 and 67 are green now): `.optimal` v where a point that
  `IncumbentRule.admits` takes on the problem as given, and that the checker accepts,
  is better than v by far more than the gap (406: −21.4228 beside −25.0000015).

The models are planted on the very edge of the rule for incumbents
(`ReviewTRE01Step3.planted(seed:mixed:)`, 0.9e-7 off their sides). Measured by the
review on seeds 1 to 1000 in eight configurations: 39 of 5,095 `.optimal` answers on
10 models are the optimum of no reading; 20 models have two optima. Where the better
point is lost, by the review's reading and one probe run: (1) the root presolve's bound
tightening answers at the root from a problem that no longer holds the point (63, 406,
980: one node); (2) a node engine's "infeasible" closes a node where the rule admits a
point (52, 406, 793 with the integer columns fixed at the witness's values: infeasible
for the primal, the dual and the unscaled primal method); (3) since the third pass a
leaf point may pass by the checker's 1e-6 where the rule's 1e-7 refuses it.

Three judges of "is there a point here" work at three measures in one search: the node
engine (1e-7 of its scaled copy), the rule for incumbents (1e-7 of the row's own unit on
the problem as given), the checker (1e-6 relative). **Tried and rejected by the fourth
pass, do not try again:** one primal tolerance of 1e-6 for node LPs and incumbents (it
moves the edge and does not remove it: 4,155 answers agree with HiGHS against 4,237,
4 failures against 0).

## What should hold after the repair

A. An answer `.optimal` v is the optimum of the own rule's reading to the gap: no point
   that `IncumbentRule.admits` takes is better than v beyond the gap. Both tests green
   with the status `.optimal` where the model has such an optimum, and the value that
   `ownrule.py` gives (table: 63 → 4.99999991, 85 → −16.7012, 406 → −25.0000016, 778 →
   4.69264, 793 → −31.6196, 980 → 10.9999999, 155 → −0.298806).
B. Where the search cannot know that within its limits, it does not say `.optimal`: the
   weaker status the package has for it (`.feasible(stoppedBy: .searchExhausted)`) with
   the best point it has. That passes the tests too, and it is the fallback, not the
   aim: say for each of the nine red cases which of A and B it ends in.
C. Nothing is paid by a healthy model: on the 1,300 healthy models of `hostile.txt`
   (2,600 searches) and on the review's own family (`ReviewTRE01Group.own`) every
   status, objective, node count and iteration count is what it is today, or the
   difference is listed and explained.

## The mechanism the fourth pass proposed, to measure first

"An 'infeasible' of a node that says by how much, and a node kept open where that is
less than the rule for incumbents allows":
1. For a node LP that the engine calls infeasible, take its certificate (the ray) and
   compute, in the units of the rule for incumbents on the problem as given, how far the
   sides and bounds the certificate uses would have to move before it proves nothing
   (`verification/lean/SideRounding.lean` has that quantity for the engine's own second
   solve: `moved_certificate_value`, `moved_certificate_proves`; the simplex has
   `shareThatUndoes` for it since 2026-12-24, `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift`).
   Count first, on the nine red cases and on the 1,000 planted models, how many closed
   nodes are narrow in that sense (less than the rule's allowance) and how many healthy
   models have even one (it should be none, or nearly).
2. A narrow node is not proven empty for the own rule's reading. Candidates, in the
   order of what they cost: solve it once more with its sides moved out by what the rule
   allows, less a margin (the point it finds is then tested by the rule itself, and the
   node branches as any other); or keep the node's bound and let the answer be B.
3. The root presolve: an end of an integer column, or a side, that the root tightening
   reads more narrowly than the rule for incumbents reads it loses the point before any
   node (63, 406, 980). The snap of rule 6 was aligned by the fourth pass
   (`integerSnap`); find what is still read more narrowly, by tracing 63, 406 and 980
   with the presolve's rules one at a time.
4. What decides between the two values of 778 and 85 (primal against dual, every
   default): trace which node each engine closes that the other keeps.
Say what you measured for each before you build; build the one that reaches A on the
most cases at no cost to C.

## What must not move

- Before and after, each in its own hold, names with `names.sh`: the search target in
  parts (`--filter 'ZTronLPBranchAndBoundTests\.[A-E]'`, `[F-N]`, `([O-QS-Z]|[a-z_])`,
  `Review[A-M]`, `Review[N-Z0-9]`, `R(?!eview)`, each with
  `--skip ReviewSPX01GroupSearch --skip SimplexOlderFinding`), the two pins
  `--filter 'ReviewSPX01GroupSearch|HandedOnEnds'`, and the optimizer and integration
  targets whole (`ZTronLPOptimizerTests\.`, `ZTronLPIntegrationTests\.`: the MIPLIB 3
  corpus tests are there). The session's newest lists of the checkout are in
  `R/verification/implementation/handoff/run-2026-12-23/rep-plain/whole-after-*-names.txt`.
- Seeded tests that stay: the planted mixed family, seeds 1 to 1000, both node engines
  with every default: (i) no two `.optimal` answers of one model further apart than the
  gap; (ii) every `.optimal` answer within the gap of `ownrule.py`'s value, with the
  values pinned in the test for the models where the two differed before; (iii) the
  1,300 healthy models: statuses and objectives one by one as before (pin a digest and
  the counts).
- The families of the kits of 2026-12-24, by their own tests, green before and after:
  `MixedRowsRepairTests`, `WholeRowsRepair`, `SideReading`, `PlainEndsRepairTests`,
  `WithinTheCheckFamiliesTests`.
- Change only files of `Sources/ZTronLPBranchAndBound` and, for point 3, the two
  presolve files named above (additions and the one reading; say first in your report
  if another file was needed). No public declaration added, renamed or removed, but a
  new case of `DefenseEvent.Kind` if a narrow node needs its event (say so under
  "decisions taken alone").

## Final message (at most 50 lines)

Your exact model id first; the counts of point 1; per red case: A or B, the value, the
reference's value; the mechanism built, with file and line ranges, and the ones measured
and not built; the cost (extra node LPs, extra searches, time) on the planted and on the
healthy family; C's comparison; PROOF as the rules ask; the kit (`S/kits/REP-final`,
made with `snap.sh`); every test red now that was green before; a Lean file if there is
new mathematics (what a moved certificate proves is in `SideRounding.lean` already: cite
it by its theorem names, add only what is new); what you did not check; decisions taken
alone.
