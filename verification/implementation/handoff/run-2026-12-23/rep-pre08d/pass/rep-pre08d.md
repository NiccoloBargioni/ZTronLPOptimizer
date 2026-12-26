# Brief: a slack of the size of rounding that rule P3 gives up and another row multiplies (what the third pass over PRE-08's finding 1 left; high by the letter, narrow; the default LP presolve)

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
- **Every `swift` and every `swiftc` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; a whole test target only where this brief names it). HiGHS
  (`/opt/homebrew/bin/highs`, 1.16.1) only after `cd` into `S/authors/scratch`. No
  sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles a
  Lean file you write into `S/lean`; no Mathlib).

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- A safety fix must not refuse a healthy case; weaken by the measured error
  (2026-12-03). **This is what decided the pass before you:** a rule that left every row
  with a slack to the engine made 9 of 1,995 healthy planted linear programs lose their
  optimum (the engine fails on them), and was taken out of the checkout within the hour.
  Rule P3 therefore still takes a row whose slack is within the rounding of its own
  numbers. Your repair may not give that back: **all 1,995 planted models keep their
  status** (the list is
  `R/verification/implementation/handoff/run-2026-12-23/rep-pre08/planted-statuses-before-the-kit.txt`;
  the diagnostic that prints it is `ZZDiagPlanted.swift.txt` beside it: copy it into
  `PKG/Tests/ZTronLPSimplexTests/` for a run and take it out again).
- HiGHS is the reference for a numerical pick (2026-12-14): on the model of the finding
  HiGHS 1.16.1 with presolve answers −21.3; the numbers as typed have −20, the doubles as
  stored −18.54, the package 0.

## The finding

`ZTronLPCoreTests` `PresolveReviewFindingTests/aSlackOfTheSizeOfRoundingIsNotGivenUpWhereAnotherRowMultipliesIt`
(bare, red; do not edit it): `min −v` over `0.1·x + y ≤ 100.00000000000004`, `v ≤ 5e14·y`,
x in [1000, 2000], y in [0, 1], v in [0, 100]. The first row has a slack of 3.7e-14 in
doubles (2.6 units in the last place of its terms) with x at 1000; rule P3 takes the row
as forcing and fixes y at 0; the second row then holds v at 0. The presolve answers
`.solved` with the objective 0, and so does `Simplex()`.

Read: the third pass's report
(`R/verification/implementation/handoff/run-2026-12-23/rep-pre08/REPORT-third-pass.md`), the
header of `Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift` ("A slack that the
data state"), `takesItsColumns`, `openDistance`, `nothingElseLoses`, `forcingSlack` there,
`verification/lean/ForcingSlack.lean` and `ForcingSlack2.lean` (R6 is this finding),
§13.17 item 98 of `R/SPECIFICATION-v0.2.md`.

## The way to try first (the proposal of the pass before you; measure before you build)

What the answer lost is the dual of the row times its slack: 18.54 here. Over the 4,314
forcing rows of the 1,986 planted problems that solve, that product is at most 1.7e-12 of
the objective (the pass's measurement: repeat it, it is the number your threshold stands
on). So:

1. **Where an answer stands on a row that P3 took with a slack, and the dual of that row
   times its slack is more than the answer may be wrong by, the answer is not given:
   the problem is solved again with that rule switched off** (or with that row left
   alone, if that is as cheap). "May be wrong by" is to be measured and reasoned, not
   picked: the gap tolerance of the caller where there is one, the rule by which an
   answer holds on the problem as given (`Simplex.holdsByTheCheck`: `checkTolerance`
   times max(1, |objective|)), or the 1e-10 of a known objective that `nothingElseLoses`
   already allows the cost. Say which and why; a healthy model must be far below it and
   the finding far above.
2. There are two places, and the finding's own test reaches only the first:
   - `Presolve.run` answers `.solved` by itself. The pass before you already checks an
     "infeasible" that follows a row taken with slack by a run without the rule
     (`handsOnComputedEnds`, `Presolve.verdict`, mode `.full`). A `.solved` whose duals
     give such a product is the same case. (The duals of a `.solved` run come from its
     own postsolve.)
   - The presolve answers `.reduced`, an engine solves the reduced problem, and the
     postsolve hands the answer on (`Simplex.certifiedAfterPostsolve` in
     `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift`, and the interior point's in
     `Sources/ZTronLPInteriorPoint/InteriorPoint+CertifiedPostsolve.swift`). That answer is
     measured there by its feasibilities and, in some branches, by the floor its duals
     prove (`holdsByTheCheck`); find out which branch lets a product of 18.54 pass, with a
     model of your own: the finding's model with one more column or row that keeps the
     presolve from solving it alone. **Write that test first, bare and red** (a second
     finding test, at the level of `Simplex()` and of `InteriorPoint()`).
3. The record says what happened (a warning, as the other second solves have one) and
   the defense is counted (`DefenseLog`), so that a sweep can tell how often it runs.

Do not change what P3 takes (`takesItsColumns` and what it calls): that is the rule the
planted models need. If the measure of step 1 cannot be had without changing it, hand
back with the measurements and no kit.

## What must not move

- Before and after, each in its own hold, names listed with
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/names.sh <log>`: the WHOLE
  Core target (`--filter 'ZTronLPCoreTests\.'`), the WHOLE simplex target
  (`--filter 'ZTronLPSimplexTests\.'`, with `WithinTheCheckTests/theWidePlantedModelsKeepTheirOptima`
  and `CarriedMissTests/whatHoldsByTheCheckersRuleIsAnOptimalPair` green before and after)
  and the whole interior-point target (`--filter 'ZTronLPInteriorPointTests\.'`).
- The planted family: all 1,995 statuses as in the list above, and how many of them ask
  for a second solve after your change (the count before is in the pass's logs:
  `S/../rep-pre08/logs/p3-planted-after.txt` has the statuses; count the warnings
  yourself): a healthy model that is solved twice where it was solved once is a cost to
  report, per model.
- The corpus: `--filter 'NetlibCorpusTests'` of `ZTronLPIntegrationTests` before and after,
  and the time of the netlib presolve.
- The chains of the pass before you (`ForcingRowSlackTests`, `ForcingRowSlackSolveTests`):
  green before, green after.

## The proof the session will ask for (rules, last section)

The finding's test and your second one red on `S/base` and green on your kit; the fix
taken out and red again; the lists above name by name; a seeded test that stays: a family
of the finding's kind (the slack between 1 and 4 units in the last place, the multiplier
from 1e10 to 1e16, one row behind it and a chain of two) on which no answer is worse than
the optimum of the doubles as stored by more than your threshold, with the count before
your repair in its comment; and the planted family's count of second solves pinned.

Files you may change: `Sources/ZTronLPCore/Model/Presolve.swift`, the postsolve part of
`PresolveRules+ForcingRows.swift` (below "MARK: - Postsolve"), `Sources/ZTronLPSimplex/Simplex.swift`,
`Simplex+UnscaledCheck.swift`, `Sources/ZTronLPInteriorPoint/InteriorPoint+CertifiedPostsolve.swift`,
the constants files of those targets, and test files (new ones of your own; existing ones
only as the rules allow). Not `SimplexEngine+Driver.swift` (another repair works there).

Your final message: at most 45 lines, in the form the rules give.

## Added 2026-12-25 (part of this brief)

- The list `planted-statuses-before-the-kit.txt` was taken on 2026-12-24, before the kits
  of §13.17 items 99 to 106 went into the repository. Take the list again on `S/base`
  with the diagnostic before you change anything, compare it with the old list line by
  line and report every difference (the session expects none: the measurement of item
  106 found all 1,995 at the status they had). Your "all 1,995 planted models keep their
  status" is against the list you took on `S/base`.
- Since 06:10 UTC on 2026-12-25 rule P8 of the default presolve leaves a near multiple of
  a column to the engine (`Presolve.Options.nearDuplicateColumns == .left`, item 106). On
  the planted family that is 222 firings of P8 fewer and 235 columns more for the engine;
  `ForcingRowSlackSolveTests/everyForcingRowOfThePlantedFamilyIsTakenAndCostsNothing`
  counts 4,332 rows taken by default since then (4,331 behind `.acceptedInsideRange`).
- The machine is shared with other projects' test runs (load averages of 20 to 42 on 8
  processors were read on 2026-12-25). A red name in a whole-target run that is in no
  file you touched is asked alone before you judge it; say the load average beside your
  timings. The message that starts you lists the names that are known to flip.
