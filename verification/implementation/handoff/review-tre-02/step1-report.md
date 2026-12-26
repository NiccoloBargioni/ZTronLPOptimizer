# Review of step TRE-02.1 (the infeasibility ray of a node LP)

Reviewer: claude-opus-5-6. Tree: `step1/tree`. Test file:
`Tests/ZTronLPBranchAndBoundTests/ReviewTRE02Step1Tests.swift` (`ReviewTRE02Step1FindingTests`: 3 red;
`ReviewTRE02Step1ConfirmationTests`: 9 green), output in `review.log`; 3.6 s of tests in debug.
It uses only names that also exist in `kits/TRE-02.8` (`NodePropagationTests.problem`, `DualProofTests.cycle`, `.model`,
`.up`); it was compiled in the step 1 tree only.

## Findings

No critical, no high.

**1 (medium, RAN). `InteriorPoint` as node engine reports no ray, no doc says so, and the requirement's doc says the opposite.**
`NodeLPStrategy.swift:139-141`: `nil` is "for an engine that has none to give". `InteriorPoint` solves every node with a
dual simplex engine (`InteriorPointNodeWorker.engine`), and that engine holds a ray that passes the check
(green: `theDualSimplexUnderInteriorPointHasTheRay`). With it `dualProofs` can keep no row, silently, also in the
sources of kit 8 (read: no `infeasibilityRay` in its `InteriorPoint` extension). The row names `Simplex` only, so this is not a broken
promise of the row; the author lists it as open choice 1e, in the report and not in the code.
Red: `interiorPointReportsTheRayItsNodeEngineHas`.
Smallest repair: in `extension InteriorPoint`, `infeasibilityRay(_ w:)` with the two lines of `Simplex`, on
`w.engine.lastOutcome`; or, if the choice stands, one sentence in the requirement's doc and in that of `SearchOptions.dualProofs`.

**2 (low, RAN). Rays are lost on rows of very different scales, by rounding alone.**
The author's 1d ("the ray can fail the check"; "none found") does happen. A multiplier of rounding size on a side the row
does not have is negligible in the scaled space; the row's factor (`unscaleDual`) lifts it above 1e-9 of the largest,
and `farkasCheck` refuses the whole ray. Dual method, defaults, 30 rows by 30 columns, rows scaled by 10^-6 to 10^6: 9 of 83 rays fail.
All 9 pass once the multipliers on missing sides are set to zero (green: `theRaysThatFailPassWithoutTheirRounding`).
Failing rays by spread (rows by 10^-s to 10^s, both methods, sizes 10x12, 30x30, 60x60): none for s = 0, 2, 3; 0.4 to 2.6 % for
s = 4; 0.5 to 12 % for s = 6. It costs rows, never a wrong one: the caller counts it.
Red: `everyRayPassesTheCheckOnRowsOfVeryDifferentScales`.
Smallest repair: where the certificate is accepted (`SimplexEngine+Driver.swift`, `certifyInfeasibility`), set to zero in
`lastDualRay` the multipliers that check read as zero, before the ray is unscaled. The claim proved is the same one: the check already leaves them out.

**3 (low, RAN). "In that problem's own units" is false for a problem handed over with scale factors.**
`NodeLPStrategy.swift:134-136` and `:293-294`. For `lp.scaling != nil` the engine reports in the space before those
factors (`SimplexEngine.init`'s doc says so), and the ray fails the check on the problem handed over. The same holds for x and the
reduced costs of such a worker, before this step; no source of the search builds such a problem. A doc matter.
Red: `theRayIsInTheUnitsOfTheProblemHandedOver`.
Smallest repair: "(for a problem without scale factors of its own)" in both docs.

**Test gap (low, RAN; closed by a green test, so no red one).** `anInfeasibleNodeLPReportsItsRay` stays green when a run that ends at the
cutoff, at a limit, stopped or in a failure does not store its outcome, so that the ray of an EARLIER node comes back
(mutant 5). The doc claims `nil` for these ends; the author's report says only the optimum is tested.
`noOtherEndLeavesTheRayOfAnEarlierNode` goes red on it. Step 6 asks after `.infeasible` only, so nothing depends on it today.

## Whose ray is it: sound

- Read: `run` clears `lastDualRay` before `prepare`; every path that returns goes through `conclude`, which stores
  `lastOutcome`; `makeOutcome` hands out a ray for `.infeasible` alone; dual phase 1, the refinement pass and the second opinion
  clear it again. A thrown `SolverError` would leave the earlier outcome in place, but `EngineFailure` has one case, which `run`
  catches, so I found no way to reach that throw; the search does not ask after a throw.
- RAN, both methods, one kept worker: two unrelated infeasible cores, six turns: each ray leans on its own core's rows
  only (`eachRayIsOfItsOwnNode`). `nil` before the first run and after a cutoff (dual), a limit, a stop, a numerical
  failure, an optimum and crossed bounds, each straight after an infeasible node. After a refused first ray, the second
  method's ray comes back and passes. A probe is a run too: the ray after it is the probe's.
- The search has no fallback engine for a node: a retry is a new `solveNode` on the same worker (read).

## Shape, scaling, signs: sound

26 models of the group's family, 48 random node LPs each on one kept worker (784 to 824 hot starts per configuration); each
ray's row checked at every enumerated feasible point.

| node engine | infeasible | rays that pass | points checked | worst relative miss |
|---|---|---|---|---|
| dual, default | 363 | 363 | 3,284 | 5e-17 |
| primal, default | 387 | 387 | 3,538 | 7e-17 |
| dual, no scaling | 362 | 362 | 3,273 | 9e-17 |
| primal, no scaling | 388 | 388 | 3,543 | 7e-17 |
| dual, perturbation always | 388 | 388 | 3,535 | 6e-17 |
| primal, perturbation always | 387 | 387 | 3,538 | 7e-17 |
| dual, two rows appended, maximization | 197 | 197 | 2,096 | 1e-16 |
| primal, the same | 202 | 202 | 2,108 | 8e-17 |

- Whole searches (default heuristics, probes on the same worker), every ray read right after `solveNode`: dual 28 of 28,
  primal 27 of 27, dual with cuts 11 of 11, dual with 4 threads 22 of 22 (this count moves from run to run); every optimum is the enumeration's.
- Perturbed or true problem: `certifyInfeasibility` checks against the true bounds, and a ray does not read the costs (read); 775 of
  775 pass with perturbation always on (RAN).

## With the option off: sound

- Read: the only source change is the requirement, its default and `Simplex`'s method (`diff` against `base/Sources`); nothing calls it in this step.
- `withDualProofsOffNothingChangesByOneBit` is green here (84 searches). It covers the dual simplex, default heuristics and
  presolve, one worker, `.none` and `nodePropagation`. It does not cover the primal simplex, `InteriorPoint`, cuts,
  `presolve: .reduce`, several workers, or a model with infeasible status. That matters from step 6 on, not here.

## Mutants (one build, chosen by an environment variable)

| mutant | group's tests | mine |
|---|---|---|
| 1 ray after any outcome, not cleared | red (8 issues) | red |
| 2 sign flipped | red (8) | red |
| 3 scaling left in | red (4) | red |
| 4 `run` does not clear the ray | red (4, crossed bounds) | red |
| 5 outcome not stored after cutoff, limit, stop, failure | **green** | red |

## A note for steps 6 and 8 (not a finding of this step)

With cuts, one ray's row missed a feasible point of the model AS GIVEN by 0.6 % of its size. The searched problem's box did not
hold that point (2 of the model's 4 points were outside it), and the row violated was a cut. My reading: the
default presolve `.boundsOnly` also fixes dominated columns through their bounds, and cuts are derived inside that box. The optimum was right, and
the row holds at every point of the searched box. So "every feasible point" means the feasible points of the searched problem; a test
that enumerates the given model with cuts on would go red without a fault.

## Sources

Restored: `cmp` of `NodeLPStrategy.swift` against `scratch/` is clean, `Sources` differs from `base/Sources` in that file only (I had also
mutated `SimplexEngine.swift` and `SimplexEngine+Driver.swift`), and `review.log` is from the restored tree. `backup/` holds my copies of those two;
`probe*.log` and `mut*.log` are my runs. No job left running.

## Not checked

- Rays on large or corpus models; the cost of unscaling a ray per infeasible node.
- Degenerate long runs (stall perturbation, sparse factorization above the dense limit) at the nodes.
- `InteriorPoint` in a whole search; custom engines; `nodePropagation` together with this reading of rays (a probe with cuts had no infeasible node LP).
- The fingerprint against a build of `base`: compared by reading the diff, not by building.
- Finding 2 with columns of different scales as well at sizes above 10x12.
- The author's four known findings: nothing in this step uses a row, so I have no number for them.
