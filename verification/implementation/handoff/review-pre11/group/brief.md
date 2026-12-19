# Closing review of group PRE-11: rule P6, free column singletons, and its two repairs

You are the reviewer the rows name for this group (the whole group: steps PRE-11.1 to
PRE-11.6, and the two repairs that came between step 5 and step 6). The package is a linear
and mixed-integer solver in Swift 6 with Swift Testing. The group adds one presolve rule
(a free column singleton in an equation is removed with its row; its cost moves onto the
other columns of the row), its postsolve (value, dual, basis), and puts the rule among the
default rules. Before the last step two repairs were built on the owner's word ("Yes,
repair both first, then apply step 6"):

- **Repair A.** A cost the rule computes that is within the accounted rounding of its own
  update is written as 0 (`freeSingletonCostRounding`, `freeSingletonCost`), with a switch
  `Presolve.Options.zeroCost` (`.withinAccountedRounding`, the default;
  `.withinRoundingFloor`).
- **Repair B.** Both engines put presolve's ray (`Presolve.unboundedColumnRay()`) to
  `CompiledLP.rayCheck` on the problem as given before they answer "unbounded" from
  presolve's record of a column that improves forever, and solve again without presolve
  where the check refuses it (`Simplex.presolveRayHolds`, `presolveRecordIsRefused`,
  `refusedPresolveRay`, `unverifiedPresolveRay`; `InteriorPoint.solve` asks once before
  its iterations).

## Where you work

Only in this folder: `/private/tmp/claude-501/s/917492272677/scratchpad/review-pre11/group`.

- `pkg/` is a full copy of the package with the whole group applied (its build folder is
  cloned from an earlier state: the first build compiles the changed files). Build, run,
  change and break it as you like. `swift test --filter 'ZTronLPCoreTests.PresolveTests'`
  runs the rule's suite (204 tests, all pass). `ZTronLPCoreTests.PresolveReviewFindingTests`
  holds findings kept as failing tests (red on purpose, 39 issues). Through the engines:
  `FreeColumnSingletonsEngineTests`, `PresolveRayCheckEngineTests`,
  `PresolveRayCheckMeasurementTests` in `Tests/ZTronLPSimplexTests`, and
  `FreeColumnSingletonsInteriorPointTests`, `PresolveRayCheckInteriorPointTests`,
  `PresolveRayCheckInteriorPointMeasurementTests` in `Tests/ZTronLPInteriorPointTests`.
  The whole suite takes five minutes: run a target or a filter.
- `spec.md`: the specification's text: §4.1 (the ray check, with the revision for repair B
  and what was built), rules P4 to P6 of §7.2 (P6 with the revision for repair A and what
  was built), §7.4 (the order in a pass), §13.17 item 28 (what the two repairs may cost),
  and the six rows of the group, each with what was built and what its step review found.
- `notes.md`: the state of the rule as the group leaves it, for every later rule.
- `before/`, `after/`, `group.diff`: the files the group changed, before and after.
- `FreeColumnSingletons.lean` (the rule and its postsolve), `FreeColumnSingletonCost.lean`
  (repair A; section 9 is the absolute bound for a subnormal quotient), `RayCheck.lean`,
  and the compile outputs. Core Lean 4 only is installed (`/opt/homebrew/bin/lean`); there
  is no Mathlib.
- `step-reviews/`: the five step reviews (Opus 5.5 at high effort). What they found is
  known: do not report it again as yours. Judge whether what was repaired is repaired, and
  whether what was left open is rightly described.
- `author/`: the author's brief and six step reports, the brief of the repairs and the
  author's report of them (`repair-report.md`, with its measurements and its own list of
  deviations), and the exact-arithmetic scripts that were run before the proofs.
- `logs/whole-before-repairs.red.txt`: the tests that ended red in the whole suite after
  step 5, one name per line. `logs/whole-after-step6.red.txt` is added when the session's
  run of the whole suite on this state has finished (it may not be there when you start;
  do not wait for it).

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## What to judge

1. **The rule as built against §7.2 and §7.4**: what a free column singleton is (the
   predicate: active, continuous, both working bounds infinite, one entry that is not 0 in
   an active row, working bounds of the row equal), the reduction in doubles (the quotient
   once, each cost and the constant one fused operation, what is declined), its place in
   a pass and beside P5, rule 4 and P4, the mode `.boundsOnly`, `.reduceMILP`, integer
   columns, termination, chains (a singleton whose row-mate becomes a singleton), a row
   another rule later removes, relaxes or forces.
2. **The postsolve in doubles, not only in the proof**: the value (which stage, which
   order beside P5 in `undoRowDefinedColumns`), the dual (`writeFreeSingletonDuals`, before
   the reverse walk, in `expandDual` and in the basis expansion with duals), the basis in
   its four forms, `reduceBasis`, the count of basic columns, and what the proof assumes
   that the code may not hold.
3. **Repair A, to be attacked.**
   - Is the threshold as built what the proof's `Td` is, in every branch (the scaling of
     the larger factor, a product that underflows, a subnormal quotient, a quotient that
     underflowed to 0 under a cost that is not 0, the boundary at the smallest normal
     double, an entry that is subnormal, `-0.0`, a stored zero entry)? The proof takes
     rounding as a monotone odd function on the rationals: where is that not the double
     operation the code performs (the fused multiply-add, the product in the floor's
     branch, `ulp` of an infinity or of 0)?
   - Is there still an exact zero that is kept, or a kept cost with the wrong sign? Is
     there a real cost the default writes as 0 that changes an answer (a problem with an
     optimum answered at another objective, an unbounded one answered optimal, a dual that
     no longer proves the objective, a reduced cost of the wrong sign on the problem as
     given at the tolerance)? Give the smallest model with its numbers.
   - The postsolve "does not change": is the dual the engine returns for a problem where a
     cost was written as 0 still within tolerance on the problem as given, and the basis
     still the basis of the point? Chains: a cost written as 0 that is the cost of the
     next singleton (its quotient is then an exact 0: is `exactQuotient` right there?).
   - The switch: does `.withinRoundingFloor` reach the rule on every path (`Presolve.run`,
     the engines' own presolve calls, `.reduceMILP`)? Can a caller of the engines set it
     at all, and should the notes say so?
   - The 4 records the default leaves on the planted family (seeds 2, 37, 66): is the
     description "the data's own rounding" right? Look at one.
4. **Repair B, to be attacked.**
   - Is every "unbounded" that either engine now returns from presolve's record one whose
     ray passes `rayCheck` on the problem as given? Look for a path that still answers
     from the record unchecked: the simplex's two sites, `postsolved` called by others
     (branch and bound, the automatic solver, the interior point's crossover runs), a warm
     start, the second run without scaling, a limit hit during the second solve.
   - The second solve: does it carry the right warnings, events, timing and deadline; can
     it run twice or loop; what does a caller see who passed a warm start or a listener;
     what if the second solve itself fails or is stopped?
   - The interior point asks once before its iterations, which is not where §4.1's first
     paragraph put it (`spec.md` has the deviation). Find a model where that changes an
     answer or costs a solve that the simplex's placement would not: a reduced problem
     that is infeasible beside a refused record, a presolve that was stopped, a model with
     integer columns (the warning that is skipped for the second solve).
   - `Simplex.postsolved` gives a numerical failure (`unverifiedPresolveRay`) to a caller
     that did not ask first. Who calls it without asking, and what do they return?
   - What the repair costs: `notes.md` and §13.17 item 28 name the thin falls (a withdrawn
     claim again) and `min −1e-9·z` (answered "optimal" with objective 0, as without
     presolve). Is that list complete? Find other correct "unbounded" answers of the state
     before the repair that are something else now, and say what each is now. Is an
     objective test relative to the fall's own terms, for presolve's ray only, sound (it
     is not built; say what it would let through that it should not)?
5. **The rule among the defaults (step 6).** With the two repairs, is there still a model
   the default simplex or interior point answers wrongly because of P6 (status, objective,
   point, dual, basis)? Try: scaled models, maximization, range rows rounded to equations
   (finding F1 of the review of PRE-11.5, open), values that overflow (F1 of PRE-11.3,
   open), tiny entries inside a basis, a free singleton whose row has integer columns
   (`.reduceMILP`, branch and bound's use of presolve), warm starts through `reduceBasis`.
6. **The tests**: does each row's test hold the row's claim? Find the changes to the rule
   and to the two repairs that no test notices. The session's measurement tests
   (`PresolveRayCheckMeasurementTests`) pin numbers: are they the right numbers?
7. **The comments and doc comments** of the changed files: is each sentence true of the
   code? Two were corrected by the session after the proof of the subnormal branch
   existed (the file header and the doc of `freeSingletonCostRounding` in
   `PresolveRules+FreeColumnSingletons.swift`).

## Open matters to judge, with your own measurements

A. One test of another group turned red with repair B and nobody has edited it:
   `UnboundedClaimTests.findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees` (16
   issues; `Tests/ZTronLPSimplexTests/UnboundedClaimTests.swift`). What does it hold, is
   the new behaviour right there, and what is the smallest change that keeps what it
   holds? The author's proposal is in `author/repair-report.md`. One test turned green
   (`findingF1TheInteriorPointWithdrawsATrueClaim`): is it green for the right reason?
B. Finding G2's test (`anUnboundedAnswerCarriesARayThatPassesTheCheckOfTheProblemAsGiven`,
   now in `SlackColumnsReviewGapTests.swift`) passes at its guard since the repair (its
   three models are no longer answered "unbounded"). Does it still hold anything? Which
   test holds what it meant?
C. The open findings of the step reviews (PRE-11.1 F1, 11.3 F1, 11.5 F1 and three on
   wording; `notes.md`) were not repaired: the owner's word covered the two repairs and
   step 6 only. With the rule among the defaults, does any of them now reach a default
   answer? Show it through `Simplex.solve` or `InteriorPoint.solve` with the default
   presolve, with numbers, or say that you could not reach it.
D. The author's deviations, by its own report: the threshold in three corners; a
   singleton without cost writes nothing as 0; the interior point's placement of the
   question; the red runs of A and B taken with a temporary line that switched the old
   behaviour in. Is any of these a defect?

## What to hand back

One report, in plain sentences, as your final message. Lead with the count of findings by
severity (critical, high, medium, low) and one line on whether the group can stand.

- A finding: what is wrong, where (file and function), a smallest example with its numbers
  as you measured them, and a Swift Testing test that fails on the code as it stands and
  says what should hold. Put each test in `findings/` as a file that compiles inside
  `pkg/Tests/ZTronLPCoreTests`, `pkg/Tests/ZTronLPSimplexTests` or
  `pkg/Tests/ZTronLPInteriorPointTests`, and say which.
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
and tests only. Your final message is the report itself; write no report file.
