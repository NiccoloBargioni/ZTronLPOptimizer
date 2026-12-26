# Brief: step PRE-22.5 (the three rules run in the `.boundsOnly` pass)

You build the last step of group PRE-22 in the scratch copy. You are the author the row
names (Fable 5.2 at high effort). Steps 22.1 to 22.3 are yours from before; step 22.4
(Sonnet 5.5) has added `boundRulesKeepTheOptimum` and its helper `boundRulesByHand` to the
suite since. **This step changes what the package answers by default**: branch and bound's
root presolve runs mode `.boundsOnly` with the default rules, which hold the three members.

## Where you work, and the rules

As in your first brief (`S/authors/brief-22.1-to-22.3.md`, S =
`/private/tmp/claude-501/s/894850763072/scratchpad/pre22`): write only under `S/pkg/Sources`,
`S/pkg/Tests`, `S/logs`; never into the repository; no git change, no download, no `lean`;
tests first, seen red, logs kept (`S/logs/PRE-22.5-red.log`, `-green.log`); the kit when
green: `zsh S/snap.sh PRE-22.5`; nothing the row does not ask for; a defect of other code
gets a bare failing test in `PresolveM2FindingTests` after the kit, not a repair; HiGHS's
source at `S/HiGHS` settles an implementation doubt; an unproved mathematical claim is not
built on.

**The clock.** The step is a 5-minute package and 8 minutes is a hard stop for the part
that is the row: the wiring, its tests, the suite `PresolveMILPTests` green. Note the clock.
What comes after (the targets, the older tests that the new default changes) is listed
below as its own part with its own clock; stop it at 15 minutes and report where it stands,
with the list of what is left.

## The row

| Step | Do | Done when |
|---|---|---|
| PRE-22.5 | The three rules run in the `.boundsOnly` pass after M1, under the members `.redundantRows`, `.forcingRows`, `.dominatedColumns`. | `swift test --filter ZTronLPBranchAndBoundTests` passes; `boundsOnlyKeepsEveryRowAndColumn` passes. |

## The reading (the session's; build exactly this)

**Part 1, the row (8 minutes).**
- `runPasses` keeps its order (rule 6 and 1, P1's test, M1, P2, P3, singleton rows, P4, …):
  the three existing calls reach the bounds forms where rows and columns are kept.
  `redundantRows()`, `forcingRows()`, `dominatedColumns()` each: where `removing` is false,
  call the `…AsBounds()` form and return what it returns; where it is true, what they did.
  Nothing of mode `.full` changes. So in a `.boundsOnly` pass the order is M1, P2, P3,
  singleton rows, P4 ("after M1", as the row says). Bring the comments in `runPasses` up to
  date.
- Doc comments that say "mode `.full` only" of the three: the members `.redundantRows`,
  `.forcingRows`, `.dominatedColumns` and `Mode.boundsOnly` in `Presolve.swift`, the
  headers of the three rule files (each has a sentence that M2 is a later group's), the
  three functions' gates. Say what each does in each mode.
- Tests first (red against the pass as it is): through `Presolve.run(lp, mode: .boundsOnly)`
  with the default rules, one small model for each rule (the row freed, the forcing row's
  columns fixed, the dominated column fixed: `reduced.m`, `reduced.n` unchanged,
  `isIdentityMapping`, `steps` empty, `statistics.fired(<member>)`, `rowsRemoved == 0`,
  `columnsRemoved == 0`); a run without a member does not apply its rule; mode `.full` on
  the same models does what it did; the passes end (a model where P3's fixing makes the row
  redundant and P2 frees it in the next pass, and P4 then takes a column the freed row held:
  count the passes through `maxPasses` sweeps as PRE-21.4's tests do, the result identical
  under limits at and above the count); `boundRulesKeepTheOptimumInARun`: the instances of
  22.4 (both families, if there are two) through `Presolve.run(mode: .boundsOnly)` with the
  default rules, compared as 22.4 compares; print its summary line. (22.4's author found
  that with M1 in the pass P3 fires on none of its second family: M1 tightens the forcing
  row's columns first and P2 then frees the row. So run the second family through
  `Presolve.run` twice, with the default rules and with M1 taken out, and print how often
  each rule fired in each; a rule that fires on no instance of a run is said in the report.)
- **Older tests of this suite and of `PresolveTests` that the new default changes. Do not
  bend them; bring each up to date for the reason given, and list each in the report with
  its old and new expectation:**
  - `PresolveTests/boundsOnlyKeepsEveryRowAndColumn` (the row names it). What its name
    says holds and stays asserted: every row and column kept, the mapping the identity,
    matrix and costs untouched. Two of its assertions are about bounds, and M2 is the rule
    that changes them: its second row (`x0 + x1 + x2 ≥ 2` with the working lower bounds
    1.5, 1, 4) is redundant and is freed (`rl` becomes `−∞`), and the column that row held
    down may then be fixed by P4. Work the expected bounds by hand from the rules, assert
    them, and keep the old expectation as a second run with the three members taken out of
    the rules (so the test still shows what the mode did before M2).
  - `PresolveMILPTests/tighteningKeepsEveryIntegerPoint` (PRE-21.5) runs `.all`: P4 keeps
    the optimum and not every point (`fix_lower_drops_points`), so with P4 in the pass the
    lists can differ. It is M1's test: run it with `.dominatedColumns` taken out (P2 and P3
    keep every point: `free_row_same_mfeasible`, `forcing_up_same_mfeasible`), and say so in
    its comment. If the lists differ even so, that is a finding: stop and report.
  - `tighteningFindsSomethingOnMostInstances` (PRE-21.6: M1 fires on more than half) and any
    other test that counts M1's firings in a default run: report the new counts; if the
    premise no longer holds with the default rules, say so and name the rule set that keeps
    the test about M1.

**Part 2, the targets (its own clock, 15 minutes at most).**
- `cd S/pkg && caffeinate -i swift test --filter ZTronLPCoreTests > S/logs/core-after-22.5.log 2>&1`
  and the same for `ZTronLPBranchAndBoundTests` (`S/logs/bb-after-22.5.log`). Both targets
  have failing tests today (open findings, kept red on purpose), so "passes" in the row is
  read as: **no failing name that is not in `S/logs/baseline-failing-names.txt`** (the 278
  failing names of the whole suite before the group; `zsh S/names.sh <log>` lists a log's
  failing names; `comm -23 <(zsh S/names.sh log) S/logs/baseline-failing-names.txt` gives
  the new ones). Also list the baseline names of these two targets that now pass.
- For each new failing name: read why. Three kinds, and what to do with each:
  1. **The test loses its situation** (the root presolve now decides its model: frees the
     row it was about, fixes the column it branched on, …; the answer is right). Keep its
     model and assertions and hand it the root presolve without the three members through
     `BranchAndBound(presolveRules:)` (as eleven tests do for M1 since PRE-21.6: grep
     `presolveRules:` in `Tests/`), with a one-line comment why. List each.
  2. **A test that asserts the old default** (a count of firings, "rows untouched", a rule
     set named `.all` standing for "without M2"): bring it up to date, list each with old
     and new.
  3. **A wrong answer or a failure of the search** (a status or objective that differs
     from the answer without the three rules, a feasible model called infeasible, an
     optimum lost, a crash, a search that no longer ends): **do not touch the test and do
     not repair the rule.** Report the test, the model, both answers, and which of the
     three rules makes the difference (run with each member taken out in turn).
- Do not run the whole suite: the session does, in a rehearsal, before anything reaches
  the repository.
- The lint, as before.

## The report (your final message)

Part 1: start and end time, files changed, what red showed, the last line of green, the
summary lines printed, the kit. The older tests brought up to date, each with old and new
expectation and the reason. Part 2: start and end time; the two targets' result lines; the
new failing names by kind with what you did; the baseline names that now pass; anything of
kind 3 in full. Then: the lint's lines; where the row or a reading did not hold; your own
decisions; differences from HiGHS; defects noticed with their tests; what you did not do or
could not check. Plain words, numbers with what they count.
