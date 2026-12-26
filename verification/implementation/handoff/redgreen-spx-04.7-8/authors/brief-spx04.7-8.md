# Brief: close step SPX-04.7 and build step SPX-04.8 (the simplex concludes on kept factors, HiGHS's way: the dual loop, then the primal loop)

You take over two steps of a Swift 6 LP/MILP solver package from an author whose run was
paused two days ago. Both steps are "Fable 5.2 · xhigh" in the specification. Step 7 is
built and saved but not closed; step 8 is not begun.

## Read first (the repository `/Users/admin/Documents/ZTronLPOptimizer` is read only)

`HH` = `/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/heu-run-2026-12-20`.

1. `HH/kit/notes-SPX-04.7-open.md`: the hand-back of the author before you: what step 7
   does in the dual loop, its tests, the decision it left ("one line of step 5's test and
   one sentence of row 7 cannot hold under the new default"), what is owed.
2. `HH/HANDOFF.md`, the paragraph "THIRD PAUSE" and its list "What to do first", item 1:
   the owner's decision of 2026-12-20 ("HiGHS as default": the engine concludes on kept
   factors after a check of their solve error; a switch with HiGHS's way as the default
   and the old way selectable bit for bit) and what was decided about line 861.
3. `SPECIFICATION-v0.2.md`: the rows SPX-04.6 to SPX-04.9 under "##### SPX-04" (rows 7
   and 8 with their amendments of 2026-12-20), design §6.3 (the residual rule), and
   §13.17 item 55 (g) to (j).
4. `HH/kit/notes-SPX-04.6.md`, `HH/kit/brief-SPX-04.6.md`, `HH/kit/brief-SPX-04.md`,
   `HH/kit/COMMON.md`: the lane's rules and what step 6 (`factorSolveError`) left.
5. HiGHS's source for the rule you mirror:
   `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS` (search
   `no_unnecessary_rebuild_refactor`, `rebuild_refactor_solution_error_tolerance`): the
   owner's rule is that HiGHS is the reference where a numerical choice is open.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/spx47`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg`: the repository's
  `Sources` and `Tests` as of now, **with the saved files of `HH/steps/SPX-04.7-open`
  already copied over them** (`Simplex.swift`, `SimplexEngine.swift`,
  `SimplexEngine+Dual.swift`, `SimplexEngine+Driver.swift`, `SimplexEngine+Primal.swift`,
  `HotStartTests+KeptFactors.swift`, `HotStartFindingTests.swift`; and
  `Sources/ZTronLPSimplex/Constants.swift` merged by hand: the repository's file, which
  has since gained five constants of another group, plus this step's
  `rebuildSolveErrorTolerance`). The repository has also gained `PenaltyCrash.swift` and
  `PenaltyCrashTests.swift` in the Simplex target (another group; leave them alone).
  First thing: `cd PKG && swift build --build-tests 2>&1 | tail -3` (log
  `S/logs/build-first.log`): it must compile; if it does not, the merge is at fault: say
  what, repair only that, and note it. `S/base` is the repository's state without the
  step: `snap.sh` compares with it; do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes in `S/authors/scratch/`). Never write into the repository. No
  git command that changes anything. No downloads. Do not call `lean`, `lake` or `elan`.
  Other agents build other copies of the package at the same time: a build can be slow;
  note it, it does not count against a step's clock.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read, plan and run the long suites outside the
  clock). If a step is not green at 8 minutes: stop, make no kit for it, report. Note
  the clock.
- **Test first, seen red, then green**; keep the outputs (`S/logs/SPX-04.k-red.log`,
  `-green.log`). Do not bend a test to pass; do not edit a test of another group.
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file
  of `verification/lean/` is not built on** (`ResidualCorrection.lean`,
  `ResidualRefinementGuard.lean`, `ResidualRefinementLoop.lean`, `DualPhaseOne.lean`
  are the simplex files there). Mirroring a HiGHS rule is a design choice, not a claim:
  say where you read it.

## What to do

**Before step 7 (outside the clock):** with the saved step in place run
`swift test --filter ZTronLPSimplexTests.HotStartTests` (log `S/logs/SPX-04.7-first.log`):
the notes expect 44 tests and one issue, line 861 of `HotStartTests.swift`
(`aPlungeOfDepth10RefactorsNothingAtNodeStarts`, `.dual`, depth 7: 1 > 1). If you see
anything else, stop and report it: the repository may have moved under the step.

**Step 7, closing it:**
1. Restate line 861 as the hand-off decided: the cold child builds at least as many
   factorizations as the hot one, and more where the hot one built none (`>=`, and `>`
   where `child.outcome.refactorizations == 0`). This is step 5's test in
   `Tests/ZTronLPSimplexTests/HotStartTests.swift`: the one edit of a test of the group
   that the hand-off orders; say the line before and after.
2. The four mutants owed (row 7 and the notes name the tests that need one:
   `aSolveErrorAboveTheToleranceRefactors` "needs its mutant"; `afterRefactoringIsTheEngineBeforeTheStep`,
   `theDefaultConclusionIsOnKeptFactors` were green at once): one at a time, in the
   source, each run against `--filter ZTronLPSimplexTests.HotStartTests`, each put back
   byte for byte (`cmp` with a copy in `S/authors/scratch/`): (a) `keepsFactorsToConclude()`
   ignores the solve error (always true under `.onKeptFactors`); (b) the comparison
   turned round or made `<` so that a tolerance equal to the error refactors;
   (c) `.afterRefactoring` takes the kept-factors path; (d) the recomputation on kept
   factors skips `checkResidual()`. For each: which tests fail (the names). A mutant
   that no test kills is a finding: one bare failing test for it in
   `Tests/ZTronLPSimplexTests/KeptFactorsFindingTests.swift` (suite
   `KeptFactorsFindingTests`) if you can write one that fails on the code as it is for
   a true reason; otherwise name the surviving mutant in the report.
3. `swift test --filter ZTronLPSimplexTests` whole (log `S/logs/simplex-after-7.log`) and
   the failing names with `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`
   into `S/logs/simplex-names-after-7.txt`. The names that fail on purpose before the
   step are in `HH/HANDOFF.md` ("In the checkout, failing on purpose": 6 in 4 hot-start
   suites, …): a name that is new is either a defect of the step (repair it inside the
   step if it is small and clear, else report) or an expectation that pinned the old
   conclusion (name it, say what it pinned, do not edit it: the session decides).
   For the base's own list, run the same filter once in a pristine copy if you need it:
   `S/base` has no build, so instead compare with `HH`'s list and say what you could not
   compare.
4. Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your
   files (rule D14: tuning constants only in `Constants.swift`).
5. `zsh S/snap.sh SPX-04.7`.

**Step 8 (row SPX-04.8), the same in the primal loop:** its ends "optimal" and
"unbounded" and the end of its phase 1; the residual rule of §6.3 holds for a conclusion
on kept factors as it holds today for one on updated iterates. Tests first, seen red:
the three tests of step 7 with `.primal` (`aPrimalChildThatPivotsConcludesOnKeptFactors`
and the primal halves of `afterRefactoringIsTheEngineBeforeTheStep` (the primal records
are already in `HotStartTests+KeptFactors.swift`, taken before step 7: they must hold
bit for bit under `.afterRefactoring`) and of `aSolveErrorAboveTheToleranceRefactors`).
Read how HiGHS's primal does it and say where. Then the same four mutants on the primal
loop, the whole `ZTronLPSimplexTests` again (`S/logs/simplex-after-8.log`, names), lint,
`zsh S/snap.sh SPX-04.8`.

**After step 8 (outside the clock), for the next agent and the reviewer:** run
`swift test --filter ZTronLPBranchAndBoundTests` once (log `S/logs/bb-after-8.log`, names
into `S/logs/bb-names-after-8.txt`; it takes minutes) and say which names are not in the
hand-off's list of tests failing on purpose and not in
`/private/tmp/claude-501/s/642156962994/scratchpad/unb01/logs/bb-names-after-5b.txt` (the
branch-and-bound target's failing names two hours ago, before your steps): those moved
with the new default. Do not edit them; list each with what it pins.

## Hand back

`S/authors/report-spx04.7-8.md` (append after each kit), and a final message of at most
45 lines: what you found on the first run; line 861 before and after; per step the
clock, the tests red then green, what was built (the public and internal declarations
word for word if they changed from the notes); the eight mutants with the tests that
kill each; the names that moved in the Simplex and the branch-and-bound targets, each
with what it pins; open choices; what you did not check. No sub-agent, no review, no
background job left.
