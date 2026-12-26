# Brief: the final check must not refuse a healthy answer (review of DEF-04.9)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state of
2026-12-23, 12:15 UTC (the five groups of 2026-12-22, DEF-00, two repair passes in the
search, a repair of the MPS reader) with the last two kits of group DEF-04 on top: the
final check of specification v0.2 §13.4 in the search (`FinalCheck.swift`, a block in
`BranchAndBound.swift`) and in the portfolio (`Portfolio.swift`).

- PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg`,
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-def04b` (`S/base` = PKG now).
  The review's test file `Tests/ZTronLPBranchAndBoundTests/ReviewDEF04Step9Tests.swift` is
  ALREADY in PKG (step (1) of the rules is then: build, run it, keep the red names: four
  findings red, the confirmations green).
- Read: the review
  `R/verification/implementation/handoff/run-2026-12-23/def04/step9/report.md` (every
  number below is its measurement; its `review.log` beside it; its probes and models in
  `/private/tmp/claude-501/s/149215044765/scratchpad/def04/review/step9/scratch`);
  `R/SPECIFICATION-v0.2.md` §13.4 (line 5928) and row DEF-04.9; the author's report
  `R/verification/implementation/handoff/run-2026-12-23/def04/AUTHOR-REPORT.md`.
- Whole targets for "what must not move": `ZTronLPOptimizerTests`, and of
  `ZTronLPBranchAndBoundTests` the filter
  `FinalCheck|ReviewDEF04Step9|IncumbentViolation|ReviewUNB01Step2|RootPointLength|DefenseRecord|ReviewTRE01Step|SearchRepair|GroupReviewSound|EngineStub|SearchEndsFinding|NodeFixingFinding`
  (the whole target takes too long on this machine today). Finding file for what you meet:
  `Tests/ZTronLPBranchAndBoundTests/FinalCheckRepairFindingTests.swift`.
- **Another agent is changing `BranchAndBound.swift` (its last block, where the record is
  built) and `Portfolio.swift` in another copy right now**, and others `TreeSearch.swift`;
  your work is merged with theirs line by line afterwards. So: the rule lives in
  `FinalCheck.swift`: change it there; touch `BranchAndBound.swift` or `Portfolio.swift`
  only where a repair cannot be done otherwise, with the smallest hunk, and never
  `TreeSearch.swift`.

## What is wrong (three high findings, all in the default `BranchAndBound()`)

The check was built as the row says: the returned point must pass `IncumbentRule.admits`
on the problem as given, and the objective recomputed by a compensated sum must equal the
reported one to 1e-9·max(1, |reported|). It stops a real wrong `.optimal` (the review's
`aWrongPointOfARealEngineIsNotReturned`: keep that green). But it also refuses answers
that are healthy by the specification's own judge, the independent checker of §13.4
(bounds and rows to 1e-6·max(1, |bound|), integrality to 1e-6, the objective to 1e-6
relative):
1. `aPureLPThatTheEngineAloneSolvesIsNotAFailureOfTheSearch`: a pure LP whose root point
   misses a side of 46,230 by 7.7e-5 (0.0017 of what the checker accepts) is now a
   numerical failure; 32 of 2,000 random LPs with the primal engine, 31 of them accepted
   by the checker; 50 (48) with the dual.
2. `aCandidateTheProblemAsGivenDoesNotAdmitDoesNotEndTheSearch`: a node point 2e-7 over a
   row the presolve freed ends the whole search (dual engine 18 of 3,500).
3. `anObjectiveWhoseTermsCancelIsNotAFailure`: with terms of 1e7 and more the reported
   objective (a plain sum) differs from the compensated one by more than 1e-9·max(1, |v|)
   and every such solve is refused, at an exact point.

**The owner's standing rule decides the direction: a defense must not refuse a healthy
case; it is weakened by the measured error instead.** The session's decision, taken alone
(the owner is away; it is written down for them as a difference from the row):

## The repairs (one kit each, then `REP-final` holding all)

1. `REP-accept` (`FinalCheck.swift`): a point `admits` refuses is still returned when it
   is within what §13.4's checker accepts: every bound and row side within
   1e-6·max(1, |side|) and every integer column within 1e-6 of a whole number (state
   exactly which measure you take and show it is not weaker than the checker's on any
   point: the checker is `R/Scripts/miplib/check_solution.py`, read its rule; where the
   package's doubles and the checker's exact arithmetic could differ at the edge, stay on
   the strict side by a stated margin). The objective limit becomes the larger of
   1e-9·max(1, |v|) and the rounding a plain sum of the same terms can carry: the
   standard bound γ_(n+1)·(|c0| + Σ|c_j·x_j|) (Higham, Accuracy and Stability of Numerical
   Algorithms, §3.1 and §4.2: cite it in the comment; state u and the constant you use,
   and check the bound in exact rational arithmetic on the review's M = 1e7, 1e9, 1e12
   cases before the code rests on it). Constants in the target's `Constants.swift`, each
   with where it comes from. A point outside that is refused as today, with the event.
   The three finding tests green; `aWrongPointOfARealEngineIsNotReturned` and the 3
   points of the review's 2,000 + 2,000 LPs that the exact checker rejects stay refused
   (rerun the review's probe on both sets and give the table before and after).
   Tests that pin today's edge turn red by this: the review's confirmations
   `theToleranceIsTheRulesOnTheProblemAsGiven` and `aRowThePresolveFreedIsCheckedAsGiven`
   (leave them unedited and red; write the corrected twins beside them in a new file
   `FinalCheckAcceptanceTests.swift`), and the group's own
   `FinalCheckTests.theObjectiveIsSummedWithItsRoundingKept` (a pin of the group: re-read
   it with the old expectation kept in a comment, and add the case that still must fail:
   a reported objective outside the rounding bound). Two tests by name, as the rules ask:
   healthy input is not refused; the defect (a wrong point, a wrong objective) is still
   caught. The doc comments of `FinalCheck` and of `finalChecks` must say the rule as it
   now is, and that it differs from row DEF-04.9's letter and why.
2. `REP-root` (only if it reproduces; else say so): of the review's 2,000 LPs one root
   point is rejected by the exact checker while the engine alone gives an admitted
   optimum on 30 of the 32. A defect test first (a pure LP where the root's point is
   outside the acceptance and the engine's own whole solve is inside it), then: on a
   refusal at the root of a pure LP, one whole solve by the engine (the same way a
   strategy of its own would solve the problem) before the failure. If that needs more
   than a small block in the pure-LP path of `BranchAndBound.swift`, do not build it:
   leave the test red and say what it would take.
3. `REP-readme`: the README lists the final check among the causes of the numerical
   failure (`theReadmeNamesTheFinalCheckAmongTheNumericalFailures`). README.md is at
   `PKG/README.md`: this one file outside Sources and Tests may be written, and is listed
   in the report with its diff, since the kit tool does not hold it.

The two older tests the check turned red
(`IncumbentViolationTests.theAnswerIsMeasuredOnTheProblemAsGivenNotOnTheTightenedCopy`,
`ReviewUNB01Step2ConfirmationTests.aPointTheProblemAsGivenDoesNotAdmitIsRefused`): say for
each whether your state turns it green again and why (the review's report, "The two older
tests"); do not edit them.

The portfolio's check (`Portfolio.swift`, row DEF-04.10) uses the same `FinalCheck`: say
what your change does there (its five tests must stay green; a stub strategy's infeasible
point must still lose).

Cost to report: on the review's sets and on 300 small MILPs of the test support's
generators, how many answers are returned that `admits` alone would refuse, the largest
violation among them relative to its side, and the time of the check per solve before and
after.
