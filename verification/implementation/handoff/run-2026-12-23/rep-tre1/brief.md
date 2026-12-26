# Brief: repairs in the search, group TRE-01 and the older code beside it

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief.

- PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (warm debug build),
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre1`.
- Read: `R/SPECIFICATION-v0.2.md` §13.17 item 75 (all of it) and item 79 (h); the six
  reports `R/verification/implementation/handoff/review-tre-01/step<k>-report.md` (4, 6 and
  1 first); `R/verification/lean/NodePropagation.lean` (N5: reduced-cost fixing is valid
  from ANY multipliers through the weak-duality bound of THE SAME multipliers; where the
  claims stop); design §8.8 of the specification; NOTES.md on the search.
- Test files to bring in (target `ZTronLPBranchAndBoundTests`): the six
  `review-tre-01/tests/ReviewTRE01Step<k>Tests.swift`. Already in PKG:
  `NodeFixingFindingTests.swift`, `SearchEndsFindingTests.swift`,
  `NodePropagationFindingTests.swift`. Expected red before you (from the reviews): step 1:
  3, step 2: 1, step 3: 2, step 4: 4, step 5: 2, step 6: 3; say where you count otherwise.
- Whole targets before and after: `--filter ZTronLPBranchAndBoundTests` (about 230 names
  fail on purpose) and `--filter ZTronLPOptimizerTests`.
- Your files: `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `BranchAndBound.swift`,
  `NodeLPStrategy.swift`, the target's `Constants.swift`. `SearchTree.swift` is shared
  with another lane: edit it only where a repair cannot live elsewhere, and list those
  lines. **Not yours** (another agent repairs them now): `DualProofPool.swift`,
  `Sources/ZTronLPCore/Model/Propagation.swift`. New finding tests go into
  `Tests/ZTronLPBranchAndBoundTests/SearchRepairFindingTests.swift`.

## The findings, in this order (one kit each: `REP-75a`, `REP-75b`, `REP-75c`, `REP-75d`, `REP-79h`)

1. **75 (a), critical, new code, `SearchOptions.nodePropagation` on.** `rootFixings` reads
   the engine's reduced costs while the bound it checks comes from multipliers with the
   wrong-signed ones set to zero. Test `theGlobalFixingReadsTheReducedCostsOfTheCheckedBound`
   (step 4). The reviewer's mutant repair: add the dropped terms back to the root's reduced
   costs; the proved form is: reduced costs d = c − Aᵀy and bound ρ from the same y. Build
   the proved form.
2. **75 (b), high, OLDER code, every option off.** The node rule `applyReducedCostFixing`
   measures from the reported objective: `.optimal` −0.2140 for an optimum of −0.2280010725
   with `Simplex(.primal, scaling: .none)`. Tests: `NodeFixingFindingTests` (1 red, 1 green)
   and step 4's `theFixingAtTheNodesKeepsTheOptimumWithTheOptionOff`. This is the default
   search's code: expect pins to move; every moved objective or status needs the
   independent reference.
3. **75 (c), high, the DEFAULT search.** `BranchAndBound()` ends `.numericalFailure` on a
   4-column model: a node LP ends 2e-7 past a row, inside the engine's scaled tolerance and
   outside the incumbent rule's; a whole solve is refined, a node solve is not. Test
   `aBoundWrittenWithSevenDecimalsDoesNotEndTheDefaultSearchInAFailure` (step 6). **Decided
   for the absent owner: repair the node solve** (the smallest repair the reviewer saw: one
   whole, refined solve of the refused node before `SearchFailure.unresolvedPoint` is
   thrown; 30 of 30 in the review). Not: dropping the continuous half of row TRE-01.6. The
   author's F1 tests in `NodePropagationFindingTests` (models 27, 57) have this cause: say
   what they do after the repair, and how many node solves are paid twice on the 300-model
   families the reviews used (the cost in numbers).
4. **75 (d), high, option on.** The search behind an unbounded root inherits the option: 4
   of 137 unbounded models answer `.infeasibleOrUnbounded`. Test
   `anUnboundedModelStaysUnboundedWithPropagation` (step 1). If repair 3 turns it green, say
   so and add nothing; otherwise repair it where it is.
5. **79 (h), high (graded by the session), older code, every option off.** A search on three
   binaries with `branching: .mostFractional, heuristics: .none` does not end: it branches
   again on a column already fixed (2,000 nodes, `.noSolution(stoppedBy: .nodeLimit)`).
   Test `SearchEndsFindingTests` (1 red, 1 green).

The medium and low points of item 75 (e): repair only a false doc sentence in a function
you edit anyway; leave the rest red and say so. Item 75 (h) ("for the group review": 3 of
250 pure integer models from `.optimal` to `.infeasible` with the option on, no presolve):
if you can write its bare failing test in ten minutes, write it (kit `REP-75h-test`), no
repair.
