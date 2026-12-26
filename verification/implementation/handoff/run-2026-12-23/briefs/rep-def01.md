# Brief: repair of the step reviews' high findings in group DEF-01 (certified postsolve)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is a lane copy at the
repository's state of the morning of 2026-12-23 with group DEF-00 and the eight kits of
group DEF-01 on top (the check of every presolved LP answer after postsolve, its repair by
a second solve, the fault hook, the same in the interior point, snapshots and the replay),
and the seven step reviewers' test files.

- PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu06/review/tree`,
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-def01` (`S/base` = PKG now).
  The reviews' test files are ALREADY in PKG:
  `Tests/ZTronLPSimplexTests/ReviewDEF01Step{1,2,3,4,5,7}Tests.swift` and
  `Tests/ZTronLPInteriorPointTests/ReviewDEF01Step6Tests.swift` (step (1) of the rules is
  then: build, run the filter `ReviewDEF01`, keep the red names: they are listed below).
- Read: the seven reports
  `R/verification/implementation/handoff/run-2026-12-23/def01/step<k>/report.md` (every
  number below is theirs; each gives the smallest repair its reviewer saw, NOT built);
  the author's report `…/def01/AUTHOR-REPORT.md` (open choices first);
  `R/SPECIFICATION-v0.2.md`: the rows under "##### DEF-01" (line 5571), §13.1 (line
  5883), **§4.2 (line 597: the table a second answer is judged by)**.
- Whole targets for "what must not move": `ZTronLPSimplexTests`,
  `ZTronLPInteriorPointTests`, `ZTronLPCoreTests` (names before in
  `/private/tmp/claude-501/s/149215044765/scratchpad/def01/logs/<target>-names-after.txt`,
  the author's lists after step 8, to which the reviewers' red tests come). The pins
  `DualLoopTests`, `NetlibSimplexTests`, `ScalingOptimalityTests` hold after every kit.
  Finding file for what you meet: `Tests/ZTronLPSimplexTests/CertifiedPostsolveRepairFindingTests.swift`.
- **Other agents change `Presolve.swift`, `PresolveWorkspace.swift` and the
  `PresolveRules+*.swift` files (the doubleton rule), `Simplex.swift`'s engine files and
  `InteriorPoint.swift` in other copies; your work is merged with theirs line by line
  afterwards.** Keep each change in the shared files to small contiguous hunks, put new
  code into the group's own files (`OptimalityCheck.swift`,
  `Simplex+UnscaledCheck.swift`, `InteriorPoint+CertifiedPostsolve.swift`,
  `Presolve+Snapshots.swift`, `PresolveWorkspace+Snapshots.swift`), and list the line
  ranges of every hunk per shared file in the report.

**The owner's two rules decide every direction here.** (1) A defense must not refuse a
healthy case: it is weakened by the measured error instead (findings A and B). (2) A wrong
answer must not leave as `.optimal` because a defense looked away (findings C to G). Where
the two pull against each other in one repair, say so and show both counts.

## The findings (each has its failing test; the test is never edited by the repair)

**A. Two false alarms of `complementarity` on healthy answers (step 2, high).** Each costs
a second solve and a warning in the default.
- `aSurplusOffItsBoundByTheRoundingOfItsRowIsNoViolation`: a slack that postsolve gives
  back as (b − a·x)/a carries the row's rounding over |a| (rows of 1e6 to 1e9: 7 of 160
  healthy answers re-solved; the distance is at most 0.85 ulp of the right-hand side over
  |a|). Repair by the measured error: the allowance of "at its bound" for a value that is
  a quotient gains the rounding of the row it was computed from (the standard bound of a
  computed inner product: Higham, Accuracy and Stability of Numerical Algorithms, §3.1:
  cite it; state u and the constant; check the bound in exact rational arithmetic on the
  reviewer's cases before the code rests on it), or the postsolve snaps such a value to
  the bound it supplies: choose by which changes fewer answers, and say the count.
- `theDualALooseRowGetsFromAReducedCostWithinToleranceIsNoViolation`: the postsolve's
  singleton claim gives a loose row the dual d/a from a reduced cost that is itself within
  the dual tolerance. Repair in the measure or in the claim (claim only a reduced cost
  beyond the column's dual allowance): the claim is older postsolve code that other rules
  rest on: if you change it, run the presolve round-trip tests and the netlib pins, and
  say what moved.
After the repair: the reviewer's 160 and 470 models and the author's clean families give 0
second solves; the two planted-violation tests of the row
(`aBasisWithTooFewBasicEntriesIsCaught`, `aReducedCostOffItsBoundIsCaught`) and the
reviewer's 1,138 moved columns are still caught.

**B. The step's test cannot fail (step 1, high, a test gap).**
`theAnswersOfTheStepsTestTellEveryPartOfTheMeasure`: `theMovedMeasureAgrees` stays green
with 11 of 14 flaws of the measure. Repair the author's test's DATA (answers near every
limit: a column's lower and upper bound, a row's two sides, each sign class of a reduced
cost and of a row dual, the relative part of each limit), no expectation taken out; show
it red under the reviewer's four mutants (A to D), planted behind a switch in one build,
then the file put back and compared byte for byte.

**C. A problem that arrives with its own scale factors is never measured (step 3, high,
narrow reach; the same guard in the interior point, seen by step 6's reviewer).**
`aWrongPostsolveOfAProblemThatArrivesScaledIsNoticed`,
`aProblemThatArrivesScaledIsMeasuredAfterItsPostsolve`. The reviewer's warning: dropping
the guard alone makes step 4's second solve run in the wrong space. Measure, and re-solve,
on a copy with `scaling: nil` (the answer after a presolve that ran is in the arriving
problem's own numbers; §4.2 excludes only "arrives scaled and the presolve is off").

**D. The repair hands §4.2's table two constants (step 4, high).**
`aFarPostsolvedAnswerIsNotReturnedAsOptimal` (a first answer off by 14.37 in a dual comes
back `.optimal` with a warning when the second solve hits its limit),
`aNearSecondAnswerReplacesAFarFirstOne`. **The session's decision, taken alone and written
down for the owner as a difference from row DEF-01.4 ("else the first answer with a
warning"): the repair follows §4.2's table with the measured nearness of each answer.**
`firstIsNear` and `secondIsNear` are computed by the rule §4.2 gives for "near"; what the
table then returns is the answer. The author's test
`aRepairThatIsNoBetterKeepsThePostsolvedAnswer` asserts the row's reading: if it turns
red, leave it unedited, write its twin with the true expectation beside it, and name both.
A healthy first answer is never replaced by a failure: show the count on the author's
clean families (0 second solves there today) and on the reviewer's 198 fault-free solves.

**E. The author's gate lets a small miss excuse a large one (step 4, high; open choice 2
(a) of the author).** `aNearReducedAnswerDoesNotExcuseAWrongPostsolve`: a reduced answer
off by 5e-7 excuses a postsolve off by 0.5: `.optimal`, no repair, no event. And medium,
the same gate: `aReducedBasisThatIsShortIsNotPassedInSilence` (it also skips on basic
count and complementarity, which §4.2 never reads). Keep the idea the gate was built for
(STB-02's kept near miss must not be re-solved for a miss the reduced answer already has:
the author's test `aSecondRunAfterAPresolveThatRemovedAColumn` shows it), but compare like
with like: the postsolved answer is excused only for the part of its violation that the
reduced answer already carries, measure by measure, with the factor you can justify.

**F. A certified "infeasible" of the second solve is thrown away in the interior point
(step 6, high).** `aSecondSolveThatProvesTheModelInfeasibleIsTheAnswer`: public API,
defaults, `K·x <= 0`, `x >= 5e-8`: `.optimal` with a warning, though the second solve ends
infeasible with a ray that `farkasCheck` certifies. Step 4 returns such a claim for the
simplex; the interior point must do the same ("the same check and repair", row 6).

**G. A model that presolve solves alone is measured too weakly in the interior point
(step 6, high).** `aWrongDualOfAModelThatPresolveSolvesAloneIsFound`: measure with
`pre.expandBasis`, as `Simplex.solve` does.

**H. Step 5 (the fault hook): no high finding.** Medium, a false sentence in four places
("step 0 of every instance of the planted family is a fixed column": it is a redundant
row on 52 instances and a relaxed row side on 8; `stepZeroOfEveryPlantedInstanceIsAFixedColumn`):
correct the three comments in the two test files (comments only; the conclusion, that
turning step 0 moves no dual, holds). Its two low ones stay open.

## Medium ones to repair with them (cheap and safe; the session's choice)

- Step 7: `theInteriorPointHandsTheAuditToItsPresolve` (pass `context.audit` on).
- Step 7, the author's open choice 1, on the reviewer's judgment: **the capture moves
  into `PresolveWorkspace.record` itself with a stored trail** (the overload and the
  task-local go; `aPresolveInsideTheStopQuestionLeavesTheSnapshotsAlone` turns green with
  it): one small hunk in `PresolveWorkspace.swift`, which is no longer off limits.
- False sentences: `theCountIsWhatItsDocumentationSays` (step 3),
  `theProblemAfterTheLastStepIsTheReducedProblemWithIntegerColumns` and
  `theBudgetsCommentCountsWhatASnapshotHolds` (step 7), the two doc comments of step 6's
  finding 4 if the behaviour stays.
- The mutants that survive the steps' own tests (steps 3, 4, 6): the reviewers'
  confirmation tests kill most; for the three of step 6 that survive both suites (a second
  answer that itself violates is accepted; no warm start; the branch that keeps the first
  answer is reached by no test) add one test each.

## Left open (do not repair; their tests stay red)

Every low finding; step 6's medium 3 (without crossover the older rejection ends the solve
first: loud, not wrong); step 7's low 4 (an audit past the budget says nothing).

## Kits

`REP-A` (false alarms), `REP-B` (step 1's test), `REP-C` (scaled problems), `REP-DE` (the
table and the gate), `REP-FG` (the interior point), `REP-M` (the medium ones, step 5's sentence among
them), then `REP-final` holding all. After `REP-final`: the three whole targets
against before; the author's measurement again (the largest clean value of each measure
against its limit on the planted family, netlib and the whole Simplex target; the number
of second solves without a planted fault: expected 0, any other number explained per
instance); `swift test --skip-build --filter 'CertifiedPostsolve|ReviewDEF01'` with every
red name accounted for in the report.
