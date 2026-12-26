# Brief: repairs for the group review of DEF-00 (the defense log)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state of
2026-12-23, 12:10 UTC (the five groups of 2026-12-22, DEF-00, two repair passes in the
search, a repair of the MPS reader) with the last two kits of group DEF-04 on top (the
final check in the search and in the portfolio: `FinalCheck.swift`, and blocks in
`BranchAndBound.swift` and `Portfolio.swift`), which reach the repository within the hour.

- PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu05/review/group/tree`,
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-def00` (`S/base` = PKG now).
  The six review test files `Tests/*/ReviewDEF00GroupTests.swift` are ALREADY in PKG (step
  (1) of the rules is then: build, run them, keep the red names).
- Read: the review's report
  `R/verification/implementation/handoff/run-2026-12-23/def00-review/report.md` (each
  finding with its place, its test and the smallest repair its reviewer saw) and its
  `review.log`; `R/SPECIFICATION-v0.2.md` rows "##### DEF-00" and design §13.0/§13.4 (grep
  `DEF-00.1`); the DEF-04 author's report
  `R/verification/implementation/handoff/run-2026-12-23/def04/AUTHOR-REPORT.md` for what
  `Portfolio.swift` and `BranchAndBound.swift` gained today (read those blocks before you
  change either file: the portfolio now records an event of its own).
- Whole targets for "what must not move": `ZTronLPSimplexTests`, `ZTronLPInteriorPointTests`,
  `ZTronLPOptimizerTests`, `ZTronLPCPSATTests`, and of `ZTronLPBranchAndBoundTests` the
  filter `DefenseRecord|ReviewDEF00|FinalCheck|ReviewTRE01Step|SearchRepair|GroupReviewSound|EngineStub|NodePropagation|DualProof`
  (the whole target takes too long on this machine today). Finding file for what you meet:
  `Tests/ZTronLPBranchAndBoundTests/DefenseRepairFindingTests.swift`.
- **Other agents are changing the same files in other copies right now** (`TreeSearch.swift`,
  `SearchTree.swift`, `NodeLPStrategy.swift`, `Simplex.swift`, `SimplexEngine*.swift`,
  `Presolve.swift`); your work is merged with theirs line by line afterwards. So: the
  smallest hunks that do the repair, no reformatting, no moved code, no renamed symbol, new
  code in new places (a new file or an extension where that is natural) rather than inside
  long existing functions.

## The findings, in this order (one kit each, then `REP-final` holding all)

**High: all four are repaired** (an event recorded on a public path must be in
`analysis.defenses`, with its line among the warnings).
1. `REP-H1` `InteriorPoint`: the log of the crossover's engine reaches the analysis
   (`theCrossoverEnginesLogReachesTheAnalysis`); with it M3, the solve without presolve
   inherits the events as it inherits the warnings (`theSolveWithoutPresolveInheritsTheEvents`).
   Both tests read the source: also give a test that RUNS (an engine made to record through
   a seam of your choice, kept internal) and shows the event in the analysis.
2. `REP-H4` `Simplex`: a stop while the second solve is set up keeps the first solve's
   events and their lines (`aStopInTheSecondSolvesSetUpKeepsTheEventsOfTheFirst`); with it
   M4, the engine's own analysis reports its log (`theEnginesOwnAnalysisReportsItsEvents`).
3. `REP-H2` `BranchAndBound`: the events of the root engine, of every worker's node and
   probe engines, of the cut loop's engine and of the nested search for a point reach the
   search's record (`theSearchReportsTheEventsOfItsEngines`). **Once, not after every
   node:** a kept engine's log is cumulative and `merge` adds `dropped` again each time;
   show by a test that a worker that solved 50 nodes with one recording engine gives that
   event once, and that the cap of the log still holds. An engine type without a log (a
   stand-in of the tests) needs no change: a default.
4. `REP-H3` `Portfolio`: the analysis reports the events of every strategy the portfolio
   ran, the winner's first, then the others' in the portfolio's order, each other's line
   naming its strategy (`aPortfolioReportsTheEventsOfTheOthers`). This is the session's
   decision on a documented choice ("the winner's own analysis"): the answer, its status
   and its numbers stay the winner's; only `defenses` and the warning lines gain the
   others'. Correct the documentation comment that says otherwise. The portfolio's own
   event of DEF-04.10 keeps its place.

**Medium, repaired because they are cheap (the session's decision):**
5. `REP-M1` CP-SAT's record takes the events of its relaxation's engines
   (`theRecordHoldsTheEventsOfTheRelaxationsEngines`).
6. `REP-M2` a full log still names a kind it has not seen: beyond the cap the log keeps
   the first event of each kind not yet in it (at most one per kind, so the bound on its
   size stays: say the new bound) (`aFullLogStillNamesAKindItHasNotSeen`), and the caller
   is told how many were dropped (`theCallerIsToldOfDroppedEvents`). The row gave the cap;
   list this as a difference from the row, with why (gate G12 looks for `.invalidCut`).

**Left red (do not repair; one line each in the report):** the three low findings
(`theListenerHearsTheWarningOfADefense`, `theHooksReachTheEnginesOfASearch`,
`theReferenceFitsTheProblemItIsHandedOnWith`), unless a repair above turns one green by
itself: then say so.

No behaviour of a solve may move: the same status, objective, iterations and nodes on the
review's 200 LPs and 100 integer models (its `review.log` says how it compared base and
group: do the same for your state against `S/base`), bit for bit.
