# Brief: code review of steps SPX-04.6 to SPX-04.9 (the simplex's conclusion on kept factors)

You are the reviewer the specification names (row SPX-04.9: "Opus 5.5 · high, steps 6 to
9"). **State your exact model id in the first line of your final message.** You change no
file of the owner's checkout (`/Users/admin/Documents/ZTronLPOptimizer`: do not read from
it either, it moves on), start no sub-agent, run no `git` command that writes, leave no
background job, write nothing in `/tmp`, download nothing, and do not call `lean`, `lake`
or `elan`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/spx47/review`.

- `REVIEW/tree/`: a frozen copy of the package with steps 6 to 9 (kit `SPX-04.9b`), cloned
  from a warm debug build: your first build re-links (the machine is heavily shared with
  other builds and an iOS Simulator of the owner's: a build can take 10 minutes; one
  build at a time; never run a whole test target of the branch-and-bound tests, 7 to 9
  minutes: filter). Read and build only here. To run a mutant you may edit a file under
  `REVIEW/tree/Sources` and must put it back byte for byte (originals of the six source
  files in `REVIEW/scratch/`, `cmp` at the end; say so in the report).
- `REVIEW/sources7to8.diff`: **the whole source change of steps 7 and 8: 124 added lines in
  six files of `Sources/ZTronLPSimplex`.** `REVIEW/steps7to9.diff`: sources and tests.
  `REVIEW/kits/`: the files as steps 7, 8 (`SPX-04.8-findings` is step 8 with the author's
  red finding tests) and 9 (`SPX-04.9b`) left them. Step 6 (`factorSolveError`) is already
  in the tree's base: read it in `Sources/ZTronLPSimplex/SimplexEngine*.swift`.
- `REVIEW/rows-spx04.md`: the rows SPX-04.1 to 04.9. The design is §5.11 of
  `REVIEW/tree/SPECIFICATION-v0.2.md` and its §13.17 item 55 ((i): the owner's word "HiGHS
  as default"; (j): the measured factorizations per node LP).
- `REVIEW/authors/`: `brief-spx04.7-8.md`, `report-spx04.7-8.md` (the author of steps 7
  and 8: its findings), `brief-spx04.9.md`, `brief-spx04.9b.md`, `report-spx04.9.md` (step
  9 and its finishing pass: what moved with the default, every record read again, two new
  red tests).
- HiGHS: the source is at `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS`
  (`highs/simplex/HEkk.cpp`: `factorSolveError`, `rebuildRefactor`,
  `no_unnecessary_rebuild_refactor`, `rebuild_refactor_solution_error_tolerance`), the
  binary is `/opt/homebrew/bin/highs` (1.16.1): **the owner's reference for a domain
  pick: "we make the same pick"**. You may run it on an LP you write as an MPS or LP file
  under `REVIEW/scratch/` (the package can write MPS: find the writer in
  `Sources/ZTronLPCore/IO`).

## What the steps built

A public enumeration on `Simplex` with `.onKeptFactors` (the DEFAULT since step 7; HiGHS's
`no_unnecessary_rebuild_refactor` = true) and `.afterRefactoring` (the engine before the
steps, promised bit for bit): when a loop is about to conclude (optimal, infeasible,
unbounded, the end of a phase 1) on factors that carry updates, it measures
`factorSolveError()` and, if that is at most `rebuildSolveErrorTolerance` = 1e-8, concludes
without building a fresh factorization. Step 7: the dual loop; step 8: the primal loop;
step 9: tests of the two against each other and the list of what moved. The owner knows
the first finding below and said "Apply as built": the kits go into the checkout after
your review, findings stay failing tests for a later sweep. **Your review decides what the
owner is told before that.**

## Judge first, in this order

1. **The new high finding of step 9's finishing pass** (red:
   `KeptFactorsWideScaleFindingTests.thePrimalMethodGivesOneOptimumUnderBothConclusionsOnALPOfWideScale`):
   on an LP of wide scale laid around seed 12's optimum, the PRIMAL method says "optimal"
   under both conclusions: −7.113652576525518 in 56 iterations after refactoring, and
   −6.867995126408941 in 50,019 iterations ("the cap is 50,000") on kept factors; the
   point of the lower value misses a bound by 1.1e-10 and a row by 2.4e-7 (1.2e-10 of its
   terms). The DUAL method gives −6.868 at the cap under BOTH conclusions ("older than
   these steps"). Settle, with numbers:
   (a) the true optimum: write the LP to a file and run HiGHS (primal and dual simplex,
   presolve off and on, and its IPM if it helps): what does it return, and how feasible
   is each of the two points by HiGHS's own measure and by the package's
   (`unscaledViolation`, the relative rule)? Is −7.1137 a point of the LP to the default
   tolerance, or does it pass only the relative rule on rows of terms 2e3?
   (b) what the engine does on kept factors for 50,019 iterations: is it cycling or
   stalling (degenerate pivots; a bound flip loop; the conclusion refused over and over
   because the solve error is above 1e-8, so it never refactors AND never concludes?);
   how can a run report "optimal" at an iteration count ABOVE the cap: which line makes
   the status, and should it be "iteration limit"? Is the answer at the cap a vertex?
   (c) the dual method under both conclusions: the same wrong value at the cap? Then
   there is an OLDER defect in the default method: one bare failing test for it, named
   for what a user sees (a status "optimal" with an objective X % from the optimum on an
   LP that HiGHS solves in N iterations), with the LP's seed and numbers in its comment.
   (d) what HiGHS does in the same place (`HEkk.cpp`, the primal's rebuild: when does it
   refactor regardless: `rebuild_reason`, the update limit, the synthetic clock, "bad
   basis change", backtracking): is there a guard HiGHS has around
   `no_unnecessary_rebuild_refactor` that steps 7 and 8 did not take over? Name the lines
   in both codes. This is the owner's question in one sentence: "did we make the same
   pick as HiGHS, or only half of it?"
   Grade it: a default that returns a wrong optimum as "optimal" is critical if the
   point is not within tolerance of the LP's optimum and the LP is one a user could
   write; say how special the LP is (the wide-scale helper of the cut loop's tests:
   scales of 1e±k).
2. **The first finding** (red in `KeptFactorsFindingTests`): the dual method answers
   "infeasible" on `0.7·z ≥ 7e8, z ≤ 1e9`, and both methods on the 1e12 twin, where
   `.afterRefactoring` and HiGHS answer "optimal". One paragraph: the cause (which
   conclusion on which numbers: the solve error measure passes while the primal
   infeasibility left by updates at 1e9 is real?), whether it is the same cause as point
   1, and what HiGHS does differently there (it says optimal: by which line?).
3. **`.afterRefactoring` is the engine before the steps, bit for bit.** Read
   `sources7to8.diff`: every changed line must be behind the switch or dead under
   `.afterRefactoring`. The step-7 author pinned it by tests; the step-9 author named
   `.afterRefactoring` in 9 older tests to keep their records: do those records hold
   unchanged from before the steps (compare the recorded values in `steps7to9.diff`: a
   record that changed although the old conclusion was named is a finding)? The cut
   loop's re-solve (`Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, about line 124)
   builds its own `Simplex(.dual, presolve: false)` and so ignores the engine's
   conclusion (red: `CutLoopConclusionFindingTests`): are there MORE places that build a
   `Simplex` or an engine of their own and ignore the caller's `conclusion`
   (`grep -rn "Simplex(" REVIEW/tree/Sources`): list them; one line each; no new test for
   each unless a caller-visible answer differs.
4. **The conclusion on kept factors is sound when the measure passes.** `factorSolveError`
   (step 6) against HiGHS's `HEkk::factorSolveError` line by line: the same measure
   (random sparse solution, both solves, the two errors, the max)? The tolerance 1e-8 is
   HiGHS's. What does a conclusion on kept factors skip that the conclusion after
   refactoring did: the recomputation of primal values, of duals, of the objective, of
   infeasibilities from fresh factors: which of these still happen (HiGHS recomputes the
   primal and dual from the kept factors in `rebuild`: does this engine)? §6.3's residual
   rule (the report of violation on the problem as given) still runs on the final point:
   confirm, since that is the user's last defense.
5. **The records read again** (step 9 and its finishing pass): 13 clique records (root
   bound after the rounds, 1 to 5 units in the last place), two objectives of
   `aDeterministicReducedSearchIsTheSameInAnotherProcess`, the debug seeds of
   `wideScaleResolvesSayWhatColdSolvesSay` (`0..<30` for `0..<13`: the test now takes 196 s
   alone in debug: say what a smaller seed set that still holds an infeasible re-solve
   would be), `cutRoundsReportBoundImprovements` read by the search's 1e-9 rule. For each:
   is the new reading what the test is FOR, or was a real difference explained away? One
   line each.
6. **Row SPX-04.9's plunge claim** is not met (dual 3 factorizations in 64 iterations for 1
   allowed, primal 5 in 111 for 2 allowed; red in `HotStartFindingTests`): is the count
   what the fill rule and the interval ask (then the row's sentence is wrong) or is a
   factorization built that should not be (then the code is)?
7. **Mutants**: the step-7 author's `<` for `<=` at the tolerance has no test: write it if
   you can reach the boundary (a basis whose solve error you can set, or the tolerance
   set to the measured error for a run: `rebuildSolveErrorTolerance` is settable); name
   the one-line mutants of the 124 lines that the tests let pass, run those you can.

## Grades

A wrong answer under the default (an optimum that is not one, "infeasible" for a feasible
LP, "optimal" at an iteration cap) is critical when the LP is one a user could write and
the point is outside tolerance; high when it needs an LP of extreme scale; a change of
`.afterRefactoring` from the engine before the steps is high; a caller's setting silently
ignored is medium; a row not met as worded or a false sentence is medium; the rest low.

## What you hand back

1. **Tests, in the frozen tree** (copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPSimplexTests/ReviewSPX04Steps6to9Tests.swift` with two suites:
   `ReviewSPX04Steps6to9FindingTests` (one bare failing test per NEW finding: not for the
   ones already red in `KeptFactorsFindingTests`, `KeptFactorsWideScaleFindingTests`,
   `CutLoopConclusionFindingTests`, `HotStartFindingTests`; red on the tree as it is,
   with a comment that says what fails and by how much) and
   `ReviewSPX04Steps6to9ConfirmationTests` (a green test for each thing you checked and
   found sound that no test pins, one that kills each surviving mutant). Run it
   (`--filter ZTronLPSimplexTests.ReviewSPX04Steps6to9`); keep the output in
   `REVIEW/review.log`. Under a minute in debug in all.
2. **`REVIEW/report.md`** (writing this file is part of the task): the answer to point 1
   first, with HiGHS's numbers; then findings, the most serious first, each with a grade,
   the file and line, the numbers, how you know (ran it / read it), the smallest repair
   you would make, and the name of its test; then points 2 to 7; then what you did not
   check. **One section "For the owner": three to six plain sentences on whether the
   kept-factors default is the same pick as HiGHS's, what it costs today, and what the
   smallest change would be that keeps the saving** (the default saves most
   factorizations of hot node LPs: 0.49 per node LP against 1.23).
3. **Final message: at most 40 lines**: model id; point 1's answer in five lines; one line
   per finding (grade, where, what, its test); one line per other point; the counts of
   your test file; what you did not check.
