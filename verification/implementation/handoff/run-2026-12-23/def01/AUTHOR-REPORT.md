# DEF-01 (D1: certified postsolve): author's report, step by step

Model: claude-fable-5-2. PKG = /private/tmp/claude-501/s/642156962994/scratchpad/lu06/review/tree.
Before step 1: `swift build --build-tests` 1452 s under a load of 450 to 530 (logs/build0.log, exit 0).
Whole targets before (logs/<target>-before.log, names in <target>-names-before.txt):
ZTronLPCoreTests 250 s, 90 failing names; ZTronLPSimplexTests 616 s, 52; ZTronLPInteriorPointTests 212 s, 7.
The Core and Simplex lists equal the DEF-00 author's lists after his group, name for name.

## DEF-01.1
Clock 10:36:15 -> 10:40:48 (4 min 33 s; in it: a build that failed on my missing import 77 s, red build 125 s,
green build 8 s, test runs 8 s and 6 s).
Red: logs/DEF-01.1-red.log, 60 issues against the stub (`optimalityViolation` returning nil): the 60 answers
that violate something. Green: logs/DEF-01.1-green.log (`CertifiedPostsolveTests`, `ScalingOptimalityTests`,
`UnscaledViolationTests`: 8 tests, 3 suites, passed; the two older suites unchanged).
Built: `Sources/ZTronLPCore/Model/OptimalityCheck.swift` (new): `package struct OptimalityViolation`
(`primal`, `dual`, `complementarity`, `basicCount`; the last two 0 until step 2) and
`CompiledLP.optimalityViolation(x:y:d:status:tolerances:)`, the body of `Simplex.unscaledViolation` moved
word for word. `Simplex.unscaledViolation` forwards to it and returns nil unless `primal` or `dual` is above 0.
Test `theMovedMeasureAgrees`: 20 planted LPs solved by an engine, each measured as solved and with three
changed answers (80 comparisons, 60 of them with a violation), against a copy of the measure as it was.

## DEF-01.2
Clock 10:41:59 -> 10:43:41 (1 min 42 s; red build 24 s, green build 10 s, test runs 10 s and 15 s).
Red: logs/DEF-01.2-red.log, 10 issues against step 1's code (the two new tests). Green: logs/DEF-01.2-green.log
(`CertifiedPostsolveTests`, `ScalingOptimalityTests`, `UnscaledViolationTests`, `NearMissTests`,
`KeptAnswerTests`: 19 tests, 5 suites, passed).
Built, in `OptimalityCheck.swift` only: `basicCount` = number of `.basic` statuses minus m; `complementarity` =
the largest |d| above `dualFeasibility * max(1, terms)` (the dual measure's own allowance) on a column or row
whose value (a row's: its activity) is farther than `primalFeasibility * max(1, size)` (the primal measure's own
allowance) from the bound the sign names; a bound that is not finite cannot be rested on. Read off the values,
not the statuses (the row's test moves a nonbasic column and keeps its status). Values that are not finite:
`complementarity` infinite too. `Simplex.unscaledViolation` reads `primal` and `dual` only, as before.
Tests: `aBasisWithTooFewBasicEntriesIsCaught` (-1, +1, the count beside a NaN, and that the scaled run's
question does not see the count), `aReducedCostOffItsBoundIsCaught` (the row's case reports 1; upper side, a
basic column, a row, a missing bound, both tolerances, the largest of two).

## DEF-01.3
Clock 10:44:48 -> 10:52:24 (7 min 36 s; in it builds of 149 s, 28 s, 40 s and 47 s and test runs of 16 s,
13 s, 17 s and 22 s: 5 min 32 s of building and running under a load of 500 to 860).
Red: logs/DEF-01.3-red.log (130 issues against the stub, the two properties without code: 120 missing counts and
10 point comparisons, see below). Green: logs/DEF-01.3-green.log (4 tests, passed).
Built: `SimplexAnalysis.postsolveChecks`, `.postsolveViolation` (package vars with defaults, not in the public
init); `Simplex.postsolveViolation(of:on:tolerances:)` and `measuredAfterPostsolve(_:presolve:on:)` in
`Simplex+UnscaledCheck.swift`; two call sites in `Simplex.swift`: the end of `solveReduced` and the `.solved`
branch of `solve`. No change of the answer.
Three things the row does not say, found by its own test (open choices in the final report):
1. The row's "postsolveChecks == 1 per solve on 60 planted instances" is false for 5 of them (seeds 15, 22, 37,
   46, 50, both methods): their solve refuses presolve's record of a column that improves forever
   (`Simplex.refusedPresolveRay`) and answers from a second run without presolve. That answer was never
   expanded: not measured, count 0. The test expects 0 there, 1 on the other 110 solves, and at least 100
   measured solves in all. (Behaviour older than this group; 5 of 60 planted optima are not answered by presolve.)
2. Seed 56 is solved by presolve alone (`pre.outcome == .solved`): that answer is built in `solve`, not in
   `solveReduced`, where the row puts the measure. Built: measured there too (the row's test needs it).
3. "Presolve removed something" is read as "presolve recorded a step" (`!pre.isIdentityMapping`): a step that
   removes nothing (`relaxedRowSide`) still changes what the postsolve returns. Not measured: an identity
   presolve's answer, a problem that arrives with scale factors of its own, a record without point or duals.
The test compares each measured answer with the reduced problem solved and expanded by hand: the point bit for
bit, the objective to 1e-12.

## Measurement between steps 3 and 4 (the brief's; a temporary probe in `measuredAfterPostsolve`, in no kit, removed)
Each value is the largest share of its own limit that any quantity reached (1 = at the limit), on answers the
measure found clean; logs: authors/scratch/probe-planted.txt, probe-netlib.txt, probe-whole.txt (one line a solve).
| answers measured | primal | dual | complementarity | basic count |
| 60 planted, both methods: 110 (10 answered without presolve) | 1.7e-8 (seed with m=23 n=42, column 0) | 8.6e-9 | 2.4e-8 | 0 |
| 13 netlib, both methods: 26 | 3.1e-9 (israel, row 43) | 3.7e-7 (israel, column 51) | 7.3e-5 (adlittle, row 51) | 0 |
| whole `ZTronLPSimplexTests`: 3692, of them 833 answered by presolve alone | 0.75 and 0.5 (see below) | 4.1e-6 (an israel variant, row 36) | 7.3e-5 (adlittle) | 0 in all 3692 |
The two large primal shares are tests built at the edge of a tolerance: m=1 n=2 with `primalFeasibility` 1e-16
(0.75 of that limit, twice) and m=2 n=1 at the default tolerance (0.5). Both are below their limit. No clean
answer is over a limit: neither case (a) nor case (b) of the brief occurs, no limit is weakened, no finding.
`ZTronLPCoreTests` cannot hold a presolved simplex solve (its target depends on Core, Numerics and TestSupport
only): 0 answers.
One answer of the 3692 violates: `SecondRunRecordTests`-file test `aSecondRunAfterAPresolveThatRemovedAColumn`
(UnscaledResolveTests.swift:1677), m=1 n=3, `Simplex(.dual, maxIterations: 1)`: a reduced cost of the wrong
sign by 5e-7 (5 tolerances), complementarity the same. It is not the postsolve's: the reduced answer misses the
reduced problem by the same 5e-7, section 4.2's table kept it as near, with its warning, and the test asserts
exactly two warnings. Step 4 therefore asks, when the expanded answer violates, whether the reduced answer
held on the reduced problem, and repairs only then (an open choice in the final report).
The failing names of the whole target with the probe on equal the names before (537 s).

## DEF-01.4 (kit DEF-01.4, 5 files)
Clock 11:09:51 to 11:18:22: 8 min 31 s by the wall, over the 8 minutes by 31 s; green at 11:18:04. Of it builds
177 s (red; Core changed, load 470 to 900) and 66 s (green), test runs 46 s and 98 s (`aCleanRunRepairsNothing`
alone 39 s and 77 s: 146 solves). The same build of this target took 24 to 28 s in step 2. Not stopped: the
step was green when the clock ran out and the kit followed in 18 s; said here as the rules ask.
Red: logs/DEF-01.4-red.log, 11 issues (`aWrongPostsolvedAnswerIsSolvedAgain` 7,
`aRepairThatIsNoBetterKeepsThePostsolvedAnswer` 4) against a stub that measures and repairs nothing.
Green before the code, so confirmations: `aCleanRunRepairsNothing` (the row's test: no clean answer is repaired,
which the stub cannot do either) and `aMissThatThePostsolveDidNotMakeIsNotRepaired`.
Green: logs/DEF-01.4-green.log, 19 tests in 4 suites passed.
Built: `Simplex.certifiedAfterPostsolve` (Simplex+UnscaledCheck.swift) on both paths of step 3; the second solve
is made as section 4.2's second run (no scaling, the engine's faults off, `.basis(expanded)`, or the node's
start as `secondRun` does, the same deadline); the decision is STB-02's 7-argument `resolved` with the
postsolved answer as a near first answer (it exists, so the group's note applies: nothing inline); the
second answer's violation is the full measure of step 2, `certified` is measured as the 4-argument `resolved`
measures it. `SimplexAnalysis.postsolveRepairs`; `Presolve.Options.Rules.name`, `.names` and
`Presolve.Statistics.firedRules` in the new Core file `Presolve+RuleNames.swift` (package); the event's detail
is "presolve rules that fired: singletonRows 3, …; the postsolved answer left …; the second solve's answer
was taken | the postsolved answer was kept"; two warning texts of its own.
Readings to decide (final report): (1) a violation whose reduced answer already missed the reduced problem is
not repaired (the measurement's one case; repairing it turns a test of STB-02 red: 3 warnings for 2);
(2) a certified claim of the second solve replaces the postsolved answer, as the table says, where the row
says "else the first answer"; (3) the kept answer counts the work of both solves and lists the second
run's warnings.
After the kit, the whole `ZTronLPSimplexTests` target with a temporary counter in the repair (in no kit,
removed): exit 1, 615 s, failing names equal the names before (logs/after4-whole-simplex.log); it holds
`DualLoopTests` and the netlib pins. Second solves started in the whole target: 2, both in this step's own
tests with a planted wrong answer (m=19 n=34, the turned duals). Without a planted fault: 0. Violations
measured and not repaired: 2, both the one model of the measurement above (m=1 n=3, kept as near by
section 4.2), once in STB-02's test and once in this step's `aMissThatThePostsolveDidNotMakeIsNotRepaired`.

## DEF-01.5 (kit DEF-01.5, 7 files)
Clock 11:33:24 to 11:38:20: 4 min 56 s. Builds 179 s (red, load 800 to 980) and 12 s (green); test runs 12 s
and 63 s (the whole suite of 10 tests; `aCleanRunRepairsNothing` 52 s of it).
Red: logs/DEF-01.5-red.log, 2 issues against a hook that is declared and does nothing (0 of 30 instances
found; no step turns a dual). Green: logs/DEF-01.5-green.log, 10 tests in 1 suite passed; "30 repaired,
0 passed over because the turned duals are optimal too".
Built: `Presolve.Options.PostsolveFault` (`.flipDual(step:)`) and `Presolve.restoredDualRow(of:)` in the new
Core file `Presolve+PostsolveFault.swift`; `Presolve.Options.postsolveFault` (package, nil), `Presolve
.postsolveFault` and `Presolve.stepCount` (package); `Presolve.run` with a fault runs as without it and
hands the fault to its result; in `expandDual` the walk takes the step by its index and negates the
restored dual as the step is left, for a dual point only, never a ray, and not in the basis expansion;
`Simplex.presolveOptions` (package, the default options) handed to `Presolve.run`.
Reading to decide: the row says "the hook on step 0 of 30 planted instances that have a dual postsolve".
Step 0 of every instance of the planted family is a fixed column, which restores no dual. Built: per
instance the hook is put on the step whose turning moves the expanded duals most (default rules, the
solve as shipped); an instance counts where that is more than 1e-6 and the turned duals are not optimal
themselves. The first 30 instances of the family all count. The row's `expandDuals` is `expandDual`.

## Measurement before step 6 (a temporary test in the interior-point test target, in no kit, removed)
`InteriorPoint` on 60 planted and 13 netlib instances, the smallest multiple of the default tolerances at
which each part is clean (1 = at the limit; authors/scratch/probe6-interior.txt, logs/probe6.log):
| answers | primal part | dual part |
| `crossover: .none`, interior points, measured by their bounds: planted 60 | 0.035 (seed 46) | 0.0016 (seed 32) |
| the same, netlib 13 | 0.030 (sc50a) | 0.0002 (sc50a) |
| `crossover: .lite`, vertices measured with their basis: planted 59 (seed 56 has no vertex) | 1.9e-8 | 3.6e-8 |
| the same, netlib 13 | 3.1e-9 (israel) | 2.0e-5 (adlittle) |
No answer over a limit, all 72 vertices clean with their basis (complementarity and count included); the
interior points have a margin of 29 below the primal limit. The default tolerances are kept for both.

## DEF-01.6 (kit DEF-01.6, 10 files)
Clock 11:41:55 to 11:44:35: 2 min 40 s. Builds 55 s (red), 8 s, 7 s; test runs 9 s, 9 s, 14 s.
Red: logs/DEF-01.6-red.log, 170 issues against a stub that measures nothing. First green run: 1 issue, in
the test and not in the code: it asked that the second solve end with the dual method, and on seed 14 the
simplex that was asked for the dual method finishes with the primal one; the test now asks that the answer
is the second solve's vertex. Green: logs/DEF-01.6-green.log, 8 tests in 4 suites passed (with the
round-trip suites of the target); "28 measured, 2 answered without presolve, 28 repaired with the hook".
Built: `InteriorPoint.postsolveViolation(of:on:tolerances:)` and `certifiedAfterPostsolve` in the new file
`InteriorPoint+CertifiedPostsolve.swift`; in `InteriorPoint.swift` the four returns of an answer that can be
optimal go through it (the model presolve solved alone, the crossover after a stall, the interior point
without crossover, the last return), `presolveOptions` (package) is handed to `Presolve.run`, and
`InteriorPointAnalysis` has `postsolveChecks`, `postsolveViolation`, `postsolveRepairs` (package). A vertex
is the answer whose point and duals are those of an optimal `crossover`; any other point is measured by the
primal part and by the dual part read at the bounds each column and row has (no complementarity, no count).
The repair is `Simplex(.dual, presolve: false)` at the solve's tolerances from `.primalPoint`, in the time
left; returned if optimal without violation (with its basis), else the first answer with a warning; one
event either way. `Simplex.described` became package for the wording.
The row's test is in the new file `Tests/ZTronLPInteriorPointTests/CertifiedPostsolveInteriorPointTests.swift`
(the brief: an open choice). The row's "30 planted instances": 2 of the 30 are answered without presolve
(presolve's ray refused, older than this group), so 28 are measured and 28 repaired with the hook.
Not built: no step-by-step audit for the interior point (row 8 names the simplex's solve only).

## DEF-01.7 (kit DEF-01.7, 13 files)
Clock 11:46:24 to 11:55:30: 9 min 6 s by the wall, over the 8 minutes; of it the two builds 222 s and 238 s
(load 825; the same target built in 12 s and 55 s a quarter of an hour before) and the test runs 38 s and
16 s. The step was written once, without a second attempt: what is on the clock beside the builds and runs
is under 2 minutes. Said here as the rules ask; not stopped.
Red: logs/DEF-01.7-red.log, 21 issues against the same code without the capture (no instance has
snapshots). `snapshotsAreKeptUnderThePresolveAuditOnly` was green before the capture: a confirmation (it
asks the option, the audit's switch and that an audited answer is the plain one).
Green: logs/DEF-01.7-green.log, 2 tests passed; "20 instances rebuilt, 57 intermediate problems solved".
Built: `Presolve.Snapshot` (column bounds, costs, objective constant, row bounds, active flags, the rule that
recorded the step), `Presolve.SnapshotTrail`, `Presolve.problem(beforeStep:)`, `rebuilt(beforeStep:)` and
`Presolve.Options.auditing(_:)` in the new Core file `Presolve+Snapshots.swift`; `Presolve.Options
.keepsSnapshots` and `Presolve.snapshots` (package); `CoreConstants.snapshotBudget` = 50,000,000;
`Simplex.solve` hands `presolveOptions.auditing(context.audit)` to the presolve. The capture is in the new
file `PresolveWorkspace+Snapshots.swift` (the first open choice of the final report: `PresolveWorkspace.swift`
is not to be touched, and `record` in it is the one place a step is recorded).
Beyond the row's test: three intermediate problems per instance are solved and have the optimum of the
original (57 problems, to 1e-7), which is what says that a snapshot holds the state between two steps.
Readings: `problem(beforeStep: 0)` is rebuilt from the original's own data (the run's first state is not
captured); a change of the working state that no step records is counted to the step after it; no
snapshots in a run that records a doubleton equation (it rewrites the matrix), in modes other than
`.full`, or past the budget.

## DEF-01.8 (kit DEF-01.8, 14 files)
Clock 11:56:58 to 12:02:10: 5 min 12 s. Builds 134 s (red) and 30 s (green); test runs 16 s and 94 s (the
whole suite of 13 tests).
Red: logs/DEF-01.8-red.log, 20 issues (5 faults, 4 expectations each) against a replay that replays nothing;
the part "without the hook the replay passes" is green against it, as it must be.
Green: logs/DEF-01.8-green.log, 13 tests in 1 suite passed; "55 replayed, 5 with nothing to replay; faults
on steps [7, 8, 2, 10, 11] of seeds [0, 1, 2, 3, 4]".
Built: `Presolve.auditedExpand(x:y:d:basis:tolerances:)` and `Presolve.FaultyStep` (index, rule, violation)
in the new Core file `Presolve+Audit.swift`; `Presolve.tail(fromStep:of:columnActive:rowActive:)` in
`Presolve.swift` (it needs the private steps); in `Simplex.certifiedAfterPostsolve`, under the `.presolve`
audit only, the replay runs before the measure, and a faulty step ends the solve as
`.numericalFailure("the presolve audit: the postsolve of step 7 of 21 (rule freeColumnSingletons) returns
an answer that does not hold on the problem before that step (…)")`, without point, duals or objective,
with the text among the warnings and no repair. Without the audit nothing of steps 7 and 8 runs.
Readings: (1) "undoes one step at a time" is built as: for k from the last step down, the reduced answer is
expanded through the steps from k on by the solve's own three walks, run on a presolve of those steps
alone, and measured on `problem(beforeStep: k)`; the walks of `Presolve.swift` are whole walks and were not
cut into single steps. Cost: one expansion and one measure per step. (2) the row's signature has a fifth,
defaulted parameter `tolerances`. (3) "the replay passes on 60 planted instances": 55 are replayed and pass;
on 5 presolve records a column that improves forever, claims no optimum, and the solve answers without
presolve: nothing is replayed there. (4) the replay abstains (no step named) where the reduced answer does
not hold on the reduced problem itself, and where the run has no snapshots.
Correction of step 7's code in this step, found by the lint (`bash Scripts/lint.sh`): the trail's
`@unchecked Sendable` has its `// INVARIANT:` comment (rule C3), and the task-local is a `static let` of
`TaskLocal` instead of `@TaskLocal static var` (rule C2: no stored static variable). Lint after
(logs/DEF-01.8-lint.log) against DEF-00's log: no new failure; the listing of rule C3 has 12 entries for 11.

## After step 8: the whole targets, against before (logs/<target>-after.log, <target>-names-after.txt)
Builds of the three test targets: 479 s (Core tests; load 850), 46 s, 7 s.
| target | exit | seconds (before) | failing names (before) | difference |
| ZTronLPCoreTests | 1 | 438 (250) | 90 (90) | none |
| ZTronLPInteriorPointTests | 1 | 240 (212) | 7 (7) | none |
| ZTronLPSimplexTests | 1 | 928 (616) | 52 (52) | one gone, one new |
Gone: `aCallerOfTheSimplexCanChooseHowAComputedCostIsReadAsZero()` (ReviewPRE11GroupSimplexFindingTests, a
low finding of the review of PRE-11: "`Presolve.Options.zeroCost` cannot be set by a caller of the
engines"). The test reads the stored properties of `Simplex` and asks for one named like "zeroCost" or
"presolveOptions". Step 5 gave `Simplex` the package property `presolveOptions`, which the solve hands to
`Presolve.run`, so the choice is carried, at package level, and the test is green. Whether that settles the
finding (it is not public) is the owner's. Not asked by a row; a consequence of carrying the hook.
New: `theCertificateSolveKeepsTheDeadline(_:)` (ReviewPRE18SimplexGapTests), 1 issue, method `.dual`: the
solve has a limit of 0.3 s and the test asks that the certificate warning was made before it ran out; in
this run the test took 19 s (load 868) and the limit passed before the warning. By itself it passes 3 of 3
runs, both methods, in 0.64 to 0.70 s (logs/after-rerun-deadline-{1,2,3}.log). The path does not reach this
group's code (the answer is not optimal). A clock test under load, not a change of behaviour. It was green
in the whole run after step 4 as well.
The whole Simplex target holds `DualLoopTests` and the netlib pins: none of their names is in the list.

## After step 8: two temporary checks (in no kit, removed; the tree equals kit DEF-01.8, 14 files)
Builds 76 s and 73 s.
1. The audit on the 13 netlib instances, both methods (a temporary test; logs/probe9-audit-netlib.log,
   authors/scratch/probe9-audit-netlib.txt): 26 solves under `audit: [.presolve]`, snapshots kept on all 13,
   every answer optimal with the objective and the point of the plain solve bit for bit, no step named.
   Cost in this debug build under load: beaconfd, 152 steps, 4.6 s audited for 0.31 s plain; scagr7,
   45 steps, 1.06 s for 0.74 s; the others inside the noise of the load.
2. The whole `ZTronLPInteriorPointTests` target with a temporary counter in the repair
   (logs/probe9-ipm-whole.log, authors/scratch/probe9-ipm-whole.txt): 28 second solves, all 28 in step 6's
   own test with the planted fault. Without a planted fault: 0. In that run the failing names were the 7
   of before less `theCertificateSolveKeepsTheTimeLimitOfTheFirst()`, which failed before the group and in
   the run after step 8 and passed here: a test on a time limit.
Line ranges of this group's blocks, against the base:
`Sources/ZTronLPCore/Model/Presolve.swift`: 393-402 (two options), 548-588 (the fault, the snapshots, the
step count, `tail`), 913-928 (the start of `run`), 1611-1622 (the walk of `expandDual`).
`Sources/ZTronLPSimplex/Simplex.swift`: 114-117 (`presolveOptions`), 269-270 (the call of `Presolve.run`),
342-355 (the answer of a model presolve solved alone), 487-491 (the end of `solveReduced`), 1264-1274
(three properties of `SimplexAnalysis`).
`Sources/ZTronLPInteriorPoint/InteriorPoint.swift`: 53-56, 138-139, 206-213, 258-263, 343-345, 396-398,
457-459, 593-602. `Sources/ZTronLPCore/Constants.swift`: 255-263.
No finding file: no defect was noticed in code outside the rows.
A last `swift build` of every library target after the probes were removed: exit 0, 68 s
(logs/after-build-all-libraries.log).

## Not checked
A release build. The test targets of branch and bound, CP-SAT and the optimizer (their libraries compile;
their tests were neither built nor run). The time the measure costs by itself (one pass over the matrix per
presolved optimal answer; not timed). The count of second solves in the whole Simplex target after steps 5
to 8 (taken after step 4: 0 without a planted fault; the names after step 8 are explained above). The
audit and the snapshots outside mode `.full`, on a model with a doubleton equation, and past the budget
(by reading only: no test builds a run of 50,000,000). No proof that the solve's walks, run on the steps
from k on, are a postsolve of the problem before step k: the evidence is the replay passing on 55 planted
and 13 netlib instances and naming the step in 5 of 5 planted faults.
