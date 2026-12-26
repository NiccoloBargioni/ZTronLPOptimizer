# Review of step SPX-01.5 (heap in the long step, unordered Harris scan, the sort gone)

Reviewer: claude-opus-5-6. 2026-12-22. Tree: `step5/tree`, debug build.

## Findings

**None: critical 0, high 0, medium 0, low 0.** The step chooses what the sorted routine chose.
The suite `ReviewSPX01Step5FindingTests` is empty on purpose.

One note, not a defect of the code: three mutants of `chooseDualEntering` pass the group's own
tests (below, 3, 10 and 11). Each changes only an equality or a case without numbers. The
confirmation suite closes all three, so no further test is needed if it is kept.

## What was found sound (points a to e of the brief)

- (a) to (e), RAN: `theChoiceIsTheSortedRoutinesOn24000SetsWithExactTies`, against the routine
  of kit SPX-01.4 transcribed into the test. **0 of 24,000 differ** in the entering column, the
  flipped columns in order, the gap bit for bit, and the breakpoints left in the buffer (the
  one that failed the flip condition is among them, and they still form a heap). What the sets
  held: 14,834 with flips (longest 31), 3,410 budgets that end exactly on a breakpoint, 6,363
  with exact Harris ties, 369 chosen on the Harris bound to the last bit, 11,110 whose first
  entry is negative, 3,228 that flip all but one; a quarter under Bland's rule; ratios 0, -0
  and one ulp apart.
- The routine does not return the step length. It follows from the entering column (d_q over
  the entry, `updateDuals`), so it was compared through whole runs, not by itself.
- RAN: `ratiosThatAreNotNumbersGiveTheSortedChoice`, 2,000 sets with NaN and infinite ratios,
  1,000 of them all NaN (the fallback): 0 differ.
- RAN: `aBudgetThatEndsOnABreakpointDoesNotPassIt`, three cases by hand.
- RAN: 300 seeded degenerate LPs, 5,499 pivots, all optimal. The routine of kit 4 put into the
  loop against the step's: **hash, iterations, status and objective bits equal on 300 of 300**.
  The fold of the hashes read with kit 4's routine (0x9ddbca9bb0d1a265) is the literal of
  `threeHundredDegenerateRunsMakeThePivotsOfTheSortedLoop`. The runs do take long steps
  (`theDegenerateRunsTakeLongSteps`: 205 of 350 sampled ratio tests flip, 98 flip several).
- Read: the rest of `runDual` is untouched by the step; `gap` is not read after the choice;
  `candidateBuffer` is read by no other file; no sort is left in `SimplexEngine+Dual.swift`.
  The sentences of the new comments agree with the code.
- Read, the author's name lists: Simplex after step 5 is the list of before, 48 names. Branch
  and bound against after step 1: the four new names the report gives, and one gone.
  Optimizer: one new name, `anOptimalPointStaysInsideLargeIntegerBounds`. Its model has no
  row, so `runDual` ends before a ratio test and step 5's code is not reached (read, not run).

- RAN: `DualLoopTests` on the restored tree: all 13 tests green, the pin's 26 literals among them
  (`step5/mutants/dualloop-pristine.log`).

## Mutants (one build with a switch; run on `DualLoopTests` and on the review's suite)

| # | mutant in `chooseDualEntering` | author's set test | netlib pin | review's suite |
|---|---|---|---|---|
| 1 | the candidate that fails the flip condition is popped (point b) | red | red | red |
| 2 | the same at a free or one-sided column | red | red | red |
| 3 | flip condition `<` for `<=` | **green** | **green** | red |
| 4 | stops with two candidates left (point c) | red | red | red |
| 6 | reduction without the absolute value | green | red | red |
| 7 | Harris bound without the absolute value | green | red | red |
| 8 | Harris magnitude without the absolute value | green | red | red |
| 9 | no tie rule in the unordered scan (point e) | red | red | red |
| 10 | second pass `<` for `<=` the bound | **green** | **green** | red |
| 11 | fallback takes the last entry, not the first | **green** | **green** | red |
| 12 | flips listed in reverse (point d) | red | green | red |
| 14 | Harris bound without the tolerance | red | red | red |
| 15 | Bland's rule takes the first scanned | red | green | red |

- The brief's question, would the author's red test be green with (b) broken: **no**, it is red
  under 1 and 2.
- 6, 7 and 8 pass the author's set test because every entry in it is positive; the pin catches
  them. 3 and 10 pass because its budgets are random and no ratio lies on the Harris bound; 11
  because it has no NaN ratio.
- Mutant 6 makes runs cycle to the 50,000-iteration limit. I ended that test process by hand
  after about four minutes; the reds in its row were in the log before that. The 300 LPs had
  not reported by then.

## The state after step 7

RAN: the kit of SPX-01.7 laid over the tree, the review file compiled unchanged and all five
tests passed; the 300 lines (hash, iterations, status, objective bits) equal those of step 5.
Every name the file uses exists there. The kit was taken out again.

## Not checked

- No release build; no timing of the heap against the sort.
- No whole test target was run: the name lists were read, not reproduced. The author's red run
  (1,208 of 2,000) was not repeated.
- The 300 LPs use the dense LU, the perturbation `.onStall` and one thread. Searches, the
  sparse factorization and the parallel pivot row were not compared before and after.
- Steps 1 to 4 were taken as given; `breakpointPrecedes` and the heap were tested only through
  this step.

## The tree

The sources are restored: `cmp` against `step5/scratch` and against kit SPX-01.5, no difference.
Files laid over from kit 7 are back to the base. Left in `step5/mutants/`: the mutant source,
its script and the logs. The last run of the suite is `step5/review.log`.
