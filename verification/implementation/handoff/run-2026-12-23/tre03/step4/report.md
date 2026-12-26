# TRE-03.4, review of the step (model claude-opus-5-6)

Line numbers: `Sources/ZTronLPBranchAndBound/TreeSearch.swift` of the tree (same as kits 4 to 6).
Last run: `swift test --skip-build --filter ReviewTRE03Step4` on the clean tree, `review.log`: 16 tests,
5 red (the findings), 11 green. The group's tests, `--filter 'DualProofCutoffTests|withDualProofsOffNothingChangesByOneBit'`,
`group.log`: 22 of 22 green, the fingerprint test of the option off among them.

## Findings
No critical, no high.

Medium (false sentences in comments; all RAN, tests that read the source)
1. Lines 426-429, `theCommentOfThePassDoesNotSayThatEveryPooledRowHoldsAtEveryFeasiblePoint`: "A pooled row
   holds at every feasible point of the search, so what it excludes of the node's box holds no feasible point".
   The step let the cutoff rows into the pass and left the sentence; it is false for them. The next paragraph
   says the right thing. Repair: "A row that does not read the cutoff holds at ...".
2. Lines 429-432 and the comment at the top of `solveAndExpand` ("it hands the tree the cutoff under which
   the global bounds were written"), `theCommentsOfAClosedNodeNameBothCutoffs`: it is now the lower of that and
   of `proofCutoff`. Repair: name both.

Low
3. `WorkerScratch.proofCutoff` and the paragraph "A row that reads the cutoff",
   `theCommentsOfTheHandOverNameTheObjectiveStep` (RAN): "hands the tree this cutoff and not +inf"; under an
   objective step nothing is handed over (`handedOver`, and the author's own test). Repair: one clause.
4. `searchesThatReadCutoffRowsReachTheOptimum`, `theSearchesOfTheStepAssertThatACutoffRowClosedANode` (RAN):
   the number of nodes closed by a cutoff row is printed, not asserted, and the claimed bound is not looked at.
   Green with the rows never read (mutant 4) and with +inf handed over (mutant 1). The row's own test catches
   both, hence low. Repair: `#expect(closed > 0)` and `provenBound <= optimum`.

Seen beside, older code, not this step's (would be graded by its owner)
5. `solveAndExpand`, case `.cutoff`, `pruned: checked`: `aSearchAtAWideGapEndsWithAProof` (RAN, option OFF, on
   the test rig): `knapsacks(17)`, gap 0.5 relative and 1 absolute: complete, incumbent -2 = the optimum, bound
   -3.0000000000000018 where the cutoff is -3, so `boundWithinGap` is false; `BranchAndBound` maps that to
   `.feasible(.searchExhausted)` (read, not run through `BranchAndBound`). The same with every option.
Already held by failing tests of TRE-02: the theorem names `R2b_...`, `R5_tighten`, `R2c` in the comment of
`propagateNode`; the public comment of `SearchOptions.dualProofs` ("No code stands behind this flag").

## The row
| Clause | |
|---|---|
| reads a cutoff row through `atLeastForm(cutoff: currentCutoff())` | met |
| each time it runs | met: per row and per pass, the atomic is read again |
| skipped while there is no incumbent | met (without the guard the constant is -inf and `tightenExtra` says nothing: equivalent) |
| `theCutoffRowTightensWithTheIncumbent`: open at 12, closed at 10, skipped at infinity | met, at 12.0001 and just below 10 |
| not in the row: the cutoff handed over | `R4e_close`, `R4e_tighten` |
Theorem names in the step's lines (R4e_close, R4e_tighten, R6a_row_at_any_cutoff, R7a_later_cutoff): all exist.

## The mathematics (by hand)
- Row made at U1 read at U2: d.x <= U2 - rho follows from c.x + c0 >= rho + d.x for any U2; U1 plays no part, so
  this also holds where the cutoff is not monotone (a relative gap above 1).
- Closing: every point of the node has value > U, so U is a bound and +inf is not. The lowest U read in the pass
  bounds all of them; `process` takes the minimum with the LP's own bounds, so children and answers keep theirs.
- Another row (pool, matrix) closing on a bound a cutoff row moved: covered, `cutoffRead` is set by the trail, and
  `setBounds` never changes a bound without a trail entry (read).
- Kept bounds reach children and `keepProof`/`keepCutoffProof`: rows stay valid (no box in rho), the part cut
  off is handed over by the node that cut it, once. A `.limit` retry restarts from the node's own bounds: safe.
- End of search: U is the same expression as `SearchTree.cutoff`, so "handed U, incumbent unchanged" is within the
  gap without a second rounding; a later incumbent lowers the cutoff below U.
- Objective step: a value above U lies at or above the incumbent on the lattice; nothing to hand over.
- Option off: `propagateNode` is not entered, `proofCutoff` stays +inf; with `nodePropagation` alone `cutoffRead`
  stays +inf. No path differs.
- A stop or failure throws before the hand-over: the node returns whole through `abandon`.
- Several workers: a pass that reads two cutoffs keeps the lower. Handing over U3 below the node's own bound is
  possible then (a later incumbent): weaker than known, never false, and within the gap of that incumbent.

## Open choice 5
Keep it: without it a false proof is possible (`aBetterPointInANodeACutoffRowClosedStaysUnderTheBoundOfTheTree`:
incumbent 10, a point worth 7 in the closed node, the tree must end at the bound 5).
No test of an earlier group is changed in this step's diff.

## Confirmed by tests
- 24 models, both settings, 3 gaps, 12 passes each: 786 closings, 158 tightenings, 1,366 enumerated feasible
  points taken, all at or above the cutoff handed over, 25 of them better than the incumbent; nothing taken where
  none is handed over; 276 passes without an incumbent.
- 376 whole searches at gaps 1e-9, 1e-4, 0.25, 0.5, pool filled first: 94 nodes closed with a cutoff row, no
  bound above the enumeration's optimum. 26 closings more under a step of 1.
- 20 mixed models, dual and primal node engine, one and three workers, gaps 1e-9 and 0.25: right, no status worse
  than without `dualProofs`. 8 maximizations.
- Cost of a pass over 1,000 rows of 40 columns, debug: 0.139 s reading the cutoff, 0.148 s not: no difference seen.

## Mutants (one build, chosen by an environment variable; `mutant0.log` is none)
| | the row's test | `searchesThat...` | mine |
|---|---|---|---|
| 1 `process` hands over nothing | red | green | red (`theHandOverOfOneNode...`) |
| 2 `process` does not reset `proofCutoff` | green | green | red (same test) |
| 3 only a closing row counts, not a moved bound | red | green | red (4 tests) |
| 4 cutoff rows never read | red | green | red (7 tests) |
Mutant 2 survives the author's tests: it only weakens bounds; my test holds it now. The whole searches do not
see mutant 1 by themselves. `aBetterPoint...` was written after the mutant run and was not run against mutant 1.
In `mutant*.log`, 2 issues of `aSearchNeverClaims...` are finding 5; the test now compares with the option off.

## Not checked
Interior-point node engine; a release build; large models; cut rows in the searched problem; `presolve: .reduce`;
two cutoffs within one pass (read only); the lock was held 19 minutes once (a build of 6.5 minutes, then the clean one).
