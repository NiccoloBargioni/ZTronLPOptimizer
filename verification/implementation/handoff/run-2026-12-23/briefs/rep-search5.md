# Brief: the search fails, or says "infeasible", on two models that have a point (fifth repair pass of the search)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started (everything of the runs of 2026-12-23 and of the night after:
four repair passes of the search, group TRE-03 with its repair, and the engine repair
`Sources/ZTronLPSimplex/SimplexEngine+RowSides.swift`).

- PKG and S are named in the message that started you (`S/base` = PKG then). PKG holds a
  build of nearly this state: your first build is incremental. The finding tests are
  ALREADY in PKG: build, run them, keep the red names before you change a line.
- **Time (the owner's word of last night: a pass must not run for hours): hand back by the
  clock time in the message that started you, with whatever is finished by then.** One
  finding repaired, built, run and kitted is a good hand-back; the other stays red and you
  say where you stand. Read the clock with `date -u`. At most 5 builds in all. The machine
  is slow today (another project runs simulators on it; a build takes 10 to 25 minutes):
  plan each build, do not rebuild for small things, do not start a run you cannot finish.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take search5`
  and `… release search5`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once after the command; nothing of yours compiles or
  tests after the release; debug builds only). HiGHS (`/opt/homebrew/bin/highs`) only after
  `cd` into `S/authors/scratch`. No sub-agents. No downloads; never call `lean`, `lake` or
  `elan` (the binary is `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean`, no
  Mathlib).
- Read first (R is the repository):
  `R/verification/implementation/handoff/run-2026-12-23/rep-spx2/REPORT.md` (the pass
  before you: what it says of E and G, with the places in the search it read);
  `R/Sources/ZTronLPSimplex/SimplexEngine+RowSides.swift` and the header of
  `R/verification/lean/SideRounding.lean` (the rule since that pass: an "infeasible" is
  believed only where its certificate holds with the sides of the rows moved out by their
  rounding; else the same method decides once more on the moved sides);
  `R/verification/implementation/handoff/run-2026-12-23/rep-search4/REPORT.md` and the
  header of `R/verification/lean/WiderRule.lean` (the fourth pass: an incumbent that only
  the final check's wider rule admits, the second search);
  the header of `R/verification/lean/RemovedRows.lean` (what a row that left through rule
  P2 still asks of a point that is put back outside its bounds by a tolerance);
  `R/SPECIFICATION-v0.2.md` §13.4 and §13.17 items 75, 80 and 85.

## The findings, in the order to repair them
Both in `Tests/ZTronLPBranchAndBoundTests/PresolveGrowthRepairFindingSearchTests.swift`.

**G. High, the default search (the primal simplex at the nodes): `numericalFailure` on a
model that has an optimum.** `theSearchDoesNotEndOnAPointThatAFreedRowRefuses` (two
arguments; the dual one is green today and stays green). The test's comment says what
happens: the root presolve frees the row `1000·x_0 + 1000·x_2 ≥ 0`, which the bounds imply;
with the integer x_1 = 3 the equation leaves x_0 = −9e-8, inside the tolerance of its
bound; the rule for incumbents (`IncumbentRule.admits`) takes that point on the search's
problem, the final check refuses it on the model, whose row it misses by 9e-5, and the
search ends in a failure. The parent finding is
`ReviewPRE22SearchFindingTests.theIncumbentRuleStillGuardsARowThatP2Freed` (open; turn it
green too if your repair is its repair, and say so). The previous pass read the place as:
the rule is asked on the problem whose row P2 freed, where it must be asked on the problem
with its rows as given, and the node that is solved whole must solve that problem too.
Verify that reading before you rely on it. What the repair must reach: the search goes on
and answers `.optimal` at −2.98999995 (HiGHS 1.16.1 with presolve) or at −2; it does not
end on the point the model refuses, and it does not fail. **Do not repair by widening what
the final check accepts, and do not refuse a point the model admits.**

**E. High, behind `presolve: .reduce`: the search takes the reduced root's "infeasible"
for the model's.** `aRowThatACancelledSideIsLeftOfIsNotProofThatThereIsNoPoint`. Since the
engine repair the LP solve asks `Simplex.reducedClaimIsWithinRounding` of a presolved
"infeasible" and solves the problem as given again where the ray proves nothing beyond the
rounding of the rows; `theDefaultLPSolveFindsThePointOfAModelWithACancelledSide` (the same
model, lpbig 66) is green by it. The search does not ask. The previous pass's reading: the
question in a `package` form, asked of the reduced root's claim before its ray is dropped,
and then the path the search already has for a reduced root that proves nothing (the
search on the problem as given). One model must not have two answers, "infeasible" from
the search and an optimum from the LP solve. HiGHS 1.16.1 says "Infeasible" on this model
with presolve and without: write what HiGHS says beside every model whose answer you move;
the owner reads them.

If the time is short: G alone, kitted, and E left red with where you stand.

## What must not move
- Before and after, in `ZTronLPBranchAndBoundTests`, the search filter
  `ZTronLPBranchAndBoundTests.(SearchRepair|NodePropagationTests|FinalCheck|DoubletonRepairFindingSearch|ReviewTRE01Step|GroupReviewSound|SearchEndsFinding|NodeFixingFinding|ReviewDEF04Step9|ReviewUNB01Step2|IncumbentViolation|DefenseRecord|RootPointLength|EngineStub|PresolveGrowthRepair|ReviewPRE22Search)`
  (every name that is new or gone is yours to explain; the session's own list of the state
  you start from is named in the message that started you). The whole target is too long
  today: do not run it.
- No model without a point within the checker's limit gets one:
  `aModelWithoutAPointIsStillCalledInfeasible` and the suites `SearchRepair3Tests`,
  `SearchRepair4Tests`, `FinalCheckTests` stay green.
- No public declaration added, renamed or removed without saying so first in the report.
- `TreeSearch.swift`, `SearchTree.swift` and `BranchAndBound.swift` are merged with other
  work line by line: small contiguous hunks, no reformatting, no moved code, and the line
  ranges of every hunk per file in the report.

## Final message (at most 40 lines)
Your exact model id first; per letter: cause (confirmed how), repair with file and line
ranges, red to green by test name, counts measured, HiGHS beside every moved answer; the
kit (`S/kits/REP-final`, made with `snap.sh`); every test red now that was green before,
with its twin; what you did not check; decisions taken alone.
