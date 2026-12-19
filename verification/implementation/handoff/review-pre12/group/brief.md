# Closing review of group PRE-12: implied free columns (presolve rule P6, extended)

You are the reviewer the rows name for this group (the whole group: steps PRE-12.1 to
PRE-12.4). The package is a linear and mixed-integer solver in Swift 6 with Swift Testing.
Group PRE-11 built presolve rule P6: a free column that stands in one row, an equation, is
removed with that row; its cost moves onto the other columns of the row; the postsolve
gives it the value that closes the row, the row the dual c_j / a, the column a basic
status. The rule is among the default rules of both engines. Group PRE-12 lets the rule
also take a column **with bounds that the row implies** ("implied free"):

- **PRE-12.1** `impliedBounds(column:row:coefficient:)` reads the residuals rounded
  outward; new `isImpliedFree(column:row:)` with a tolerance τ in the column's units
  (`Sources/ZTronLPCore/Model/PresolveRules+Activity.swift`).
- **PRE-12.2** the test generator plants two new kinds, `.impliedFreeSingleton` and
  `.boundedSingleton` (`Sources/ZTronLPTestSupport/Generators.swift`).
- **PRE-12.3** `freeSingletonEntry(column:)` accepts a column that `isImpliedFree`
  (`Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift`); nothing else of
  the rule or its postsolve changed.
- **PRE-12.4** a test of the invariants on the planted family.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/917492272677/scratchpad/review-pre12/group`.

- `pkg/` is a full copy of the package with the whole group applied (its build folder is
  cloned from an earlier state: the first build compiles the changed files). Build, run,
  change and break it as you like. `swift test --filter ZTronLPCoreTests.PresolveTests
  --filter PresolveActivityTests --filter FixtureTests` runs the group's tests (all pass).
  Suites that are red on purpose (open findings kept as failing tests):
  `PresolveReviewFindingTests`, `PRE12FindingTests`, `SlackColumnsReviewFindingTests`,
  `ReviewPRE11Group…FindingTests`, `PresolvePointFiniteFindingTests`. The whole suite takes
  five minutes and is red on purpose elsewhere: run a target or a filter.
- `spec.md`: section 7 of the specification (P6 in 7.2; 7.4 the order in a pass; 7.5 the
  second solve), the four rows as written and, at the end, as they stand now with what
  was built, and item 29 of the open questions.
- `notes.md`: `PresolveWorkspace`, the planted columns, the state of rule P6 after PRE-11,
  the overflow repair of the same day (not yours to review), and "Implied free columns
  (PRE-12)", the state the group leaves.
- `before/`, `after/`, `group.diff`: the six files the group changed, before and after.
- `ImpliedFreeColumns.lean` (the proof this group rests on, over the rationals; compile
  output beside it), `FreeColumnSingletons.lean` (PRE-11's). Core Lean 4 only is installed
  (`/opt/homebrew/bin/lean`); there is no Mathlib.
- `author/`: the briefs and reports of the two authors (`author-report.md` for steps 1 to
  3, with its measurements, decisions and three findings; `step4-report.md`),
  `exact-implied.py` (the exact arithmetic run before the proof), the author's probe.
- `logs/whole-before-pre12.red.txt`: the names of the tests that were red in the whole
  suite before this group (149).

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## What to judge

1. **Each step against its row** (`spec.md`): is what the row asks built, is the row's
   named test the row's claim, and where the build departs from the row, is the departure
   named in the row as it stands now?
2. **`isImpliedFree` in doubles, not only in the proof.** The proof's hypotheses are
   `L' ≤ L`, `U' ≥ U` and the two tests. In the code the difference and the quotient after
   the outward residuals are rounded to nearest, and τ = feasibility / max(1, |a|). Find a
   column the test accepts whose postsolved value lies outside its bound by more than the
   feasibility tolerance at some point of the box of the other columns: large magnitudes
   (a bound of 1e12 to 1e15, where one unit in the last place is above τ), tiny and huge
   entries, a residual with an error allowance, an infinite residual on one side, a row
   whose two bounds were rounded to one value, `-0.0`, a stored zero, a NaN. And the
   reverse: a healthy implied free column the test refuses (say how common on the planted
   family).
3. **The rule with a bounded column.** The bounds are dropped with the column and nothing
   records them. Attack each claim of the file's header ("Implied free columns"): the
   point, the optimum, the duals (the column's reduced cost 0 on the problem as given, at
   a bound or inside), the basis in its four forms (a basic column at a bound), the ray
   (`unboundedColumnRay`, `expandPrimalRay`: can a ray move a removed column past a finite
   bound?), chains (two singletons implied by each other; a column whose row-mates are
   themselves removed later, by P6, P5, P4, P3 or a singleton row, with what tolerance each
   carries), the claim "no circularity in mode `.full`" (read `runPasses` and every write
   of a working bound), `.reduceMILP` and `.boundsOnly`, integer columns among the row's
   other columns.
4. **Through the engines.** The rule is among the defaults, so this group changes the
   default presolve of every problem. Solve the 100 instances of the new family, and the
   mixed seven-kind family, with the default `Simplex` (both methods) and `InteriorPoint`
   (both crossovers): status, objective against the known optimum, the point's violation
   of the problem as given, the duals. Then with presolve off, and compare. Nobody has run
   this (the tests send the known point down and back).

## Open matters to judge, with your own measurements

A. **P6 takes columns that were planted so that it should not.** The author measured, and
   did not trace: beside the v0.1 rules P6 takes 1 of the 184 `.boundedSingleton` columns
   (seed 44), with the default rules 3 (seeds 41, 44, 95), and P6 alone fires 11 times on
   columns that were not planted (14 with the defaults). The bound of a `.boundedSingleton`
   cuts at least 0.003125 into the range its row implies over the bounds as given. Trace
   each of the three: which rule changed which working bound first, and is the cut bound
   then implied **by the problem as given** (the removal is right), or only by working
   bounds that are not valid for every feasible point (the removal is wrong)? The test of
   PRE-12.4 does not settle it: it sends the planted known point down and back, and that
   point lies inside every cut bound by construction. Settle it adversarially: for each
   such column change the objective so that the optimum pushes the column towards its cut
   bound, and compare the default engines with presolve on and off (status, objective,
   the column's value against its bound). A wrong answer here is the group's main risk.
B. **The author's finding 3, without a test:** after P6 takes a column, a later collapse
   of crossed bounds of another column of that row (`normalizeBounds`, the midpoint) puts
   that column outside the box the test read, and the postsolved value outside its bound
   by |a_ik / a_ij| times half the gap. Build it or show it cannot be built; measure the
   largest violation the tolerances allow.
C. **The finding kept red, `PRE12FindingTests`:** the nearest difference and quotient put
   the implied bound one unit in the last place inside the exact one. Is the description
   right, and does it ever reach an answer through `isImpliedFree` (matter 2)? Is "round
   the difference and the quotient outward as `LinearPropagator.impliedBounds` does" a
   sound other reading, and what would it change on exact data?
D. **G5 of the closing review of PRE-10.** Its test's model lost the wording the finding
   is about because P6 now takes a column of it; the model is now solved twice under the
   default presolve. The session moved the test as filed to
   `SlackColumnsReviewGapTests` and filed a variant in `SlackColumnsReviewFindingTests`
   (`…WithTheSecondBlockKept`). Is the variant the same finding? How many problems of the
   planted families are now solved a second time (the ray check or the point check of
   §7.5) that were solved once before this group?
E. **`PlantedColumnKind.allCases` is written out as five kinds, not all seven** (the
   author's open choice). Do the instances of every family an earlier group pins stay bit
   for bit (compare the generator's output before and after the group for the default
   kinds on some seeds: `before/Generators.swift` is the old file)? What breaks, or
   misleads, with `allCases` not listing every case?
F. **The tests.** Find the changes to `isImpliedFree`, to its tolerance and to the guard
   in `freeSingletonEntry` that no test notices.

## What to hand back

One report, in plain sentences, as your final message. Lead with the count of findings by
severity (critical, high, medium, low) and one line on whether the group can stand.

- A finding: what is wrong, where (file and function), a smallest example with its numbers
  as you measured them, and a Swift Testing test that fails on the code as it stands and
  says what should hold. Put each test in `findings/` as a file that compiles inside
  `pkg/Tests/ZTronLPCoreTests`, `pkg/Tests/ZTronLPSimplexTests` or
  `pkg/Tests/ZTronLPInteriorPointTests`, and say which. No locks, no `Thread.sleep`, no
  `@unchecked Sendable` in a test (the repository's lint refuses them).
- A gap in the tests: the change to the code that no test notices (a diff in `mutants/`,
  made with `diff -u` of the one file, so that `patch <file> < diff` applies it), and a
  test that passes on the code and fails on that change, with both runs in a log in
  `logs/`.
- A confirmation: what you checked and found right, and by which run or reading. Say
  "read, not run" where that is the case.
- Severity by consequence: a wrong answer returned as right is critical; a wrong status,
  dual, ray, basis or count, or a healthy case refused, is high; a weakness that needs
  constructed data is medium; wording is low. Do not raise a severity to make a point and
  do not lower one to be kind.
- Say what you did not check. Leave `pkg/Sources` as you found it when you end (restore
  every mutant).

Aim for 25 minutes; stop at 35 and report what you have. Do not repair anything: findings
and tests only. Your final message is the report itself; a report file may not survive.
