# Review of step MPR-02.5 (the root analysis with `presolve: .reduce`)

Tree: `step5/tree` (kit after step 7). Test file:
`step5/tree/Tests/ZTronLPBranchAndBoundTests/ReviewMPR02Step5Tests.swift`, 6 tests (2 findings,
red; 4 confirmations, green), 0.08 s in debug; run in `step5/review.log`. Mutant runs in
`step5/scratch/mutant-*.log`. `BranchAndBound.swift` restored byte for byte after every mutant
(`cmp` against `step5/scratch/BranchAndBound.swift.orig`: same).

## Findings

### A (medium) — an engine whose analysis is `SolveRecord` keeps its root in the reduced shape

- **Where:** `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` lines 213–221
  (`ReducedRoot.expanded`) and the doc comment of `BranchAndBoundAnalysis.root`, lines 136–138
  ("The analysis of an engine that is not the package's simplex or interior point cannot be
  rebuilt"); same sentence in the type comment, lines 207–208.
- **What happens:** `expanded` rebuilds `SimplexAnalysis` and `InteriorPointAnalysis` and
  returns anything else as it is. An engine whose `Analysis` is the package's own
  `SolveRecord` (the simplest choice the protocol leaves; the package's test engines
  `FixedAnswerEngine` etc. make it) can be rebuilt, by `ReducedRoot.expandedRecord`, which is
  already there. As built, on min x0 + 5·x1 + 2·x2, x0 + x1 + x2 ≥ 4, x1 fixed at 2 (column 1
  removed), such an engine's answer has `root.primal == [2, 0]` (2 values for 3 columns, so
  `primal[1]` is x2's value, not x1's) and `root.dual == [1]` (the reduced problem's row),
  beside the warning "the root analysis describes the presolved relaxation". Row MPR-02.5 asks
  for the point expanded and the duals `nil`; the doc sentence says it cannot be done.
- **How I know:** ran it (`aRecordEnginesRootIsLeftInTheReducedShape`, red: 2 values against 3,
  1 dual against nil). The answer's own `primal` is right ([2, 2, 0]).
- **Smallest repair:** in `ReducedRoot.expanded`, before `return root`:
  `if let record = root as? SolveRecord { return (expandedRecord(record, through: pre) as? Analysis) ?? root }`;
  and say in both doc comments which analyses are rebuilt (simplex, interior point, plain
  record) and that any other keeps the reduced shape. (An `AnySolutionAnalysis` could be
  rebuilt the same way through its public `init(_:engine:)`; no engine of the package has one.)
- **Test:** `ReviewMPR02Step5FindingTests.aRecordEnginesRootIsLeftInTheReducedShape`.

### B (low) — a forecast in Core that the group leaves false

- `Sources/ZTronLPCore/Model/Presolve.swift` line 473, doc of `Presolve.hasDualPostsolve`:
  "nothing in the package reads it yet (the search of MPR-02 will)". After the group the
  search still does not read it: `ReducedRoot` sets duals, reduced costs and rays to `nil`
  unconditionally and names the flag only in doc comments (BranchAndBound.swift 186, 198).
  Either read it (duals expanded through `expandDual` where it is `true`, which `.reduceMILP`
  never gives) or drop the parenthesis. Read; test added on the owner's rule:
  `ReviewMPR02Step5FindingTests.theDocOfHasDualPostsolveNoLongerPromisesTheSearchWillReadIt`
  reads `Presolve.swift` from the tree and is red while "(the search of MPR-02 will)" is there
  (run 2 in `review.log`).

## Checked and found sound

- **Dual sign into `expandBasis`.** The engine's record holds duals in the model's sense
  (`SimplexEngine.analysis(from:)` writes `flip * y`); `expandedSimplex` flips them back to the
  minimization form `expandBasis` takes. Correct. On the group's 50 models the duals change no
  expansion at all (0 of 68 reduced roots), so the group's tests cannot see this line. Pinned
  by `aForcingRowsDualDecidesTheExpandedBasis`: a forcing row (rule P3, M1 switched off) whose
  dual is attained by x1 with the right sign, by x0 with the wrong one, and not at all without
  duals; under min and max, both simplex methods; the expected basis (x1 basic, x0 at lower,
  F's logical nonbasic) is derived by hand.
- **`finalBasis` is the reduced root basis through `expandBasis(_:duals:primal:)`, and
  `root.primal` is `expandPrimal` of the reduced root point**, bit for bit, with
  `root.objectiveValue` the engine's: rebuilt independently on the 34 reduced models × 2
  methods (`finalBasisIsTheReducedRootBasisThroughExpandBasis`). The group's test counts basic
  columns only.
- **Index space with a column removed in the middle**, min and max: `root.primal[1]` is the
  fixed value, the objective at the expanded point is the root's (constant 10 included) to
  1e-9, `finalBasis` has n + m statuses, m basic, the removed column `.fixed`
  (`aColumnRemovedInTheMiddleKeepsItsPlace`).
- **Rays.** A pure LP whose reduced root is unbounded: `.boundsOnly` returns a root ray of 3
  values, `.reduce` returns `primalRay` and `dualRay` `nil` (they would be 2-value vectors of the
  reduced problem), status `.unbounded`, warning once (`anUnboundedRootKeepsNoRayOfTheReducedProblem`).
  No group test reaches an unbounded root under `.reduce`.
- **Default unchanged:** every new line runs under `if let reduction`, which is `nil` for
  `.boundsOnly` and for a presolve that found the model infeasible (read). The group's test of
  the default's counts and points is not touched by this step.
- **Nothing downstream reads the expanded analysis in the reduced space:** `rootAnalysis` goes
  to `finished` only; the cut loop and the tree read `rootResult` (read).
- **Root stopped at time limit 0:** both modes return a basis of n + m statuses, m basic
  (probe, run); the "left as it is" branch of `expandedSimplex` was not reached there.
- **Interior point on a model the presolve solves:** no `finalBasis` with `.reduce` — and none
  with `.boundsOnly` either (seeds 1, 4, 10; probe, run): not a regression of this step.
- **Warning:** appended once on both root paths, not under `.boundsOnly`, not after the
  fallback from a refused unbounded-column record (read; group test counts it).

## Mutants (one line each, run against `ReducedSearchTests` and this file)

| Mutant | Group's tests | This file |
|---|---|---|
| M1 `let flip: Double = 1` (no flip of the duals) | pass (survives) | killed (`aForcingRowsDualDecidesTheExpandedBasis`) |
| M2 `duals: []` into `expandBasis` | pass (survives) | killed (same) |
| M3 keep `primalRay: root.primalRay, dualRay: root.dualRay` | pass (survives) | killed (`anUnboundedRootKeepsNoRayOfTheReducedProblem`) |
| M4 drop the re-measure of `violation` (keep the engine's, on the reduced problem) | pass (survives) | **survives** |

M4: only interior-point roots carry a violation (the simplex node engine's record has none);
on the 12 interior-point roots of the group the reduced and the expanded violation are equal
(both 0), and I built no model where they differ. What a user can see from it: a
`root.violation` measured on the presolved problem; small.

## Not checked

- An interior-point root with a crossover was not rebuilt independently (only counted, as the
  group's test does); `expandedInterior` was read.
- A third-party engine with an analysis type of its own (not `SolveRecord`), `AnySolutionAnalysis`,
  and `Conditioned`/`Portfolio` wrapping a `.reduce` search were not run.
- No model where M4 matters; no release run; no whole-target run.
