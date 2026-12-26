# Brief: finishing step SPX-04.9 (tests only): the four tests still red, and the release table

The owner's word, 2026-12-22: "Finish SPX-04.9". You finish a test-only step of a Swift 6
LP/MILP solver package in a scratch copy. The first author stopped at its time limit with
the step's own test green and four regular tests of the branch-and-bound target still red.
**State your exact model id in the first line of your final message.**

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/spx47`,
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg` (debug build warm; it
  is at kit `S/kits/SPX-04.9`).
- **Write only** test files under `PKG/Tests`, and `S/logs`, `S/authors` (scratch in
  `S/authors/scratch9b/`). **No source file changes at all.** Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely). No git command that changes
  anything, no download, no sub-agent, no review, no mutation run, no background job left,
  nothing in `/tmp`. Do not call `lean`, `lake` or `elan`.
- **Read first:** `S/authors/report-spx04.9.md` (the first author's report: sections 4, 5,
  6 and 7 are what you finish) and `S/authors/brief-spx04.9.md` (the step's brief: what the
  conclusion on kept factors is, the names `conclusion: .afterRefactoring` /
  `.onKeptFactors`, the rules for pins).
- The machine is heavily shared (other builds, an iOS Simulator of the owner's; load
  average 500 to 900): one build at a time; a whole run of the branch-and-bound target
  takes 5 to 9 minutes. The session may still hold PKG's build folder with a release run
  when you start (`swift test -c release --filter ZTronLPSimplexTests.HotStartTests`): if a
  build of yours waits for "another instance of SwiftPM", wait; do not stop that process.
- **Clock:** this is a finishing pass. Stop at 40 minutes on the wall whatever is left,
  make the kit if the tree is in a state that stands, and report.

## What to do, in this order

1. **`wideScaleResolvesSayWhatColdSolvesSay`** (`Tests/ZTronLPBranchAndBoundTests/CutTests+Loop.swift`
   and its helper `loopWideCase`). The most important point, because a status is at stake.
   (a) Rebuild the LPs the 13 seeds were chosen on: name `conclusion: .afterRefactoring`
   in EVERY solve inside `loopWideCase` that makes its rows (a parameter of the helper,
   default the engine's default), so that the old LPs come back bit for bit (check: with
   the old conclusion named everywhere the test as it was before the step passes, with
   the counts its comment records). (b) On those old LPs, re-solve and cold-solve under
   BOTH conclusions and compare the statuses: the LP whose re-solve ended "infeasible"
   before: what does the re-solve say on kept factors, and what does a cold solve say?
   **A re-solve whose status differs between the two conclusions, or from the cold solve
   where the test asks that they agree, is a finding: a bare failing test in a suite of
   its own** (`KeptFactorsWideScaleFindingTests`, in the branch-and-bound tests), red,
   with the seed, the two statuses and the numbers in its comment; no repair. (c) Then
   settle the regular test by its own words ("take other seeds"): under the default
   conclusion, look for seeds (the first 200) whose LP gives an infeasible re-solve; with
   such seeds the test passes unchanged in what it asserts; if no seed in 200 gives one
   under the default, do NOT bend the test: the old LPs of (a) are then the test's cases
   (the helper called with `.afterRefactoring` for the rows, the test's re-solves under
   the default), and say exactly what the test still shows.
2. **The two clique records** (`aSearchWithoutCliqueCutsIsWhatItWas`,
   `cliqueCutsCloseTheGapOnK5` in `Tests/ZTronLPBranchAndBoundTests/CliqueCutTests.swift`):
   14 of 16 keys are the record again with `.afterRefactoring` named in the node engine;
   `k5|default` and `k5|all3` are not, because `CutLoop.resolve`
   (`Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, about line 124) builds its own
   `Simplex(.dual, presolve: false)`, which concludes as the default says. Decided:
   **read those records again** (the node engine with `.afterRefactoring`, the cut loop's
   re-solve as it is), measured in two separate runs with the same bits; keep each old
   value in a comment beside the new one with the reason in one sentence. And **one bare
   failing test** in a suite of its own (`CutLoopConclusionFindingTests`): a search with
   cuts whose engine names `.afterRefactoring` is the search of before the steps: the OLD
   record of `k5|default` asserted under that engine; red while the cut loop does not
   take the engine's conclusion; its comment names the line of `CutLoop.resolve` and says
   what a caller cannot do. No repair.
3. **`cutRoundsReportBoundImprovements`**: a round that does not improve now returns a
   bound that differs from the round before in its last bits (−127.00000011075007 after
   −127.00000011075024 on model 7), so the test's own count (5, any change of bits) is not
   the search's (4, by its rule: more than 1e-9). Decided: **the test reads the rounds by
   the search's own rule**: find the constant the search uses for "improved" and READ it
   (no literal 1e-9 in the test if the constant is reachable from the test target; if it
   is not, the literal with a comment naming the constant and its file); the old reading
   stays in a comment with the reason. Add one green test beside it that pins the new
   fact: on the models of the test, a round the search does not count as an improvement
   differs from the round before by less than 1e-12 relative (measure the largest
   difference and assert a bound a factor 10 above it), under both methods.
4. **The author's mutant `<` for `<=`** (the report's section 6, last line; the first
   author's brief names it): write its test if it is a 5-minute thing (seen red against
   the mutant in the TEST's reading, not by editing a source file: a boundary case that
   only `<=` passes); if it needs a source mutant to be seen red, do not make one: say so.
5. **The release table.** The session runs
   `swift test -c release --filter ZTronLPSimplexTests.HotStartTests` in PKG; its output
   is `S/logs/SPX-04.9-release.log` (wait for the line "Test run with"; if the file still
   has no such line when you have done points 1 to 4, run the command yourself once, one
   build at a time, and note its minutes). From it: does
   `theTwoConclusionsGiveTheSameAnswer` pass in release on all 13 netlib instances, both
   methods, with the default options and without presolve and scaling (the table the
   report's section 7 owes: per instance and method, status and objective under both
   conclusions, factorizations under both)? If the test prints no table, add the printing
   to the TEST behind an environment variable or read the numbers by a scratch test in
   `S/authors/scratch9b/` that is not in the kit. A difference of status or of objective
   beyond the suite's 1e-9 in release is a finding (bare red test, no repair).
6. **Runs before the kit:** the whole branch-and-bound target once
   (`cd PKG && swift test --filter ZTronLPBranchAndBoundTests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > S/logs/bb-after-9b.log`),
   names by `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`
   into `S/logs/bb-names-after-9b.txt`, compared with `S/logs/` of the first author's
   after-9 run: gone must be the four names you settled; new only your finding tests;
   say which names are time-limit or determinism tests that the load moves (the first
   author's list). The simplex target only if you touched one of its files.
7. **Kit:** `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/642156962994/scratchpad/spx47 /private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg SPX-04.9b`
   (cumulative against `S/base`; its six source files must be byte for byte those of kit
   `SPX-04.9`: check with `cmp` and say so).
8. **Report:** append to `S/authors/report-spx04.9.md` a section "Finishing pass" (what
   each of points 1 to 5 found, with the numbers; every record read again as old value →
   new value; every finding with its test's name; what you did not check). **Final
   message: at most 35 lines**, model id first, findings first.

**Do not bend a test to pass.** No assertion is weakened beyond what points 2 and 3 decide;
a pin is read again only where this brief says so; anything else that is red and moved
with the default stays red and is listed.
