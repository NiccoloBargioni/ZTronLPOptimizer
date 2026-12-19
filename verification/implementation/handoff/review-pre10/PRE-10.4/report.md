# Step review of PRE-10.4 (rule P5: the dual of a slack's row)

Reviewer: one fresh Opus 5.5 agent at high effort, as the row names, 2026-12-12 (26 tool calls,
8.3 minutes, 124,195 tokens). It worked on a copy of the package made from the step's kit; the
files it reviewed are the checkout's after the application. It wrote nothing into the repository.
Its report came back as its final message; this file is the session's record of it, with what the
session checked itself. The reviewer's files are beside this one (`brief.md`, `findings/`,
`mutants/`); the session's runs are in `logs/`.

**Result: no finding (0 critical, 0 high, 0 medium, 0 low); one gap in the tests.** Recorded in the
journal as 1 finding, settled.

## The test gap (settled)

Every slack of the step's two tests has |a| = 1: the planted family plants a = −1, and
`aSlackKeepsTheDualOfItsRow` uses a = ±1. A dual postsolve that scales the row's dual by |a| passed
all 130 tests (`mutants/M2-scale-by-abs-a.diff`, `mutants/M2.log`).

Closed by `aSlackWhoseEntryIsNotOneKeepsTheDualOfItsRow` (a = 2.5 and a = −0.1, min x and min −x),
filed, passing, in `Tests/ZTronLPCoreTests/PresolveTests+ReviewGaps.swift`. A second, smaller gap
the reviewer names: the planted rows that get a slack are all equations, so a slack in an
inequality row is tested by the one-row model by hand only; the engine tests below cover ranges and
one-sided rows.

The session ran the mutants in the reviewer's copy against the tests as filed
(`logs/session-mutants.txt`):

| Mutant | `PresolveTests` (141) | `SlackColumnsEngineTests` (3) |
|---|---|---|
| none | pass | pass |
| M2, the row's dual scaled by \|a\| | `aSlackWhoseEntryIsNotOneKeepsTheDualOfItsRow` fails (12 issues), the demonstration below fails (13) | the random problems fail (3 issues) |
| M1, the dual of a slack's row zeroed when a later rule removed the row | the author's `slackColumnsKeepTheRowDual` fails (14 issues) | the random problems fail (2 issues), the singleton and forcing models fail (2) |

## What the reviewer confirmed, and what was kept of it as tests

1. The step's code is the empty case and its comments (read: the diff changes comments only). The
   author's mutant (`full[row] = 0`) was reproduced: 1,125 issues, as in the author's red log.
2. "The row's dual is unchanged, no other dual moves" gives an optimal pair, through an engine:
   3,000 random small problems (both signs, |a| in {0.1, 1, 2.5, 3, 7}, slacks with one or two
   infinite bounds, fixed slacks, none to two slacks in a row, equations, ranges, one-sided rows),
   presolved with P5 alone, beside v0.1, beside the default rules and with the default rules alone,
   the reduced problem solved by the dual simplex without presolve, the pair expanded and judged on
   the problem as given: 0 bad runs of 3,000 per rule set, worst 8.9e-15. On mutant M1: 87 and 86
   bad runs, worst 5.48.
3. A row removed by another rule after the slack: a slack whose bound a singleton row made and
   whose row then is a singleton row (y = [1, 1], d_s = 0); a widened row that is forcing (y = −2,
   d_s = 2, s on its lower bound). Neither rule's dual postsolve reads the slack's column, and
   neither needs to.
4. Complementarity on engine points (the author had measured known pairs only): the planted
   family, 80 minimization seeds, primal and dual simplex: 197 to 200 slacks with a reduced cost
   above 1e-9, 28 to 37 of them off their bound, worst distance 7.1e-15, worst |d_j| × distance
   2.0e-14, never above the reduced row's own error.
5. Points moved a tolerance δ inside a widened bound (`x + a·s = 5`, s in [1, 4]): |d_j| × distance
   equals |y|·δ, the reduced pair's own error, to 0.05 %. The distance itself is δ/|a|: with
   a = 0.001 and δ = 1e-9 the slack ends 1.0e-6 off its bound and the helper `optimalityViolation`
   reads 1.0e-6, above the 1e-7 of the step's family test. This follows from the value rule of
   PRE-10.3; it matters to whoever sets a tolerance on engine points.

Kept as passing tests by the session (the reviewer's code with assertions on what was measured):
items 2, 3 and 4 in `Tests/ZTronLPSimplexTests/SlackColumnsEngineTests.swift`
(`randomProblemsWithSlacksComeBackOptimalThroughTheSimplex`,
`aSlackBesideASingletonOrAForcingRowComesBackOptimal`,
`theSimplexPairOfAPlantedSlackIsComplementary`); item 5 as
`demonstration_aSlackOfASmallEntryIsOffItsBoundByThePointsErrorOverTheEntry` in
`PresolveTests+ReviewGaps.swift`. These are the only tests of P5 through an engine: the rule is
switched on by its option there.

## Not checked by the reviewer

Maximization seeds in the engine measurement (they are in the random problems); the interior
point; rays through problems of several rows with removed rows; NaN or infinite duals on a slack's
row (read: the entry is handed through); the Lean file; the basis (PRE-10.5).
