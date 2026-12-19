# PRE-11: two repairs, then step 6 (brief for the group's author, 2026-12-12, late)

You built PRE-11.1 to PRE-11.6 as kits. Steps 1 to 5 are reviewed and applied to the
checkout. Step 6 was held back because of your finding of PRE-11.2 (a cost that is 0 in
exact arithmetic written as its rounding, read as a column that improves forever, returned
by the engines as "unbounded"). The owner was asked whether the ray check and the
rounding-cost repair should be built before step 6 and answered:

> "Yes, repair both first, then apply step 6"

That word covers these two repairs and step 6. It covers no other finding: do not repair
anything else you see (report it).

## Where you work

- Your scratch package, as before: `/private/tmp/claude-501/s/917492272677/scratchpad/pre11/pkg`.
  **Its `Sources` and `Tests` were replaced by the checkout's as they stand now**: your
  steps 1 to 5 as applied, plus the tests filed from the five step reviews
  (`PresolveReviewFindingTests.swift`, `PresolveTests+ReviewGaps.swift`) and two new engine
  test files (below). Your step-6 kit is untouched in `pre11/kits/PRE-11.6`, and as a diff
  against step 5 in `pre11r/brief/PRE-11.6-kit.diff`.
- The base you build on: `/private/tmp/claude-501/s/917492272677/scratchpad/pre11r/base-Sources`
  and `base-Tests` (equal to the package now). Do not change them.
- Your kits go to `/private/tmp/claude-501/s/917492272677/scratchpad/pre11r/kits/<NAME>/`, with
  `<NAME>` = `REPAIR-A`, `REPAIR-B`, `PRE-11.6`, in that order. Each kit: `files/` with the
  **complete** Swift files that differ from the base after that package (cumulative, the
  repository's relative paths), `red.log`, `green.log`, `report.md`.
- Never write into `/Users/admin/Documents/ZTronLPOptimizer` (read it freely). No commits.
- This brief's folder (`pre11r/brief/`) has: `spec-revisions.md` (the specification's text
  for both repairs, written before this build: it is the rule), `FreeColumnSingletonCost.lean`
  (the proof of repair A, compiled clean), `RayCheck.lean`, `FreeColumnSingletons.lean`,
  `exact-cost.py` (the exact arithmetic that was run first), `PRE-11.6-kit.diff`.

## Repair A: the rounding cost (specification §7.2, P6, as revised)

In `freeColumnSingletons()`, where the cost of another column k of the row is computed as
`fl(c_k − q·a_ik)`:

- **Default:** a cost with `|cost| ≤ 2⁻⁵³·fl(|q·a_ik|)` is written as `0` (`+0.0`).
- **A switch, `Presolve.Options.zeroCost`**, an enumeration with two cases:
  `.withinAccountedRounding` (the default, the rule above) and `.withinRoundingFloor`, whose
  threshold is the default's plus `CompiledLP.roundingFloorUnits` units in the last place of
  the larger of `|c_k|` and `|q·a_ik|`. Every existing call (`.init(rules:)`, the engines'
  default) keeps compiling and gets the default.
- Proved (`FreeColumnSingletonCost.lean`): every cost that is 0 in exact arithmetic is
  written as 0 (`exact_zero_is_caught`); a cost that is kept has the sign of the exact cost
  (`kept_cost_has_the_exact_sign`); a cost written as 0 is within
  `((1 + u)² + 1)·u·|q·a_ik|` of the exact one (`written_zero_is_near_zero`); the floor
  forms. Cite the theorems where the code rests on them. If you find the rule or a theorem
  wrong for doubles (subnormals, overflow), say so with the smallest example and build the
  nearest correct thing; do not bend a test.
- The guard for values that are not finite, the recorded step, and the postsolve do not
  change. The row's dual stays `q`.
- Literals: the repository's literal lint (`bash Scripts/lint.sh`, group DEF-14) must print
  exactly what it prints on the base (two known lines about `UnscaledResolveTests.swift`).
  Register a constant the way `Sources/ZTronLPCore/Constants.swift` does if the lint asks.
- Bring the doc comments up to date (the file header's paragraph on the finding becomes the
  rule; `Presolve.Options`).

**Defect tests, filed before this build; they must turn green with their text unchanged**
(`Tests/ZTronLPCoreTests/PresolveReviewFindingTests.swift`; do not edit that file):
`aCostThatIsZeroInExactArithmeticDoesNotMakeAColumnImproveForever`,
`aCostThatIsZeroInExactArithmeticIsWrittenAsZero`. The third,
`noColumnOfAPlantedProblemIsRecordedAsImprovingForever` (12 issues on the base), runs with
the default case: report how many issues are left and on which seeds (your count said 3 of
the 12 are the data's rounding).

**Your own pin of the old behaviour**,
`demonstration_aCostThatIsZeroInExactArithmeticIsLeftAsItsRounding` in `PresolveTests.swift`,
describes what is no longer true: rewrite it as a test of the rule (name and comment too),
and say so in the report.

**Tests to add** (a new file `Tests/ZTronLPCoreTests/PresolveTests+ZeroCost.swift`, an
extension of `PresolveTests`, or in your section of `PresolveTests.swift`):
- by hand: the review's model (`min x + t`, `3x + 3t = 6`, x ≤ 5, t free): the cost of x is
  exactly 0, nothing is recorded with rule 4, with P4, with the default rules and P6; with a
  second row P5 takes x;
- a family with exact zeros (as `exact-cost.py` builds them: `c_j = p·2^e1`, `a = d·2^e2`,
  `w = d·t·2^e3`, `c_k = p·t·2^(e1−e2+e3)`, integers small enough to be exact): every such
  cost is written as 0; and a family of costs that are not 0 exactly (integers, so the exact
  sign is computable in integer arithmetic): a kept cost has the exact sign;
- the switch, both ways: a model where the default keeps the cost and the floor writes 0
  (a cost whose data is one or two units in the last place off the product), and the planted
  family under `.withinRoundingFloor` (how many of the 300 runs still record a column);
- a cost that is truly small and not rounding stays (for example 1e-12 beside a product of
  1): the rule does not eat a real cost.

**Measure and report** (the owner's rule: a defense is reported with what it costs):
on the 100 planted instances, for both cases of the switch: how many costs P6 writes, how
many are written as 0, the largest magnitude written as 0, how many of the 300 runs still
record an improving column and on which seeds; and on a family without planted free
singletons (the default rules on `plantedInstance`-style instances or the generator's
plain constructed ones, whichever fires P6 at all): how many costs are written as 0.

## Repair B: presolve's ray goes through the ray check (specification §4.1 as revised)

Both engines answer "unbounded" from presolve's record (`unboundedColumn`) without the
check every other "unbounded" passes (finding G2 of PRE-10's closing review). Measured on
your step-6 kit before this brief: the simplex answers "unbounded" on 9 of the 100 planted
problems with both methods, **and the interior point on the same 9**.

- The rule: before an engine answers `unbounded` from the record, the ray
  `pre.unboundedColumnRay()` is put to `original.rayCheck(_:tolerance:)` on the problem as
  given, with the dual feasibility tolerance the engine's own check uses. Passes: as
  before. Fails (or there is no ray): the record proves nothing; **the problem as given is
  solved again without presolve, that run's answer is the answer, and a warning says so**
  (the simplex already does this for presolve's "infeasible": the same shape).
- Sites: `Sources/ZTronLPSimplex/Simplex.swift`, the `.solved` branch (about line 265) and
  the postsolved answer (about line 882, including the `withdrawn` case); and
  `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`, the `.solved` branch (about line 169)
  and the converged branch (about line 274). `InteriorPoint+AnswerCheck.swift:123` also
  reads the record: say what it needs, change it only if the rule requires it.
- Nothing else about the interior point's "unbounded" changes (it has a point and no ray:
  that is another open item, not this repair).
- Comments at the sites and the doc comments that describe them brought up to date.

**Defect tests that must turn green unchanged:**
- `anUnboundedAnswerCarriesARayThatPassesTheCheckOfTheProblemAsGiven`
  (`Tests/ZTronLPSimplexTests/SlackColumnsReviewFindingTests.swift`, red on the base; do
  not edit that file);
- after step 6: `Tests/ZTronLPSimplexTests/FreeColumnSingletonsEngineTests.swift` and
  `Tests/ZTronLPInteriorPointTests/FreeColumnSingletonsInteriorPointTests.swift` (new,
  green on the base because the rule is not among the defaults; red on your old step-6
  kit: simplex 20 issues, interior point 10). Do not edit them.

**Tests to add** (new files, for example `Tests/ZTronLPSimplexTests/PresolveRayCheckEngineTests.swift`
and `Tests/ZTronLPInteriorPointTests/PresolveRayCheckInteriorPointTests.swift`):
- a record whose ray passes is still answered `unbounded`, and the simplex returns that ray
  (an empty column with a real cost; a slack moving with it);
- a record whose ray the check refuses gets the status of the run without presolve and the
  warning, in both engines (the thin falls of `UnboundedClaimTests.thinFalls` are such
  models: `min −c·x`, `−k·x + y = 0`);
- no second solve where there is no record.

**Measure and report, with numbers:** which answers of the base change. At least: the four
thin falls, both methods and the interior point (base answer, new answer); the unbounded
models the suites generate (`InstanceGenerator.unbounded`, the 20 of STB-01 if they are
reachable): how many were `unbounded` on the base and how many still are; how many second
solves happen on the planted family after step 6. An answer that was a correct "unbounded"
and is now something else is a cost of this repair: list every one.

**Tests of other groups:** run the filters `ZTronLPCoreTests`, `ZTronLPSimplexTests`,
`ZTronLPInteriorPointTests` and `ZTronLPOptimizerTests` on the base and after each package
(the parser `/private/tmp/claude-501/s/917492272677/scratchpad/tools/red.py <log>` lists the
red tests of a log). List every test whose colour changed, either way. Do not edit a test
of another group: report it with the smallest change you would propose.

## Step 6 again

On top of the two repairs, your step 6 as you built it (`PRE-11.6-kit.diff`): the rule in
`.all`, the two tests you brought up to date, `aSingletonInAnInequalityRowIsLeftAlone`,
`freeSingletonsAreInTheDefaultRules`. The two engine test files must be green. Report the
before and after of the four filters as above, and what the invariant suites say.

## Rules of the run

- One package at a time, in the order A, B, step 6; finish and write a package's kit before
  the next. A red run first (`red.log`: the defect tests and your new tests failing on the
  code before the package), then the code, then `green.log`.
- Aim at 8 minutes a package. If a package passes 8 minutes, finish it and say how long it
  took. Stop at 40 minutes in all and report what is done.
- No sub-agents, no mutation runs, no whole `swift test` (the session runs it): filters only.
- Your final message is the report (I save it; you cannot rely on a file reaching me):
  per package what was built, the decisions you took that the rule left open, the
  measurements above, the colour changes, what you did not check, minutes used. The same
  text as `report.md` in each kit.
