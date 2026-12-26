# Brief: the default search gives up on a point the checker accepts (third repair pass of the search)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state of
2026-12-23, 14:50 UTC: everything of the run so far, among it the final check of §13.4
with its repair (`FinalCheck.swift`), two repair passes of the search (the second of an
hour ago: a refused leaf is closed with its bound kept; reduced-cost fixing from a bound
that is not whole), the repair of the doubleton equations in the presolve.

- PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (synced to that
  state a minute ago: **it needs one build**), S =
  `/private/tmp/claude-501/s/149215044765/scratchpad/rep-search3` (`S/base` = PKG now).
  The finding tests are ALREADY in PKG (step (1) of the rules is then: build, run them,
  keep the red names).
- Read: the report of the pass before you,
  `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre1b/authors/report.md` (what
  an unresolved leaf is now, its decision on `.feasible(searchExhausted)`, its new
  findings, its line ranges in `TreeSearch.swift` and `SearchTree.swift`); the report of
  the final check's repair,
  `R/verification/implementation/handoff/run-2026-12-23/rep-def04b/REPORT.md` (what the
  final check accepts and why; findings 4 and 5 of its list are yours);
  `R/verification/lean/FinalCheckAcceptance.lean` (header: a side the package's test
  accepts is one the independent checker of §13.4 accepts);
  `R/SPECIFICATION-v0.2.md` §13.4 (line 5928) and §13.17 items 75 and 80 (f), (h)
  (grep `^75\. `, `^80\. `).
- Whole targets for "what must not move": of `ZTronLPBranchAndBoundTests` the filter
  `SearchRepair|NodePropagationTests|FinalCheck|DoubletonRepairFindingSearch|ReviewTRE01Step|GroupReviewSound|SearchEndsFinding|NodeFixingFinding|ReviewDEF04Step9|ReviewSPX01GroupSearch|SimplexOlderFinding|ReviewUNB01Step2|IncumbentViolation|DefenseRecord|RootPointLength|EngineStub`
  (the whole target takes too long today; the failing names of most of that filter on
  this state are in
  `R/verification/implementation/handoff/run-2026-12-23/filter-rep-tre1b-names.txt`,
  27 names, each accounted for in the session's ledger), and `ZTronLPOptimizerTests`.
  Finding file for what you meet: `Tests/ZTronLPBranchAndBoundTests/SearchRepair3FindingTests.swift`.
- **Another group (TRE-03, six kits not yet applied) changes `TreeSearch.swift` and
  `SearchTree.swift` in another copy; your work is merged with it line by line.** Small
  contiguous hunks; list the line ranges of every hunk per file in the report.

**The owner's two rules decide the direction.** (1) A defense must not refuse a healthy
case: it is weakened by the measured error instead. (2) A wrong answer must not leave as
right. The specification's judge of "healthy" is the independent checker of §13.4 (bounds
and rows to 1e-6·max(1, |side|), integrality to 1e-6, the objective to 1e-6 relative);
`FinalCheck.isAcceptedByTheChecker` is the package's own test of it, with a margin proved
in `FinalCheckAcceptance.lean`.

## Finding A (high, the DEFAULT search; older than the final check)

`aLeafTheCheckerAcceptsIsNotAFailureOfTheSearch`
(`FinalCheckRepairFindingTests.swift`): a node point whose integer columns are whole
becomes the incumbent by `IncumbentRule.admits` alone, an absolute tolerance; a point it
refuses, refused again after the node's whole solve, used to end the search as a
numerical failure and since an hour ago closes the leaf as unresolved. In model 50 the
root's point, which is the optimum, misses a side of 33,448 by 2.5e-7, where the rule
allows 1.8e-7 and the checker 0.033; in model 782 a side of 7,708,348 by 6.7e-5 (1.7e-5
and 7.7). Of 1,000 random mixed models over many decades two end so at the root and 136
(dual engine) and 489 (primal) at a node; HiGHS solves the models of the test, and its
values are the test's references.

**The session's decision, taken alone (the owner is away; it is the decision of §13.17
item 80 (f) for the final check, carried to the tree):** before the tree gives up on a
leaf (the place where it is closed as unresolved today), it takes the leaf's point as an
incumbent if its integer columns are whole and the final check accepts it
(`FinalCheck.isAcceptedByTheChecker` on the problem as given, the same test the answer
meets at the end, so that what the tree takes the final check does not throw out), with
an event in the record of defenses that says so and by how much the point misses the
rule. Only there: a point `IncumbentRule.admits` takes goes the way it went, and every
search that met no unresolved leaf stays bit for bit what it was (show it: the 9,730
searches of the pass before you, or its pinned 300, identical in every number). A leaf
whose point the checker does not accept stays unresolved, as the pass before you built
it. Where the point is taken, the leaf is resolved like any leaf with an incumbent; say
exactly what bound the tree gets for it and why the final status is right (the proof of
optimality is over the relaxations; the point is one the specification's judge accepts).

Two tests of the passes before you speak about this place and must be read again with
your change: `oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure` (asks `.optimal`; red
by decision, its twin `theSearchGoesOnPastARefusedLeaf` green) and
`aLeafRefusedAfterItsWholeSolveIsStillAFailure` (red by decision, twin
`aLeafRefusedAfterItsWholeSolveIsClosedWithItsBoundKept`). Say for each seed what the
search returns now, whether the leaf's point is one the checker accepts, and whether the
answer agrees with HiGHS within the gap. No test is edited to fit; a twin whose
expectation your change makes wrong is proved wrong, left as it is, and gets a twin.

## Finding B (high, the DEFAULT search)

`aModelOfThreeRowsIsSolvedToTheEnd` (`DoubletonRepairFindingSearchTests.swift`; red at
its three settings on this state): three rows, five columns, one integer, coefficients
from 1e-7 to 1e6, right-hand sides of 7.5e9; the relaxation's optimum −2.4714285714 is
whole in the integer column and admitted by `IncumbentRule` (the test's premise, with
the point of `Simplex(.dual, presolve: false)`); `BranchAndBound()` ends
`.feasible(searchExhausted)` with 0.0 after one node. 16 of 200 such models (what mode
`.reduceMILP` leaves of chains of twenty equations) end so.

**Find the cause first** (the root's own point against the rule and against the
checker; what the search's root solve does differently from the premise's solve:
`presolve: .boundsOnly`, scaling, the engine's tolerances on rows of 7.5e9; whether the
root is an unresolved leaf of finding A's kind or something else). If it is finding A's
case, A's repair must turn it green and you say so with the numbers; if not, repair it
as its own kit under the two rules above.

## With them (cheap, the same place; the session's choice)

- C, medium, `aNodeDroppedAsUnboundedLeavesTheAnswerUnproven`
  (`SearchRepairFindingTests.swift`): a node LP that claims `.unbounded` is dropped
  without handing over its bound, so the search can answer `.optimal` with 1 where the
  optimum is 0.75 (reached with a scripted engine). Hand the node's bound over.
- D, medium, `aPureLPSearchedReducedIsNotRefusedByTheOlderGuard`
  (`FinalCheckRepairFindingTests.swift`): with `presolve: .reduce` a pure LP has an older
  guard in front of the final check, `admits` alone on the expanded point; it refuses 16
  of 2,000 random LPs, 14 of them accepted by the checker. The same rule as A: the guard
  takes what the final check accepts.
- E, low, `theStopReasonNamesTheUnresolvedLeaf`: the doc of
  `StopReason.searchExhausted` names this cause (a sentence).
- F, **two pins that are red on this state only** (the simplex repair of this morning
  and the search repairs met in the checkout; neither lane saw both):
  `theSearchesOfTheSmallModelsAreThoseBeforeTheGroup`
  (`ReviewSPX01GroupSearchTests.swift`: 15,840 nodes for the pinned 15,826, the digest,
  and `notOptimal == knownFailures`) and `theLargerIllConditionedSearchesHoldNoFalseCutoff`
  (`SimplexOlderFindingTests.swift`: its counts hold, 0 false cutoffs and 0 wrongly
  infeasible; the digest of the others moved). Before you change anything: find which
  searches differ from the pinned lines and show for each that its answer is right
  (status and objective against the reference the test holds, or HiGHS 1.16.1, which is
  on this machine); say which models joined or left the list of known failures and why.
  Then, after your repairs, re-read each pin in place with the old value in a comment
  and the reason beside it. A search whose answer is wrong is a finding, not a pin.

## Left open (do not repair; their tests stay red)

`theReportedObjectiveIsOneTheCheckerAccepts` (reporting the compensated sum would move
the last place of every reported objective and with it every pin: the owner's);
`aModelWithAnAdmittedPointIsNotInfeasibleWithPropagation` (item 75 (h), low);
`theSearchForAPointFindsThePointOfAFeasibleModel` (item 69); the sentences and the cost
findings of the TRE-01 reviews.

## Kits

`REP-accept-leaf` (A; B if it is A's case), `REP-three-rows` (B, if it is its own),
`REP-small` (C, D, E), `REP-pins` (F), then `REP-final3` holding all. After
`REP-final3`: the filter above and `ZTronLPOptimizerTests` against before, every red
name accounted for; the count on the 1,000 random mixed models of the final check's
repair (its probe is in `/private/tmp/claude-501/s/149215044765/scratchpad/rep-def04b/authors/scratch/`):
how many searches ended unresolved or as a failure before and after, how many of the
moved ones agree with the reference, and none that was `.optimal` before has another
value now.
