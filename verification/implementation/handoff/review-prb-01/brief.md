# Brief: code review of group PRB-01 (probing on binary columns), the whole group

You are the reviewer the specification names for this group (row PRB-01.7: "Opus 5.5 · high,
the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/prb01/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 7, with a warm debug build.
  `cd REVIEW/tree && swift test --filter ZTronLPCoreTests.ProbingTests`. Read and build
  here. To run a mutant you may edit a file under `REVIEW/tree/Sources`; you must put every
  source file back byte for byte (keep the originals in `REVIEW/scratch/` and `cmp` at the
  end; say in the report that you did). Run one build at a time; another agent may be
  building a different copy on the machine.
- `REVIEW/group.diff`: the group's whole diff (before step 1 against after step 7).
- `REVIEW/spec.md`: the group's rows with its Note, and design §7.9.
- `REVIEW/authors/`: the author's brief (`brief-01.md`, with the session's readings 1 to
  11) and report (`report-01.md`: its sections "Open choices" (11 of them), "Findings",
  "Not checked"), the brief of the test-only step 7 (its result: 200 models in release,
  no failure; probing fired on 181; edges on 132).
- `REVIEW/lean/`: `Probing.lean` (compiled, the group's proofs) and its `REPORT.md`; the
  older proofs are in `REVIEW/tree/verification/lean/`.
- `REVIEW/logs/`: the red and green run of each step.
- HiGHS v1.16.1's source: `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS`
  (`highs/mip/HighsImplications.cpp`, `highs/mip/HighsCliqueTable.cpp`,
  `highs/presolve/HPresolve.cpp` for how it probes); `/opt/homebrew/bin/highs` runs a
  model. It settles a doubt about what a solver should answer.

## What was built

`Presolve.Options.Rules.probing` (in neither `.all` nor `.milp`), `struct Literal`,
`probingOrder()`, `probe(column:value:on:workLimit:)` on a `LinearPropagator` (mark, fix,
propagate, read the trail, undo), `conclude` (both probes infeasible: the presolve ends
`.infeasible`; one infeasible: the column is fixed at the other value; a column changed in
both probes takes the hull where it is tighter; a binary fixed in a probe gives an edge in
`probingEdges`), `probeAll()` under a work limit of `probingWorkFactor` × nnz, run by mode
`.reduceMILP` after the pass loop when the rules hold `.probing`, then one more pass; and a
test by enumeration (another agent).

## Judge first

1. **Which problem the propagator stands on.** In mode `.reduceMILP` the working problem
   after the pass loop is not the problem as given (rows and columns removed, columns
   merged by P8, costs and sides changed by P5 and P6). The author was told to stand on the
   working problem and to say how. Is every index that crosses between the two spaces
   right (probing order, the probed column, hull columns, edges, the write-back of bounds,
   the counts)? Build models where a column is removed or merged BEFORE probing and probing
   then concludes something, and check the expanded optimum against enumeration.
2. **The author's open choices** (`report-01.md`, section "Open choices", 1 to 11): each
   in a line, sound or not, and what the other reading costs. Above all 5 (a file the rows
   do not name was changed: the gate of P1's activity test), 7 ("one more pass" is exactly
   one, even beyond `maxPasses`), 11 (a base propagation that ends `.infeasible` ends the
   run: the author's own finding test `ProbingFindingTests` shows what it costs; known, do
   not report it again, but say how often it arises on your seeded models with noise).
3. **The hull** (`Probing.lean` H4 was refuted as worded): a side may be replaced only
   where the hull is no looser than the bound in place. Is there a path that writes a
   hull side that is looser, or one taken from a probe that ended `.limit`, or from a probe
   whose bounds were read after its undo?
4. **The base and the marks**: is the base propagated to `.consistent` before the first
   mark, and again after every kept conclusion, before the next mark? What happens on
   `.limit` and `.infeasible` at each of those places, and is anything concluded from a
   state that is not consistent? Is `undo(to:)` only ever handed a live mark (it stops the
   process otherwise)?
5. **"Binary"**: can a column that is not integer, or whose working bounds are not exactly
   0 and 1 at the time of the probe (fixed by an earlier conclusion, tightened to [0, 0]
   or [1, 1], an integer in [0, 2]), be probed or become an edge's end? (`Probing.lean`
   H7 (b), (c): both are unsound.)
6. **Tolerances**: known and not to be reported again: a crossing inside the tolerance is
   settled by moving a column out of its box (§13.17 items 57 (f), 58 (g)); probing
   inherits it, and the author wrote a test on that model. Say whether probing makes it
   worse than the mode without probing on models of your own (a probe that meets such a
   crossing: false "infeasible" of a branch, hence a false fixing; a hull tighter than
   every exact point allows), and how often on a few thousand seeded models with
   tolerance-sized noise, with and without `.probing`.

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user: critical is
a wrong answer in a default path (a run WITHOUT `.probing` in its rules must not have
changed by one bit, in any mode: check it by reading the diff and by a run of your own over
seeded models comparing the whole result before and after; the tree before the group is
not in your folder, so compare `Rules.milp` runs against results the group's own
fingerprint test pins, or argue from the diff); `.probing` is no default, so a wrong
answer with it (a feasible point lost, a false `.infeasible`, an optimum lost, an edge that
a feasible point violates) is high; an answer lost (crash, hang, a stopped process) is
high; a false sentence in a doc comment or a row not met as worded is medium; the rest low.

1. **Validity by enumeration beyond the group's test**: mixed models (continuous columns
   beside the binaries, equality rows, free and infinite bounds, an infeasible model, an
   unbounded one), up to about 10 integer columns, a few thousand seeds: every feasible
   point of the original survives `[.fixedColumns, .probing]`; the optimum survives
   `Rules.milp.union(.probing)`; every edge in `probingEdges` holds at every feasible
   point (`lval a + lval b ≤ 1`). A model that fails is worth more than an argument.
2. **The work limit**: with the factor 0 nothing changes; with a small factor the run
   stops between probes and what was concluded so far is kept and valid; the work counted
   is the propagator's; no probe runs past the limit by more than one propagation's worth.
   Is the result deterministic (same model, same result, twenty runs)?
3. **Counts and statistics**: `fired(.probing)`, `boundsTightened`, what the row's test
   reads.
4. **The tests**: for each step's tests name a mutant of the code they let pass, if there
   is one, and run it if you can (for instance: the hull taking `max` of the lowers; an
   edge made with the wrong complement flag from the probe at 0; the probe not undone; the
   order by shortest column; a probe that ended `.limit` contributing to a hull; the
   fixing at the wrong value; probing a non-binary integer column).
5. **The doc comments and the rows**: a sentence that is false after the group; a row's
   "done when" that the tests do not meet as worded.

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPCoreTests/ReviewPRB01Tests.swift` with two suites:
   `ReviewPRB01FindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewPRB01ConfirmationTests` (a green test for each thing you checked and found sound
   that the group's tests do not already pin, and for each surviving mutant a test that
   kills it). Run both; keep the output in `REVIEW/review.log`. Under a minute in debug in
   all.
2. **`REVIEW/report.md`**: findings first, the most serious first, each with a grade, the
   file and line, what happens with the numbers, how you know (ran it / read it), the
   smallest repair you would make, and the name of its test; then the judge-first points;
   then what you checked and found sound, with what you ran; then the mutants table; then
   plainly what you did not check.
3. **Your final message: at most 45 lines**: one line per finding (grade, where, what, its
   test), one line per judge-first point, the counts of your test file, what you did not
   check. No padding: no finding is an answer too.
