# Brief: row 21 of the open high findings, second form: the answer that `presolve: .reduce` loses is asked for once more (the first form was refused: it loses two answers that are right today)

Read `/private/tmp/claude-501/s/523035753280/scratchpad/run/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. Hand back the pieces that are
  finished and proven; an unfinished piece is taken out of the kit and described. At most 5
  builds, and one more for the proof run of the rules. Plan them before the first one: the
  pass before this one had no build left for a run that it needed.
- **Every `swift` and `swiftc` command goes between
  `zsh /private/tmp/claude-501/s/523035753280/scratchpad/run/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`, 1.16.1) only after `cd` into
  `S/authors/scratch`. No sub-agents. No downloads; never call `lean`, `lake` or `elan`
  (compile a Lean file you write into `S/lean` yourself, with the full path of the 4.36.0
  binary that the rules name; the session compiles it again; no Mathlib).

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- A safety fix must not refuse a healthy case. This is why the first form was refused, and
  it is the first thing that this pass has to show: **no answer that is right today is
  another one afterwards.**
- Non-standard mathematics is proved in Lean, in exact arithmetic, before it is built.
- HiGHS 1.16.1 is the reference where a choice of the domain is open.

## What is established already: read it, do not do it again

The pass `rep-reduce21` (2026-12-28, 10:46 to 12:44 UTC) worked on this row. Its papers are
in `F = /Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-reduce21/pass`
(`authors/report.md`, 244 lines: read it whole before anything else; `kits/REP-final`,
`kits/REP-next`, `logs`, `lean/OpenEnds.lean`, `authors/scratch` with its scripts
`cmpfam.py`, `bad.py`, `lost.py`, `exact.py`, `reduced-exact.py`, `runner-main.swift`,
`probe.sh`: take what serves you, copied into your own S).

1. **The cause** (its section 1, measured in the package): in mode `.reduceMILP` rule M1
   moves the end of a continuous column out by what the RUN rounded, not by what the
   numbers of its row leave open (`known`, which it computes and only notes). The run and
   the engine then work with an end inside the one that the model has: 94423 (upper end of
   x3 from row 2: 0.3749974568684896 for 0.375, known to 5.1e-5), 78427 (x3 from row 4:
   2.249995867411296 for 2.25; P6 then takes x6 and row 4 away on the strength of it), the
   83 siblings of 5911 that end "feasible" without a proof. The primal engine's
   "infeasible" on 94423 is right for the box that it gets: no second finding there.
2. **The first form** (kit `REP-final`: M1 writes such an end moved out by all that it is
   open by, the engine gets the nearer of two ends) turns the three findings green and
   leaves the default search number for number, **and was refused by the session**,
   because on 122,400 seeds that nobody had run (122,400 to 244,799) it loses two answers
   (its section 11):
   - seed 216511, high: "optimal" -3.8815231323 where the optimum is -3.8758010864 and the
     search behind `.reduce` has it today. The end moved out is paid for at the cost -1.5
     of its column.
   - seed 231139: "feasible" 299999995.339 where the search has "optimal" 299999994.875
     today. `REP-next` repairs this one and not the other.
   - seed 68983 moves by 1.24e-6 where 1.14e-6 is allowed.
3. **Why no rule of the presolve can decide it** (the end of its section 11): in 94423 an
   end of a column with the cost -1.5 has to go out by 6.4e-6 for the model to have a point
   at all; in 216511 an end of a column with the cost -1.5 must not go out by 9.5e-4,
   because the optimum stands on it. A second candidate that weighs the cost spoiled ten
   other reduced problems. Do not look for a third limit.
4. Candidates of its section 3 that are refuted: both ends out by four units, both by half
   units, every end moved.

## The form to build

**The first search stays as it is today, bit for bit.** What the presolve writes and hands
on in mode `.reduceMILP` does not change, so every model that the search behind `.reduce`
answers today has the same answer. What changes is what happens where that search has no
answer that it proved:

1. **The presolve says whether it handed on, or acted on, an end that is known less well
   than the limit.** The measure is there (`PlainEnd.known` in `PresolveWorkspace.swift`,
   `PresolveRules+EndDoubt.swift`; the first pass's `coarseEnd` of 1e-9 over the largest
   entry of the column is a candidate for the limit, and its `+EndDoubt` file can be taken
   where it measures better). "Acted on" matters: in 78427 a later rule removes a row and a
   column on the strength of such an end, and nothing in the reduced problem says so any
   more. The note is one stored fact in the presolve's result; it changes no number.
2. **The search behind `.reduce` runs once more, as with `.boundsOnly`, in what is left of
   the time, where its first run ends without a proved answer and that note is set.**
   `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` does this already in four cases
   (read the comment of `case reduce` near line 50 and the places near lines 557 to 580,
   678, 864 and 1238): add this case in the way of those. "Without a proved answer" is:
   "infeasible", "infeasible or unbounded", and "feasible" where no limit of the caller
   ended the run (the 83 siblings of 5911: the gap that is asked is not reached and the
   tree is exhausted or the bound is past the point). A run that a limit of the caller
   ended (time, nodes) is never run again. The second run is under the caller's limits,
   with what is left of them.
3. **What is taken:** the second run's answer, as the search with `.boundsOnly` gives it,
   where it has one; a point of the first run that the problem as given admits is never
   lost to a second run that has none or a worse one. State the rule for each pair of
   outcomes in your report and hold each line of it with a test.
4. The second run is the default search's presolve on purpose: its answer is then the one
   that every test of the families compares with. A second run with the ends moved out
   (the first form's code as a second reduction) is NOT wanted, unless you show on both
   samples that it loses nothing and say so first in your report.

If, with the report read and the code in front of you, you find that this form cannot
repair one of the three findings, say so first in your report with numbers, repair the
others, and leave that one.

## The findings (do not edit their tests)

Suite `ReducedEndsFindingTests` in `Tests/ZTronLPOptimizerTests/ReducedEndsTests.swift`,
all three red today:

1. `thePrimalNodesFindThePointBehindLargeSidesToo` (high): seed 94423, `presolve:
   .reduce`, primal nodes: "infeasible".
2. `theReducedSearchFindsThePointOfSeed78427` (high): "infeasible"; the default search has
   233099979.125.
3. `behindLargeSidesNoAnswerIsLost`: 400 siblings, dual nodes; 2 "infeasible" (high) and
   83 "feasible" without a proof (the test asks "optimal" of all 400).

## What must not move, and what has to be counted

Two samples of the family of `ReviewMPR03GroupTests`: seeds 0 to 122,399 and 122,400 to
244,799. The first pass's `logs/fam-before.log` is the untouched build's run of the first
sample (PKG is the same state as its base: the session checked the lane against the
checkout before it started you); the second sample was never run on the untouched sources
through the search: **run it on your first build, before any source is changed.**

- **Behind `presolve: .reduce`, dual and primal nodes, both samples: a model whose first
  run ends "optimal" today has the same status and the same objective bit for bit. Zero
  moved.** Show the count. Seeds 216511, 231139, 68983, 5347, 69688, 58531, 45679 are named
  in your report with their answers before and after.
- Every model whose answer does change is listed (or, past 100, counted by kind with the
  list in a log): before, after, the default search's answer. An answer after that is not
  the default search's within the allowance of the family's test is a finding against the
  repair. The twelve models of the first report's section 6 that are "infeasible" behind
  `.reduce` where the default search has an answer are in this list or you say why not.
- **The default search** (dual, primal, Automatic) on the first sample: number for number
  as before. It should be untouched by construction: say which lines make it so.
- **What the repair costs.** How many models of each sample take the second run, of which
  kind (truly without a point, lost, without a proof), and the time of the family behind
  `.reduce` before and after in the same hour, with the load. A model that has no point and
  is searched twice is the price: count them. More than 5 % slower on a family is said
  first in the report. The note must not be set where no end is known less well than the
  limit: count the models with the note set.
- Before and after, each in its own hold, the filter
  `'ReducedEnds|PlainEnds|ReviewMPR03|ReviewMPR04|PresolveMILP|HandedOnEnds|KnownEnds|OpenEnds|ReviewUNB01'`.
  No pinned fingerprint of a reduced problem may move: the presolve changes no number.
- Change only `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` (and a file beside it
  for new code) and files in `Sources/ZTronLPCore/Model/`; say first in your report if
  another file was needed. No `public` declaration added, renamed or removed: what the
  search reads from the presolve is `package` or internal, as the declarations beside it
  are. The comment of `case reduce` gets its sentence.

## Tests that the kit carries

- New tests of your own for each line of "What is taken" and for each condition of the
  second run (the note not set: no second run; a caller's limit: no second run; a first
  run that is "optimal": no second run and the same answer).
- From `F/kits/REP-next/Tests/ZTronLPOptimizerTests/OpenEndsLossesFindingTests.swift`:
  `aDoubletonEquationKeepsWhatTheRunRoundedInAnEnd` (231139) and
  `anEndThatIsMovedOutIsNotPaidForAtTheCostOfItsColumn` (216511), as tests that hold what
  is right today (they need `OpenEndsTests.check` and `Support` of
  `F/kits/REP-final/Tests/ZTronLPOptimizerTests/OpenEndsTests.swift`: take what they need
  into a file of your own, under names that say what they hold now). Both green before and
  after.
- From that `OpenEndsTests.swift`: the tests on answers that still say something under
  this form (69688, 58531 and its siblings, 5347, 68983 at its answer of today), and **the
  by-catch `theDefaultSearchFindsTheOnePointThroughPrimalNodes` as a bare failing test in a
  file of its own** (`…FindingTests.swift`): the default search with primal nodes calls two
  small models infeasible (seeds 56 and 134 of `OpenEnds.behindAForcingRow`); it is a
  finding of its own, high, and not this pass's to repair. Its family comes with it.
- `Tests/ZTronLPCoreTests/ReducedEndsPartsTests.swift` stays as it is in PKG (the first
  form changed its last expectation; this form does not).

## Guards and mutants

Every condition that the rightness rests on gets a one-line mutant on the real file, each
in its own folder `S/authors/mutants/<name>/` with the changed file at its path in the
package, the names that have to go red in `S/authors/mutants/prove-names.zsh` (the form of
`F/authors/mutants/prove-names.zsh`), and `fix-out` (the fix taken out, the kit's tests
left in). The session builds each folder by itself: keep them to what is needed, at most
eight and `fix-out`, and see each one red yourself (a switch at its place in the real
file, as the first pass did, is allowed for that; no switch is left in the kit). At least:
the note never set; the note always set (a count pins it); a second run after a caller's
limit; a second run after "optimal"; the first run's point lost to a second run without
one; the second run not as with `.boundsOnly`.

## Lean

The second run is not mathematics. The note is: "an end that is known to within the limit
leaves out no point of the model by more than the limit in any row" is what makes it safe
NOT to run again. Look in `R/verification/lean/KnownEnds.lean` and in
`F/lean/OpenEnds.lean` (13 theorems; the session compiled it at 12:48 UTC without a
warning or an error) and cite the theorem that covers the limit you choose, by its real
name; if none does, prove the claim in `S/lean/<Name>.lean` before the code that rests on
it. `OpenEnds.lean` goes into `S/lean` only with the theorems that this form uses, and its
header says what of it the code no longer uses.

## Final message (at most 45 lines)

Your exact model id first; then the kit (`S/kits/REP-final`, made with `snap.sh`); then
every test that was green before and is red now, with the logs that show it, or "none";
then the count that this form stands on: models "optimal" behind `.reduce` before, and how
many of them have another status or objective after (it has to be 0), for both samples and
both node engines; per finding: red to green by test name; the list or the counts of the
answers that changed; what the second run costs; the repair with file and line ranges;
PROOF as the rules ask; the Lean file and what the compiler said; what you did not check;
decisions taken alone.
