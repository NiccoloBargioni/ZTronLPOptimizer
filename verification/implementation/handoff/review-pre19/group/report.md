# Review of group PRE-19 (simplex round trips and the zero-pivot basis)

Reviewer: Opus 5.5 at medium effort, 2026-12-14, 22:14 to 22:24 on its own clock (138,251
tokens). The reviewer cannot write a report file; the session wrote this one from the
reviewer's final message, with the session's rerun at the end. Nothing was repaired. The
reviewer's copy of the sources is the checkout's, file for file, and the group's test file
is as applied.

**Counts: critical 0, high 1, medium 1, low 1. 3 gaps closed by green tests. No wrong
answer found anywhere.**

## Findings

**1 (high by the reviewer's scale: a test that cannot fail on the presolve's account).**
`hilbertRoundTrips` (PRE-19.6). The presolve removes nothing on any of the 16 Hilbert
models (orders 3 to 6, every form), so both solves run the same model on the same path and
the difference is 0.0 by construction. None of the reviewer's four breaks of the postsolve
turned it red. The test is the row as written, and the author had said so; the row's claim
is empty on these models.
- Test: `HilbertRoundTripFindingTests/thePresolveRemovesSomethingOnAHilbertModelOfTheRow`, red.
- A version that does exercise the presolve, green, kept as a confirmation
  (`PresolveRoundTripOtherOptionsTests/plantedHilbert`): 14 planted columns of every kind on
  Hilbert bases of orders 3 to 8 (a Hilbert base cannot carry a planted row); the presolve
  removes something on all 24 models, largest relative difference 1.56e-15, 0 iterations
  from the postsolved basis.

**2 (medium). In the family, a listed plant does not always make its rule fire.**
`theFamilyIsPlanted` (PRE-19.1) checks that each kind is listed; §10 says of planted
structure "the rule must find it". Under the default presolve, on four of the 60 debug
instances a rule never fires: seed 2 (dominated columns), seed 41 (duplicate rows), seed 52
(slack columns and duplicate rows), seed 53 (duplicate rows). In the family of 300:
dominated columns fires on 299, slack columns on 297, duplicate rows on 292. Not looked
into: another rule may remove the plant first.
- Test: `PlantedFamilyFiringFindingTests/everyPlantedKindsRuleFiresOnTheInstance(_:)`, red
  (5 issues over the 4 seeds).

**3 (low: the session's own count in the brief).** The brief said 14 of the seeds 0 to 299
lack a kind. The builder passes over 11 of them (12, 92, 93, 129, 145, 151, 172, 173, 218,
253, 289; and 306 before the family of 300 is full). The session's probe had counted
missing kinds, not instances: 14 kinds are missing over 11 instances. The session
corrected the row and the group's note. No test.

## Breaks of the postsolve, and which tests noticed

Each in `Presolve.swift` of the reviewer's copy, run alone and undone (`logs/break*.txt`).

| Break | The group's tests | The reviewer's gap tests |
|---|---|---|
| 1. A redundant row's logical set `.atLower` (one basic too few) | none reached an expectation: the debug build stopped on the assertion `expandBasis: 15 basic columns for 19 rows`. A release build has no such assertion. | — |
| 2. The forcing row's exchange turned off | 19.4 red: 45 issues, up to 21 dual and 5 primal iterations. 19.5 (netlib) stayed green. | — |
| 3. A dominated column's value + 1 in `expandPrimal` | 19.2, 19.3 and 19.5 red; 19.4 green, as expected | the basis test red |
| 4. A redundant row's dual set to 0.5 in `expandDual` | all six green | only the dual gap test red |

## Gaps closed (green tests, `PresolveRoundTripGapTests`)

- **The expanded duals are not checked by the group** (the design's "expanded duals
  feasible and complementary"): break 4 passes all six tests.
  `theExpandedDualsAreFeasibleAndComplementary(_:)` checks the sign against finite bounds
  and complementarity to 1e-7·max(1, |objective|) on the minimization instances: 48
  instances, largest product 2.0e-14 (240 instances and 2.9e-14 at a count of 300). Red
  under break 4.
- **The loader of a starting basis repairs a broken one**: it fills missing basics with
  logicals and corrects nonbasic statuses. With one basic logical removed from the
  postsolved basis on 20 instances, 17 still end optimal in 0 iterations
  (`theOracleOnABasisOneLogicalShort`). So 19.4 alone does not see a defect in the count of
  basics; in a debug build only the `expandBasis` assertion does.
  `thePostsolvedBasisIsABasisAsReturned(_:)` checks the returned basis itself: exactly m
  entries basic, the list matches them, every nonbasic structural column on its bound (55
  instances; 288 at 300). Red under break 3.
- **No check that each rule fires on the family**: `everyDefaultRuleFiresOnTheFamily`
  asserts each rule P2 to P8 fires somewhere in the family and prints the instances where
  one does not.

## Confirmed

- **The family of 300**, in a debug build with the count set to 300 and set back
  (`logs/family-of-300.txt`): seeds 0 to 311, 12 passed over; 19.2 and 19.3: largest
  relative differences 4.26e-14 and 2.31e-14, 12 second solves; 19.4: 288 bases asked
  without a second solve, 0 iterations, both methods. All green.
- **Beyond the family**, all green (`PresolveRoundTripBeyondTheFamilyTests`,
  `PresolveRoundTripOtherOptionsTests`): seeds 300 to 419 of the recipe, both methods
  (1.59e-14, 0 iterations); one plant kind at a time (150 instances: 1.9e-15, 0
  iterations); netlib with scaling `.none` and `.equilibration` (2.0e-16, 0 iterations).
- Each test's tolerance is its row's; both methods; the counts 60 and 300; the builder is
  the recipe of `EveryPlantAtOnceEngineTests`. The author's printed lines reproduce
  exactly.

## Not looked at

A release build (the path without the `expandBasis` assertion is inferred, not run); breaks
of the duplicate-row, duplicate-column, slack and free-singleton basis steps; whether the
four seeds of finding 2 lose their plants to another rule; pricing and perturbation
options other than the defaults.

## The session's rerun (22:25)

The five test files filed in `Tests/ZTronLPSimplexTests/` as delivered and run on the
checkout with `--filter "PresolveRoundTrip|HilbertRoundTripFindingTests|PlantedFamilyFiringFindingTests"`:
16 tests in 6 suites, the two finding tests red (1 and 5 issues), 14 green
(`logs/checkout-rerun.log`). The project's lint has its two older lines only.
