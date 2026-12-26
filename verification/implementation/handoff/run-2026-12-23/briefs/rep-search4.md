# Brief: the fourth repair pass of the search (a finite bound for a model that has none; `.optimal` on a point only the wider rule admits; what the review of group TRE-01 found in older code)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started (everything of the run of 2026-12-23: three repair passes of
the search, the final check of §13.4, group DEF-01 with its repair, the verdict rules).

- PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (synced a minute ago:
  **it needs one whole build**), S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-search4`
  (`S/base` = PKG now). The finding tests are ALREADY in PKG: build, run them, keep the red
  names before you change a line.
- **Machine rules of today (the owner's word, three times): every `swift` command goes
  between `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take search4`
  and `… release search4`** (take waits; never build outside it; release at once after the
  command; debug builds only; at most 8 builds in all). HiGHS (`/opt/homebrew/bin/highs`)
  only after `cd` into `S/authors/scratch` (it writes `Highs.log` into the folder it is
  run from). No sub-agents. No downloads; never call `lean`, `lake` or `elan` (the binary
  is `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean`, no Mathlib).
- Read first: `R/verification/implementation/handoff/run-2026-12-23/grp-tre01/report.md`
  (the review of the whole group TRE-01: F1, F2, F3, its section 5 on the third pass's
  decisions, section 9 on what is owed); `R/verification/implementation/handoff/run-2026-12-23/rep-search3/REPORT.md`
  (the pass before you: the leaf rule, `pointRulesDisagreed`, its line ranges);
  `R/verification/implementation/handoff/run-2026-12-23/rep-def01/REPORT.md` (the part on
  `supportcase35`, the exact ray check in whole numbers, and its follow-up on
  `unverifiedRootRay`); `R/verification/lean/ThinRays.lean` (header);
  `R/SPECIFICATION-v0.2.md` §13.17 items 75, 83, 84 (grep `^75\. `, `^83\. `, `^84\. `).

## The findings, in the order to repair them

**A. Critical: the default search gives a finite bound to a model that has none.**
`Tests/ZTronLPBranchAndBoundTests/ThinFallSearchFindingTests.swift`:
`aModelThatFallsForEverIsNotGivenABound`, `aModelWhoseFallNoEngineSeesIsNotGivenABound`
(the third test there, `theThinFallsAreAWithdrawnClaimAgain`, is an older test that holds
the behaviour of before and has a twin: leave it). HiGHS calls these relaxations
unbounded. Beside it: an integer model with such a root still ends
`.infeasibleOrUnbounded` because `BranchAndBound.unverifiedRootRay`
(`BranchAndBound.swift` near 636 and 1181) asks `rayCheck` again where the engine has
already proved its ray exactly (the DEF-01 repair's exact check in whole numbers:
use what it exposes, do not build a second proof). Wanted: where the root's relaxation is
unbounded with a proved ray, the search says what §13 says for it (the path of group
UNB-01 for integer models, `.unbounded` for an LP), and never a finite bound. Not
wanted: a claim of "unbounded" without a proof (`aDirectionThatARowStopsIsStillRefused`
and `theLoopThatRisesKeepsItsOptimum` of the DEF-01 repair must stay green).

**B. Critical, new since the third pass: `.optimal` on a leaf point that only the
checker's rule admits.** The review's family `cancel`: cancel-34 answers `.optimal` 12.48
in all six configurations where HiGHS has 21.46 at both tolerances; cancel-128 (primal)
8.93 against 29.93 (the review's section 1, F1, and section 9: **no test exists; write it
first, red**, from the review's generator in its test file
`Tests/ZTronLPBranchAndBoundTests/ReviewTRE01GroupTests.swift` or its scratch folder
`/private/tmp/claude-501/s/149215044765/scratchpad/grp/tre01/scratch`). The reason is
plain: a point admitted only by the wider rule (§13.4's checker) is a point to return,
and it proves nothing about leaves that were closed by the narrower rule
(`IncumbentRule.admits`), so the word `.optimal` is not proved beside it. Direction (the
session's, yours to better with a reason): **keep the point, weaken the word**: an answer
whose incumbent was admitted by the wider rule only is `.feasible` with the bound of
today and a stop reason that says so, unless the search can show that no leaf was closed
by the narrower rule where the wider one admits a better point. Do NOT go back to
refusing the point (the owner: a defense must not refuse a healthy case; the third pass's
tests `aLeafTheCheckerAcceptsIsNotAFailureOfTheSearch` and the others it turned green
stay green). The review's tests `anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits`
(7 cases) and `aBoundAndASideAHairOffWholeAreReadTwoWaysInOneAnswer` say which cases
carry the event; say for each which this repair turns green.

**C. The older part of the same finding (28 of the review's 39 answers): measure, then
repair only what one rule decides.** 22 come from a node engine's "infeasible" that
closes a node where `IncumbentRule.admits` admits a point, 6 from the presolve's bound
tightening at the root; two `.optimal` values for one model by the node engine alone
(778 with every default: primal 10.7202093469, dual 4.6926390904). The owner's standing
rule for such picks: HiGHS is the reference. So first a table in your report, for the
review's ten models and 778 and 155: HiGHS at its default tolerances and at 1e-9, the
package with every default (primal and dual node engine). Then: where one decision of
the package uses a tolerance that contradicts another decision of the same answer and a
change of WHICH tolerance that one decision uses makes the answers agree with each other
and with HiGHS's, make it, with the review's test
`oneModelHasOneOptimumWhicheverEngineSolvesItsNodes` as the red test; the five families
with nothing on an edge must keep every answer (the review: 11,200 of 11,200 are
HiGHS's; run a sample of at least 200 a family before and after). Where it would take a
new mechanism, **do not build it**: leave the tests red and write what you measured, for
the owner (which reading `.optimal` promises is the owner's question).

**D. High, older code: the default search fails on a model of 6 columns and 5 rows**
(`theRootLPOfASmallBadlyScaledModelFinishes`: "the root LP did not finish within its
iteration limit", entries from 0.0008 to 7.4 million; HiGHS solves it at both
tolerances). Find the cause. **If the repair is in `Sources/ZTronLPSimplex`, make it a
kit of its own (`REP-root`), smallest possible, and say so first in your report:**
another agent is repairing a regression in `Simplex.swift` and
`SimplexEngine+Driver.swift` at this hour, and your kit will be merged three-way.

**E. Medium, as far as the eight builds go, in this order:**
`aPureLPWhoseSecondSolveIsStoppedByTheClockAnswersWithTheStop` (F3 of the review; the
green test `FinalCheckRootTests.aWholeSolveThatIsNoBetterLeavesTheFailure` holds today's
answer: leave it unedited, give it a twin if it turns red);
`aSearchThatDroppedItsNodesIsNotInfeasible` and
`theDefaultSolveKeepsTheOptimumBehindTwoSlackColumns` (`SearchRepair3FindingTests.swift`);
`theSearchsUnboundedAnswerToAnLPHasAPointToCheck`
(`Tests/ZTronLPOptimizerTests/PortfolioRepairFindingTests.swift`);
`aDroppedRootLeavesTheAdmissiblePointsOfTheReducedProblemUnsearched`
(`ReviewMPR02GroupTests.swift`); `aSearchAtAWideGapEndsWithAProof`. A medium you do not
reach stays red: name it.

## What must not move

- The search filter of the afternoon: the names red before you are in
  `R/verification/implementation/handoff/run-2026-12-23/filter-after-def01-names.txt` (33;
  `noNodeIsCutOffBelowItsCutoff` among them is the other agent's regression, not yours;
  `searchesWithAnUnresolvedLeafAgree` is red now and then by the order of the threads).
  The filter itself: line 27 of `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/rep-search3.md`.
  Run it before and after; explain every name that moves.
- The pins of the search (`deterministic` answers) may be re-read in place, the old value
  in a comment, once every moved answer is shown right (HiGHS or the planted optimum).
- No public declaration added, renamed or removed without saying so first in the report
  (`pointRulesDisagreed` is the owner's to accept or rename: leave its name).

## Final message (at most 40 lines)

Model id; per letter A to E: cause, repair with file and line ranges, red to green by
test name, what you measured (counts); the table of C; kits (`S/kits/REP-final5`, and
`REP-root` if D is in the simplex); every test red now that was green before, with its
twin; what you did not check; decisions you took alone, one line each.
