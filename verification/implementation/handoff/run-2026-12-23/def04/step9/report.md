# Review of DEF-04.9 (the final check in BranchAndBound), by claude-opus-5-6

Tree: /private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg (state after step 10). Tests: `Tests/ZTronLPBranchAndBoundTests/ReviewDEF04Step9Tests.swift`, copy in `findings/`; runs in `review.log`. Probes, mutants and their logs in `scratch/`. "RAN" = executed here; "read" = from the source only. "Before" = the same build with `FinalCheck.refusal` returning nil (mutant 1).

## Findings

No critical finding: no way was found to get a point past the check that `IncumbentRule` does not admit on the problem as given, or an objective more than 1e-9·max(1,|v|) away.

### High 1. A pure LP that the engine solves is now a failure of the default search (RAN)
`BranchAndBound.swift` 519-532 with the pure-LP path (`if !lp.hasIntegerColumns`). Test `aPureLPThatTheEngineAloneSolvesIsNotAFailureOfTheSearch`.
On that path the root's point is the answer. It comes from one engine run at the engine's *scaled* tolerance, unrefined, and was never admitted before. The check reads it at 1e-7 *unscaled*.
Model: 3 columns, 2 rows, random, nothing planted. `Simplex(.primal)` alone: optimal 4088.711112968, point admitted. `BranchAndBound()` before: optimal 4088.711112967, one row missed by 7.7e-5 against a side of 46,230, which is 0.0017 of what the exact checker of §13.4 accepts. Now: numerical failure, no point.
Rate (`scratch/ratios.log`; 2,000 random LPs, rows over about 7 decades, deterministic, 1,999 answered `.optimal` before):

| engine | refused now | of these the exact checker accepts | rejects | engine alone gives an admitted optimum |
|---|---|---|---|---|
| primal (default) | 32 | 31 | 1 | 30 |
| dual | 50 | 48 | 2 | 47 |

The interior point as node engine: 14 of 1,000 refused (`fuzz2.log`). 60 LPs with column bounds up to about 1e5 ("lpbig") and the netlib fixtures: none refused (degen2 hit my 5 s limit). `Automatic()` does not send LPs here; a caller of `BranchAndBound` does.

### High 2. One candidate outside the problem as given ends the whole search (RAN)
`TreeSearch.expand`/`isFeasible` admit on the presolved copy, whose redundant rows are freed; `finished` then refuses. Test `aCandidateTheProblemAsGivenDoesNotAdmitDoesNotEndTheSearch`.
Real engine, nothing planted: 6 columns, a bound 1/3 written 0.3333333, 3·x0 = y, and 6·x0 + w <= 2.9999998, which the bounds imply. With `Simplex(.dual)` a node LP has x0 = 1/3, 3.3e-8 over its bound (within tolerance) and 2e-7 over the freed row. Before: optimal -20.8, 0.067 of the exact checker's limit. Now: numerical failure, though (0.3333333, 1, 1, 1, 7, 0) has the same objective and is admitted.
Rate in that family (1/d bounds with 7 or 8 decimals): dual 14 of 2,000 (seeds 0-1999) and 4 of 1,500 (2000-3499), all 14 accepted by the exact checker; interior point 2 of 1,000 and 2 of 1,500. **Default engine (primal): 0 of 3,500**, and `presolve: .reduce`: 0 of 3,500 (its offers are admitted on the original). In 3,000 other models (rows over many decades, scaled flows with big-M rows) the check refused one, mipwide 647, for all three engines; I did not look at whether that model came out with integer columns.
Many-decade and big-M models do fail, but in the older failure "a node LP solution is integral ... no integer column is left to branch on" (1 to 19 per 1,000), untouched by this step. The 4-column model of §13.17 item 75 (c) ends in that older failure too, in all three settings, with no final-check event; this lane does not have the checkout's repair (`solveWhole`).

### High 3. An objective whose terms cancel is refused at an exact point (RAN)
`FinalCheck.refusal`, `limit`. Test `anObjectiveWhoseTermsCancelIsNotAFailure` (M = 1e7, 1e9, 1e12; 18 of 18 solves fail).
min 0.1x + M·a + 0.3y - M·b, a = b = 1, optimum 0.37. M = 1e4 to 1e6 passes; from M = 1e7 every solve is refused: reported 0.3700000010430813 (off 1.04e-9). At 1e12 the report is 0.3699951171875 (off 4.9e-6). The same as a pure LP, with an integer a and b, under `.reduce`, and with fixed costs of M and an objective constant of -M. No cancelling *columns* are needed: a constant that offsets costs of 1e7 is enough.
It depends on the order: with M and -M next to each other the plain sum is exact and all pass. The doc of `finalCheckObjective` ("Protects: ... from being refused for the rounding of a plain sum") is false for these.

### Medium 4. The row's tests do not hold "on the problem as given" (RAN)
Mutant 2 (`on: lp` in `finished`, the presolved copy) leaves all 6 `FinalCheckTests` green; so do a check only where the status is `.optimal`, a hard-coded 1e-7 for the engine's tolerance, and `objective: nil` handed over by `finished`. My confirmation tests kill all four (`aRowThePresolveFreedIsCheckedAsGiven`, `aStoppedSearchIsCheckedAndARefusedPointIsNotShown`, `theToleranceIsTheEngines`, `theReportedObjectiveIsComparedAtOnePartInABillion`), so there is no failing test for this one: the gap is closed by keeping them.

### Low 5. README (RAN)
The `BranchAndBound` row lists what ends a solve with `.numericalFailure`; the final check is not there. Test `theReadmeNamesTheFinalCheckAmongTheNumericalFailures`. Read, no test: `IncumbentRule`'s doc says it is measured on the working problem, and `TreeSearch.isFeasible`'s doc that a miss of a freed side is not seen; both are now incomplete.

## The two older tests
1. `theAnswerIsMeasuredOnTheProblemAsGivenNotOnTheTightenedCopy`. Pinned: §4.3, `violation` is measured on the problem as given. A stand-in answers x = 1.6 for 2x <= 3. Before: `.optimal`, x = 1.6, rows violation 0.2. Now: the failure, no point, no violation. The refusal is right; 0.2 is no answer. The pin is not obsolete: `theToleranceIsTheRulesOnTheProblemAsGiven` holds it at x = 1.5 + 4e-8 (row 8e-8, bound 0). Suggested edit: that value. Can a real engine meet the refusal? Yes, on pure LPs, by much smaller misses (High 1), mostly healthy.
2. `aPointTheProblemAsGivenDoesNotAdmitIsRefused`. Pinned: `feasibilitySearch` tests the point again on the problem as given. Its claims still hold; only the premise (the inner run returns the point) is red. The outer answer is `.infeasibleOrUnbounded` before and now, so on this path a caller sees no change. But the test no longer kills the mutant it names: with that admission removed (mutant 19) the result is the same as without the mutant, because the inner run has no point any more. A caller's ordinary solve can meet the mechanism with a real engine: High 2, seen with the dual simplex and the interior point, not with the default.

## Row against code
| Clause | |
|---|---|
| `IncumbentRule.admits` on the problem as given | met (`on: problem`); not held by the row's tests (Medium 4) |
| objective recomputed by Neumaier summation | met |
| equal to the reported one to 1e-9 relative | met differently: absolute below 1 (sensible; a reported 0 has no relative distance); refuses healthy answers (High 3) |
| else `.finalCheckFailed` | met: one event, one warning, status, `.finished` event |
| count `finalChecks` | met: 1 with a point, 0 without |
| 50 small MILPs, `finalChecks == 1`, no event | met, RAN |
| hook moves one integer value by 0.5: failure and event | met, RAN (a `TaskLocal`, not a property) |
| §13.4 "at return from every search strategy" | `CPSAT` run alone has no such check (read); outside the row |

The author's open choices 1 to 5 are sound. Choice 6 (the engine's tolerance) is right in the tree and wrong in units on the pure-LP path (High 1).

## Sound (all RAN)
- The check earns its place: on a 3-column LP `Simplex(.dual)` as node engine ends 8.4e-5 past a side of 1.59 (53 times the exact checker's limit), objective 4e-4 off, and that was `.optimal` before. Test `aWrongPointOfARealEngineIsNotReturned`.
- Edges both ways for point and objective; maximization with a constant under both presolves and both simplex methods (80 solves); a node limit; infeasible, unbounded without and with a point.
- A refused answer shows no point, objective, gap or violation; bound and history stay.

## Mutants
Killed by the author's tests: no check, no objective comparison, limit purely relative, 1e-6, event lost, point kept, objective and gap kept, count always 1, plain sum, no sign flip, constant lost, no admission, Neumaier branches swapped.
Not killed by `FinalCheckTests`: the four of Medium 4, and a fixed 1e-5 for feasibility. All five are killed by my confirmations. Survives everything: mutant 19 (above).

## Smallest repairs (NOT left in the tree)
- **High 1 to 3, tried together as mutant 20:** where `admits` refuses, still accept a point within §13.4's own acceptance (1e-6·max(1,|side|), integers exact); objective limit max(1e-9·max(1,|v|), (n+2)·2.2e-16·(|c0| + sum |c_j x_j|)). The three finding tests turn green; the 31 + 48 + 14 healthy answers come back; the 3 points the exact checker rejects stay refused. It turns red two of my tests that pin today's edge (`theToleranceIsTheRules...`, `aRowThePresolveFreed...`) and the author's `theObjectiveIsSummedWithItsRoundingKept` (0 reported for 1 at terms of 1e16). `aPointTheProblemAsGiven...` turns green again. It loosens what the search calls an answer: the owner's choice.
- High 3, alternative (not tried): report the compensated sum when the difference is within that rounding, instead of the plain one.
- High 1, alternative (not tried): on a refusal at the root of a pure LP take the engine's whole, refined solve; it has an admitted optimum on 30 of 32 and 47 of 50.
- High 2, alternative (not tried): admit on `problem` in `expand` and `isFeasible`; without `solveWhole` such a leaf ends in the older failure, so it belongs on top of the checkout's repair.

## Not checked
MIPLIB or any corpus instance through the check; a release build; the whole test targets (the author's numbers taken as given); cuts or `SearchOptions` on; the state merged with the checkout, whose `BranchAndBound.swift` differs; step 10's `Portfolio` beyond its 5 tests, which ran along green.
