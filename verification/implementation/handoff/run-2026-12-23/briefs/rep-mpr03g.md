# Brief: the doubleton rule behind `presolve: .reduce`: a wrong "infeasible" and two wrong optima (the findings of the group review of MPR-03)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started (`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. At most 5 builds in all.
  Finding 1 green and in a kit is a good hand-back; say what of the rest is left.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into `S/authors/scratch`.
  No sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles
  a Lean file you write into `S/lean`; no Mathlib).

## Read first

`R/SPECIFICATION-v0.2.md` §7.8, the rows (grep `^| MPR-03\.`), §13.17 items 76 (whole, with
the group review at its end), 85 and 89 (c). The review's report with its evidence:
`R/verification/implementation/handoff/run-2026-12-23/grp-mpr03/report.md` (sections 1.1
to 1.3, 4, 5 and 7); its runs, read only, in
`/private/tmp/claude-501/s/149215044765/scratchpad/grp/mpr03/scratch/`. Its tests are in
PKG: `Tests/ZTronLPOptimizerTests/ReviewMPR03GroupTests.swift` (suite
`ReviewMPR03GroupFindingTests`, red; `ReviewMPR03GroupConfirmationTests`, green; the
diagnostic `whatHappensOnTheModelsNamed` prints a seed's steps with `MPR03_SEEDS=<seed>`).
Do not edit a finding test; it goes green by the code. The two by-catch tests of that
suite (`theDefaultSearch…`) are another pass's.

## First, fifteen minutes: three failing tests that the review left out

Three mutants of the review are noticed by no test and no model (its section 5): mutant 5
(`settledBox` answers "crossed" where it is unclear), mutant 7 (the rule does not set
`handsOnComputedEnds`), mutant 9 (the guard on a coarse kept column is skipped). For each,
a test that is green on the code and red under the mutant, in
`Tests/ZTronLPCoreTests/ReviewMPR03GroupOwedTests.swift`; where you cannot build a model
that tells the mutant from the code, say what you tried (the owner's rule: a "cannot be
tested" claim gets its attempt too) and whether the guarded line can ever decide anything.

## Finding 1 (critical behind the option): "infeasible" for a model with an exact point

Test `aModelWithAPointIsNotInfeasibleBehindTwoSubstitutions` (seed 895). The rule
substitutes x4 through `0.3 x4 + 0.007 x1 = 749999999.979` and moves 4·2499999999.93 out
of two sides of 1e10: what is left is 14.780000686645508 where the exact side is 14.78,
and −12.219999313354492 where it is −12.22; both rows are tight at the optimum, and the
tree under the reduced root runs empty after 3 nodes. `losesDigits` compares the rounding
of a moved side with the rounding floor of the row **as given** (7.6e-6, because the row
held terms of 1e10); after the substitution the row holds terms of 15 and the engine
keeps it to 1e-7.

Reach, by the owner's rule (**a defense must not refuse a healthy case; weaken by the
measured error**): what a substitution does to a side is known when it is done (the
rounding of the product it moved out). Either the side goes on with that error, outward,
so that the reduced problem keeps every point of the model (the way the second repair
handed on computed ends), or the step is refused where the error exceeds what the row as
it is afterwards is held to. Measure both on the review's family (how many substitutions
each loses, how many answers move) and build the one that loses fewer healthy steps
without a wrong verdict. The second line of defense is the review's question for the
owner and not yours to build: whether an "infeasible" inside a reduced tree is asked of
the model (item 89 (c)); say what it would cost on the family.

## Finding 3 (high behind the option): "optimal" below the optimum

Tests `aColumnWithACostIsNotPutOnAnEndMovedOutward` (seed 29346: −0.975373 against
−0.975) and `anEndMovedOutwardCostsNoMoreThanTheGap` (seed 48438: 1008.66 against
1009.49). A column with a cost of 3e4 to 7e11 is put on an end that the second repair
moved outward by its rounding. The outward end protects a verdict; as a place to put a
column it is outside the model. Reach: a column that a rule fixes or puts on an end takes
the end the model gives (or the nearest value the model's rows admit), and the outward end
stays what verdicts are read against. A third model without a test: seed 109158 (7.858
against HiGHS's 10.872): give it one.

## Finding 2 (high behind the option), if findings 1 and 3 are in a kit

Test `aChainDoesNotLoseAWholeValueThatTheCheckerAccepts` (seed 64504). The rule raises a
kept column's lower end by 8.3e-15, and four equations of ratio 100 make that 8.3e-7 at
x1, which is then rounded up from 1 to 2. The stored model has no exact point (two bounds
ask x1 ≥ 8586 of each other), so every answer on it is one by tolerance; HiGHS sides with
the lower value on 3 of the 7 chains and with the rule on 4. The conservative way out,
read by the review and not tried: an end that a substitution would improve by less than
the tolerance the end is held to is left where it is (not tightening is always valid).
Build that if it turns the test green and moves no answer of the family away from HiGHS;
otherwise say what you measured and leave it.

## Finding 4 (high behind the option; added 2026-12-24 after the large-sides pass): rule M1 where columns leave

The large-sides pass repaired rule M1 (bound tightening by activity) in mode `.boundsOnly`
only: `Sources/ZTronLPCore/Model/PresolveRules+EndDoubt.swift` (new),
`PresolveRules+MILP.swift` (`tighten`, `wholeEnd`, `isHeld`), `PresolveWorkspace.swift`
(`EndDoubt`, `HeldEnds`, `leans(row:)`); §13.17 item 92 says what and why, and
`verification/lean/CancellingEnds.lean` holds the statements. In mode `.reduceMILP`, the one
behind `presolve: .reduce`, M1 still writes the plain ends and loses what it lost in the
default search. That pass left bare failing tests for it in PKG
(`Tests/ZTronLPCoreTests/LargeSidesRepairTests.swift`, suite `LargeSidesRepairFindingTests`):

- `theOptimumIsKeptWhereColumnsLeave`, five seeds of the review's family: `presolve: .reduce`
  answers "infeasible" for −3750000001 on 35575 and −13.67 for −17 on 38647; 78079, 89011 and
  96799 are within the default gap and off.
- `theEndADoubletonHandsOnHoldsTheValueOfLargeNumbers` (seed 3523): the doubleton rule of
  MPR-03 takes an end by the same arithmetic (`doubletonBounds`): 2.4999995 for 2.5 behind
  `0.1·x + 0.003·y = 30000000.0075`.

What that pass measured and you start from: with the bounds-only repair switched on in mode
`.reduceMILP` as it is, the five seeds came out right or nearer, and **29719 went from its
optimum −2999999997.125 to "infeasible"**: there only whole columns' ends were moved out, and
x3 ≤ −1.8750190735 (typed −1.875) reached the engine as a bound, so that
`1.5·x0 + 1.5·x1 − 1.5·x3 = 8.8125` allows x0 + x1 only up to 3.99998 where 4 is needed (read
from code and trace, not run). A continuous end needs the same care there, and in that mode
there is no row left to lean on once a column has gone: the end that a row hands back to the
column it came from must be one the numbers give (`outwardEnd`, item 85). Two older tests ask
for the plain quotient behind sides of 1e9 and 1.2e8
(`aMissWithinTheToleranceIsNoReasonToRefuse`, `theNumeratorOfAnEndIsFused`): moving every
end out by what it is known to turned them red in the first form of that pass, so the
measure must be the one of the row, not a fixed one. The pass's scripts and logs, read only:
`/private/tmp/claude-501/s/149215044765/scratchpad/rep-sides/` (`authors/report.md`,
`logs/family-red-base-7.log` for the family behind `.reduce` on the sources before it). Add
29719 as a test before you change the code: it is green today and must stay so.

## What must not move

- Before and after, your own lists, each in its own hold:
  `swift test --skip-build --filter 'ReviewMPR03|Doubleton|ReviewMPR04|PresolveChain|CostLoss|SingletonReach'`
  and the review's family (`withTheRuleTheSearchAnswersWhatItAnswersWithoutIt`, 24 cases,
  4.5 s) green before and after. Every name new or gone is yours to explain.
- The rule stays out of `Rules.all` and out of every default (the owner's decision):
  `theRuleIsInNoDefault` stays green.
- The repairs' limits stay (growth 2, the cost-loss limit, the 100-entry column): the
  review measured that each should be kept.
- No public declaration added, renamed or removed. Change only the presolve's files in
  `Sources/ZTronLPCore/Model/` that hold the rule and what it hands on. Nothing in
  `Sources/ZTronLPBranchAndBound`, `Sources/ZTronLPSimplex`. Another pass may have changed
  `PresolveRules+Activity.swift`, `Propagation.swift` or `RowActivity.swift` tonight: do
  not touch those three; if you must, stop and say why.

## Final message (at most 40 lines)

Your exact model id first; per finding: the cause confirmed with its numbers, the repair
with file and line ranges, red to green by test name, the family's counts before and
after (substitutions made, answers moved, each moved answer with HiGHS's beside it); the
three owed tests; the kit (`S/kits/REP-final`, made with `snap.sh`; `S/kits/REP-1` earlier
if finding 1 is green before the rest); every test red now that was green before; the Lean
file and its theorems if there is new mathematics; what you did not check; decisions taken
alone.
