# Review of group DEF-00 (steps 1 to 6)

Reviewer: `claude-opus-5-6`. Tests: `ReviewDEF00GroupTests.swift` in six test targets
(copies in `G/tests/`, output in `G/review.log`). "RAN" = seen in a run; "read" = from the source.

## Findings

No critical finding.

### High (the brief's definition: an event recorded on a public path and not in `analysis.defenses`)

**H1. `InteriorPoint`: the log of the crossover's engine is never read.** RAN.
`InteriorPoint.swift:528-553` (`runCrossover`) runs a `SimplexEngine` of its own and hands
`outcome` to `Simplex.postsolvedWithRoundingFloorWarning`, which reads `outcome.defenses`;
nobody put `engine.defenseLog` there. Only the unscaled second run (line 541) adds its own.
Not in the author's list of unwired paths. `Automatic()` uses this strategy for every LP above
4,000 rows. With every engine made to record (probe, `G/tests/probe/paths.log`): afiro
`.optimal`, events [] and 0 lines, also in `.crossover`; `Simplex` on the same LP: 1 and 1.
Test `theCrossoverEnginesLogReachesTheAnalysis` (InteriorPoint; reads the source, because no
hook reaches that engine: `crossoverSimplex` is built afresh).
Smallest repair: after the run, `outcome.defenses.merge(engine.defenseLog)`.

**H2. `BranchAndBound`: no event of any LP engine reaches the record.** RAN. (Known to the author.)
`BranchAndBound.swift:510` reads only the tree's log. Lost: root engine, node and probe engines
of every worker, the cut loop's engine (`CutLoop.swift:124`), the engine of line 705, the nested
search for a point (`feasibilitySearch` returns only outcome and point; read). Probe:
`BranchAndBound<Simplex>` and `<InteriorPoint>` report ["tree"] only, their `.root` []. DEF-07.6
and DEF-09.5 record exactly there.
Test `theSearchReportsTheEventsOfItsEngines` (a node engine whose workers record).
Smallest repair: `NodeLPStrategy` gains `defenses(of: borrowing Worker) -> DefenseLog` with a
default; each worker merges it into the tree once, when its loop ends, and the root and cut
engines when they are left. Once and not after every node: a kept engine's log is cumulative,
and `merge` adds `dropped` again each time.

**H3. `Portfolio`: the events of a strategy that did not win are lost.** RAN.
`Portfolio.swift:207`: the analysis is the winner's; `others` holds names and statuses only.
`Automatic()` on an all-integer model with two or more threads is such a portfolio: if the search
catches an invalid cut and CP-SAT concludes first, nothing says so. Probe: B&B (event recorded)
+ CP-SAT, winner CP-SAT: events []. Test `aPortfolioReportsTheEventsOfTheOthers`.
It follows the documented "the winner's own analysis", so it is also a decision. The same place
blocks DEF-04.10: `PortfolioAnalysis` has nowhere to put an event of its own.
Smallest repair: `PortfolioAnalysis` stores and overrides `defenses` (and appends the lines).

**H4. `Simplex`: a stop while the second solve is set up loses the first solve's events.** RAN. Narrow.
`Simplex.swift:376`: `solveReduced` gets `defenses`, and `stoppedInSetUp` (356) builds a record
without them; the events' warning lines are lost too. Reached by a cancellation or deadline
between the "solving without presolve" warning and the end of scaling.
Test `aStopInTheSecondSolvesSetUpKeepsTheEventsOfTheFirst` (`.noSolution(.cancelled)`, []).
Smallest repair: a `defenses:` parameter of `stoppedInSetUp`.

### Medium

**M1. CP-SAT has no path at all.** `CPSAT.swift:341` builds its record without `defenses`; its LP
workers own simplex engines (`LPRelaxation.swift:221`). Probe (RAN): events []. Medium and not
high because only the two factorization kinds can come from there, and CP-SAT re-derives what the
engine returns. Test `theRecordHoldsTheEventsOfTheRelaxationsEngines` (source).

**M2. A full log hides a kind it has not seen, and nobody is told.** RAN.
`DefenseLog.swift`, `add`: 32 `.fillFallback` with different numbers, then one `.invalidCut`: the
record has no `.invalidCut`, and gate G12 asks the record for exactly that kind. `dropped` is
read by no code outside tests, so 40 events look like 32. Row DEF-00.4 is met to the letter;
the consequence is the rows' as much as the code's. The details later rows plan hold numbers
(node id, iteration, ratio), so equality merges little and the cap is the only bound.
Tests `aFullLogStillNamesAKindItHasNotSeen`, `theCallerIsToldOfDroppedEvents`.
Smallest repair: a kind not yet held is always admitted (at most 12 more), and one closing line
"n further defense events were not kept" (then `warnings.count == events.count` of the row needs
a word).

**M3. `InteriorPoint`'s solve without presolve inherits the warnings and not the events.** Read, source test.
`InteriorPoint.swift:161, 177, 198`; also line 400, where a crossover that does not end optimal
leaves `base = interior`, without the crossover's events. Shows as soon as H1 is repaired.
Test `theSolveWithoutPresolveInheritsTheEvents`.

**M4. `SimplexEngine.solve` / `analysis(from:)` drop the engine's own log.** RAN. (Known to the author.)
`SimplexEngine.swift:477`; this is why `.root` is empty in H2.
Test `theEnginesOwnAnalysisReportsItsEvents`. Repair: `defenses: defenseLog.events` and its lines.

**M5. The group's tests stay green without the carrying of step 5.** RAN, mutants.
(a) `secondRun` without `merge(engine.defenseLog)` (line 522): every test of the group green, as
the second engine is never planted. Closed here: `theSecondRunAddsItsOwnEventsToTheFirsts` is red
on it. (b) `defenses: outcome.defenses` removed at 441, 460 and 469: every test green, mine too,
because the hook records the same event again in the second solve. Only the H4 test can tell
once H4 is repaired. No separate failing test.

### Low

**L1.** The listener never hears a defense's line, though it hears every other warning of
`Simplex` (`Simplex.swift:1190` only appends). RAN: `theListenerHearsTheWarningOfADefense`.
**L2.** `Simplex.faults` ("set on the engine of a solve") is not set by `makeEngine`, which makes the
engines of a search: a hook on `BranchAndBound(engine:)`, as DEF-03.5 needs, does nothing,
silently. RAN: `theHooksReachTheEnginesOfASearch`.
**L3.** `referenceSolution` is "a point of the problem as given", but a search with `.reduce` hands
its context, unchanged, to the engines of the reduced problem (`BranchAndBound.swift:452`), whose
columns are others. Nothing reads it yet. RAN:
`theReferenceFitsTheProblemItIsHandedOnWith` (a fixed column removed by the presolve). Repair: `nested` drops
it when `reduction != nil`, or DEF-05 maps it.

## Item 1: every type that conforms to `SolutionAnalysis`

| Type | Forwards the field | An event recorded below reaches the caller |
|---|---|---|
| `SolveRecord` | stored | yes |
| `AnalysisDecorator` (extension) | yes | yes |
| `AnySolutionAnalysis` | yes, also erased twice | yes |
| `SimplexAnalysis` | yes | yes from `Simplex.solve`, but H4; no from `SimplexEngine.solve` (M4) |
| `InteriorPointAnalysis` | yes | no (H1, M3); second unscaled run only: yes (read) |
| `BranchAndBoundAnalysis` | yes | tree's log: yes, on every return tested; engines: no (H2) |
| `CPSATAnalysis` | yes | no (M1) |
| `ConditionedAnalysis` | yes | yes |
| `PortfolioAnalysis` | winner's | winner: yes; others: no (H3) |
| `Automatic` (erased) | yes | as the strategy it picks; its one-thread copy of the record keeps them (probe) |
| `ReducedRoot.expanded` (copy of a record) | yes | yes |

`Solution` exposes `analysis`; it has no `warnings` or `violation` shortcut either.

### Later rows whose recording place is not carried today (read)

- DEF-01.4: records after the postsolve, when the `SimplexAnalysis` exists; the branch `.solved`
  of `Simplex.solve` has no log in reach; `InteriorPoint` has none.
- DEF-02.4, DEF-05.6, DEF-16.6: "run again from the root". `tree`, and its log, is local to
  `runSearch`: a second run starts an empty log, so the event that caused it is lost unless carried.
- DEF-02.6, DEF-06.3, 06.4 (cut loop) and DEF-06.5 (probing): static code without the tree, and the
  root presolve runs before the tree exists; the result has to be handed back and recorded.
- DEF-04.10: H3. DEF-07.6, DEF-09.5: carried for `Simplex` only (H1, H2, M1).
- Carried: DEF-02.3, 03.4, 04.9, 05.4, 16.3, 16.7 (`tree.recordDefense` in the search).
- `memoryUnaccounted`: no row records it; DEF-11 gives warnings only.

## What is sound

- Log: 32 + 32 distinct merged hold the first 32 in order, `dropped` 32; order of first firing
  across a merge; equality by kind and detail; lines = events at each of 40 steps. RAN.
- Second runs: one event, one line through the unscaled run and the solve without presolve, both
  methods; an iteration limit keeps the events. A throw gives no record; from the simplex and the
  search it is only an internal inconsistency (read).
- State: `Simplex` is neither `Equatable` nor `Hashable`, stays `Sendable`; two solves of one value
  and two searches of one value do not share events. A kept engine holds a repeat once over 4 runs.
- `finished` async: the only new suspension is the read of `tree.defenseLog`. The last call comes
  after `waitForAll()`, the summary is read before it, so no worker can record or change it in
  between (read). The event is in the record exactly once on: presolve infeasible, root LP infeasible,
  unbounded LP, unbounded root (point / no point / undecided), the recorded column of `.reduce`,
  pure LP optimal (also `.reduce`, also `InteriorPoint`), root iteration limit, deadline and
  cancellation before the root, node limit, infeasible integer row, 8 workers, cuts. RAN.
  Not reached: the reduced point not admitted, infeasible in the cut loop, a stop during expansion.
- Nothing recorded, nothing changed: the base's sources against the group's, one fingerprint of
  status, bits of objective, bound, point (and duals of LPs), counts, warnings. 200 LPs
  `5ce9de69a37048d6`, 3,197 iterations; 100 integer models `b18a2bd97f80234b`, 3,008 nodes, 13,019
  iterations: equal in both. Also planted against clean on 200 + 100: equal but for the one line.
- Rows: thirteen kinds are the note's, in its order; `nested()`, `silenced()`, `Portfolio` and
  `Conditioned` keep both context fields; every existing call site compiled unchanged.
- Lint: the group's log is the base's log without its last line ("SPECIFICATION-v0.2.md is
  missing…"): no line added. Exit 1 before and after, so "`Scripts/lint.sh` passes" is not met,
  for reasons older than the group. I compared the logs and did not run the lint.

## Mutants

| Mutant | The group's tests | Mine |
|---|---|---|
| no `merge` in `secondRun` | green | red |
| no `defenses:` in the three second solves | green | green (M5) |
| base's sources | (do not compile) | fingerprints equal |
| every engine and search records | not applicable | table of paths, `G/tests/probe/paths.log` |

The first two were in one build; the first is what turned my test red (it calls `secondRun`).

## Not checked

Whole test targets; a release build; the lint itself; Metal; events under memory limits; CP-SAT and
interior-point paths by a behavioural test on the unchanged tree (no hook; probe and source only).
