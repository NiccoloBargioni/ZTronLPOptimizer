# Review of group CUT-14: the cut loop wired into branch and bound

You are the code reviewer that the specification names for this group (one read, read-only on the
project). The package is a Swift LP/MIP solver. Group CUT-14 makes `BranchAndBound.search` run the
cutting-plane loop after the root LP and search the LP with the kept cuts.

## Where things are

- **The diff of the group**: `/private/tmp/claude-501/s/806673403682/scratchpad/review/group.diff`
  (sources and tests, from the snapshot before CUT-14.1 to the one after CUT-14.6).
- **The files after the group**: `/private/tmp/claude-501/s/806673403682/scratchpad/review/after/`
  (a frozen copy of `Sources/` and `Tests/`). Read these, not the project checkout.
- **A copy of the package you may build and run tests in**:
  `/private/tmp/claude-501/s/806673403682/scratchpad/cut14` (same sources and tests; a debug build is
  warm: `swift test --filter ZTronLPBranchAndBoundTests.BranchAndBoundCutWiringTests` takes about a
  minute). Prefer throwaway test files to source mutants; if you change a source file to try a
  mutant, put it back and say so. Never touch `/Users/admin/Documents/ZTronLPOptimizer` except to
  read `SPECIFICATION-v0.2.md` (§6.3, §6.4, §6.8, the rows CUT-14.1 to CUT-14.6, §13.17 items 44 to
  47) and `verification/implementation/NOTES.md` (the sections "The cut loop (CUT-12.1 to
  CUT-12.6) and its review" and "Dropping slack cuts (CUT-13.1 to CUT-13.4) and its review").
- Lean proofs the group stands on (already compiled, do not redo): `verification/lean/CutLoopRounds.lean`
  (C1 no round loses an integer point, C3 the larger of two bounds, C4 an LP without a point),
  `DroppedCuts.lean` (D2 the reduced costs without the slack rows, D5, D5b), `NodeBound.lean`.

## What was built (the claims to check)

1. `search` calls `CutLoop.runCutLoop` after an optimal root LP of a model with integer columns
   when a cut family is on and the engine's state is a `Basis`; it starts the loop from the
   root's checked bound (`nodeBound(objective:parent: −∞)`).
2. When the loop made a round and is not infeasible, the tree searches `loop.lp` (the problem
   with the binding cuts as rows): a new worker is built on it, the root state is `loop.basis`,
   the root objective, point and reduced costs are those of the loop's last re-solve
   (`CutLoopResult.objective`, `.x`, `.reducedCosts`, new fields; `droppingSlackCuts` filters the
   reduced costs of the logicals that go), and the root's bound is `loop.bound`.
3. An infeasible loop result returns `.infeasible` with the root analysis.
4. One `.boundImproved` for each round that raised the bound (`CutLoopResult.roundBounds`, new),
   through `SearchTree.boundEvent`, which `progressEvents` now uses too, so the tree does not
   repeat the last one.
5. `BranchAndBoundAnalysis.cuts` is the loop's summary; `root` is the engine's analysis of the
   relaxation as given; `lpIterations` does not count the loop's re-solves.
6. With `cuts: .none` (the default) the search is unchanged.

## What I want from you

Find defects, ranked by what can happen to a user (critical: a wrong answer, e.g. a wrong optimum,
a false `.infeasible`, a bound that is not one; high: a crash, a hang, a lost proof on healthy
input; medium; low), with for each: the file and line, a concrete input or the smallest example
you can construct, and whether you ran it. In particular:

- **The root handed to the tree.** `loop.x`, `loop.objective` and `loop.reducedCosts` are of the LP
  with every cut; `loop.lp` and `loop.basis` are without the slack ones (§13.17 item 47 is known:
  do not report it again, but say if it makes anything here wrong rather than merely loose).
  Is reduced-cost fixing from these numbers valid at the children? Is anything read with the
  wrong length (n + m against n + m + kept)? What happens at the root's expansion (`TreeSearch.expand`)
  with a fresh worker that has never run, in dives and probes, with one worker and with several?
- **The incumbent test** now reads the LP with the cut rows (`IncumbentRule.admits(…, on: lp, …)`
  in `TreeSearch`, the rounding heuristic, the dive). Can a point that is feasible for the model be
  refused because it misses a cut by rounding, and what does the search then answer
  (`SearchFailure.unresolvedPoint`)? Try to construct one.
- **A stop inside the loop** (deadline, cancellation): what the search then does and reports.
- **Maximization**, a root whose checked bound is −∞ (an engine without `dualBound`), a loop with
  rounds whose cuts were all dropped (`kept == 0`), a loop that ends infeasible in its first
  round, `maxRounds: 0`, the interior-point engine.
- **Events**: order, duplicates, a bound event that is not a bound.
- **`cuts: .none`**: any behaviour change at all (the refactoring of `progressEvents`).
- **The tests**: for each claim above, is there a test that fails when the claim is broken?
  Name the mutant that survives for every gap you claim (and say whether you ran it).
- **The docs** of the changed declarations: sentences that are false or say more than the code does.

Redo arithmetic you rely on; do not take my word for any of the claims. Budget: about 20 minutes.
Return the report as your final message (plain text, findings numbered, most severe first, then
"checked and found sound", then what you did not check). Do not write a report file.
