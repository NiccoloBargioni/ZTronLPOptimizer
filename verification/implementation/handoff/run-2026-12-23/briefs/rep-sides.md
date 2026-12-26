# Brief: the default search loses the optimum, or every point, behind sides of 1e5 to 1e10 (critical, in the default)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started (`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. At most 5 builds in all.
  The cause of the first finding established with its evidence, and its test green in a
  kit, is a good hand-back; say what is left of the second.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into `S/authors/scratch`.
  No sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles
  a Lean file you write into `S/lean`; no Mathlib).

## The findings (red in the checkout since 07:14 UTC, 2026-12-24)

By-catch of the group review of MPR-03 (its report, section 1.4:
`R/verification/implementation/handoff/run-2026-12-23/grp-mpr03/report.md`; its runs in
`/private/tmp/claude-501/s/149215044765/scratchpad/grp/mpr03/scratch/`, read only:
`bycatch.py`, `fam.py`, `judge.py` and the logs). The doubleton rule that the review was
about does not run in these solves. Tests, in
`Tests/ZTronLPOptimizerTests/ReviewMPR03GroupTests.swift`, suite
`ReviewMPR03GroupFindingTests` (do not edit them; they go green by the code):

1. `theDefaultSearchFindsTheOptimumBehindASideOfEightyMillion` (seed 43507 of the review's
   family, kind 7). `BranchAndBound(engine: Simplex(.dual))` and `Automatic()` answer
   **`.optimal` 6.5**; the point (−1, 2, 2, −2.125, 3, 777000000) holds every row and bound
   exactly, in fractions, at **2.5**, which HiGHS 1.16.1 and the search with
   `presolve: .reduce` answer. One row is `0.1 x5 − 0.001 x2 = 77699999.998` with x2 whole
   in [2, 3]; the default search loses x2 = 2. The reviewer's reading, **not measured**:
   the lower end of x2 is computed as 2.00001 from a difference of two numbers of 7.8e7
   and rounded up to 3.
2. `theDefaultSearchFindsThePointBehindSidesOfBillions` (seed 10195). The default search
   answers **`.infeasible`**; HiGHS and the search with `presolve: .reduce` answer
   −2500000006.070513, at a point the checker's rule accepts. Sides of 3.7e9 to 7.5e9.
   Cause not looked for.

How often, by the review (122,400 seeded models, HiGHS optimal, the default gap as the
measure): the default search answers `.optimal` with a worse value on 12 models of kind 7
(seeds 1711, 9511, 19339, 20887, 43507, 48775, 69691, 84115, 101527, 106543, 108775,
120499) and `.infeasible` on 3 of kind 7 and 1 of kind 10; with `.reduce` the first count
is 0 in kind 7. `Automatic()` gave the same wrong value on each of the four it was run on.
The review did not check these against the red names the checkout already has.

## Establish the cause first, with evidence

1. For seed 43507: which step takes x2 = 2 away? Follow the model through the default
   solve: the bounds-only presolve (which rule, with which numbers), the root propagation,
   the root LP, the nodes. Print the bounds of x2 after each. Show the arithmetic that
   gives the wrong end in doubles beside the same in fractions (python3 -I, `fractions`).
2. Is it one mechanism on the 12 models, and the same or another on the 4 that end
   `.infeasible`? Run the 16 seeds (the family is `Support` in the test file; the seeds
   above, and the review's logs name the other three) and say for each what took the
   point away.
3. Is there a red test in the checkout that already names the mechanism? Grep the tests
   and `R/SPECIFICATION-v0.2.md` §13.17 (items 57, 59, 70, 85, 86 and "terms cancel") before
   you write a new one; say what you found. **Start with these:** the review of PRE-21
   left the suites `BoundTighteningRoundingFindingTests`,
   `BoundTighteningSmallCoefficientFindingTests` and `BoundTighteningToleranceFindingTests`
   red (bound tightening by activity, rule M1, in the default rules), and M1's tolerance
   has a switch with two readings (the suite "Presolve: bound tightening by activity
   (M1), the switch of its tolerance"; the owner's rule was to build both readings and
   decide by measurement). If seed 43507 is M1 under the default reading of that switch,
   measure both readings on the 16 seeds and on the family, with HiGHS beside them, and
   say which is right; you may change the default of the switch if every answer that
   moves moves to HiGHS's, and you say so as a decision taken alone. If the mechanism is a known open finding, your
   pass repairs it all the same (the owner: high and critical findings are fixed right
   away) and says which red names it turns green.

## What the repair must reach

**A bound or a verdict that is computed from numbers that cancel is no better than the
rounding of that computation.** A step that moves an end of a column, fixes it, or calls a
model or a node infeasible, on the strength of a difference of two numbers of 7.8e7, has
an error of that size times 2⁻⁵³, divided by the coefficient it divides by; it must leave
that much room, measured where it computes (the owner's rule: **a defense must not refuse
a healthy case; weaken by the measured error**, and the other way about: do not switch
the rule off for rows of large numbers, give it the error bound of its own arithmetic).
The integer snap of 1e-6 is no account of an error of 1e-5.

Mathematics that is not a standard theorem gets its Lean proof first
(`S/lean/CancellingEnds.lean`, exact arithmetic over Rat, with a header that says what is
proven, what is refuted and where the claims stop; the rounding of a double is a
hypothesis there, as in `R/verification/lean/SideRounding.lean` and `RowSideRounding`-like
files: grep `R/verification/lean/` for `BoundTightening.lean`, `SideRounding.lean`,
`RemovedRows.lean`, and build on what is there).

Reach: both tests green; the 16 seeds answer what HiGHS answers within the default gap;
on the review's family (run at least 20,000 models of kinds 7 and 10 before and after,
through the default search, with HiGHS on every model where the answers differ) no model
moves away from HiGHS's answer, and you say how many bounds the repaired step no longer
tightens and what that costs in nodes.

## What must not move

- **Do not change `Sources/ZTronLPBranchAndBound`**: another pass's kit is being applied
  there tonight. If the cause is there (a call with the wrong tolerance), hand back the
  cause, the isolating test and the change you would make, as text.
- Before and after, your own lists, each in its own hold:
  `swift test --skip-build --filter 'ReviewMPR03Group|BoundTightening|RowAgainstABound|Propagat|PresolveActivity|ReviewPRE2|ReviewPRP0|RowSides|SideRounding'`
  and, once at the end, the whole core target against
  `R/verification/implementation/handoff/run-2026-12-23/whole-core-after-spx2-names.txt`
  (in two parts if a part would hold the lock for more than 20 minutes). Every name new
  or gone is yours to explain; a test that reads a clock is rerun alone before it is
  counted.
- The corpus once at the end, each alone in its own hold: `ZTronLPIntegrationTests`
  filters `miplib3OptimaHoldOnTheReducedProblem`, `miplib3WithCutsDualNodes` (1.5 to 4
  minutes each).
- No public declaration added, renamed or removed.

## Final message (at most 40 lines)

Your exact model id first; the cause of each finding with its numbers (doubles beside
fractions); the 16 seeds, one line each; whether a red test already named it; the repair
with file and line ranges; red to green by test name; the family before and after; what
it costs; the kit (`S/kits/REP-final`, made with `snap.sh`; `S/kits/REP-1` earlier if the
first finding is green before the second); every test red now that was green before; the
Lean file and its theorems; what you did not check; decisions taken alone.
