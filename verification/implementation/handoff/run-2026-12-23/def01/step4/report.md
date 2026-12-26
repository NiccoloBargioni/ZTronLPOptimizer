# Review of DEF-01.4 (the repair after postsolve)

Model: claude-opus-5-6. Tests: `ReviewDEF01Step4Tests.swift` (here and in TREE). Command of every RAN below:
`swift build --build-tests` (exit 0), `swift test --skip-build --filter ReviewDEF01Step4`; output `review.log`:
15 tests, 6 findings red (6 issues), 9 confirmations green.
`U` = `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift` (TREE lines).

## Findings

No critical: on default solves without a planted fault no answer was replaced (numbers under "Sound").

**High 1. The table of §4.2 is told that every postsolved answer is near** (`U`, the call of `resolved`:
`firstIsNear: true`, `secondIsNear: false` are constants). RAN, two tests:
- `aFarPostsolvedAnswerIsNotReturnedAsOptimal`: the first answer has a reduced cost of the wrong sign by 14.37
  (1.4e8 tolerances), the second solve ends at its iteration limit; returned: `.optimal`, violation 14.37, a warning.
  §4.2: "No answer comes back as `optimal` with a violation beyond the limit" (the owner's decision of Dec 6).
  The author's `aRepairThatIsNoBetterKeepsThePostsolvedAnswer` asserts the opposite.
- `aNearSecondAnswerReplacesAFarFirstOne`: the second solve is optimal and near (clean at 10 times the
  tolerances), the first is off by 4.2 in a dual; §4.2 returns the second, the repair returns the first, and its
  warning says the second "is no better". Seen only at `primalFeasibility` 5e-17.
The row's own words ("else the first answer with a warning") are what is built; §13.1 ("under the rule of §4.2")
and the group's note ("the repair follows the table of §4.2") say otherwise. The two texts have to be reconciled.
Reach: both by direct calls of `certifiedAfterPostsolve` with a wrong answer made by hand; not seen in a solve.
Before the group the same wrong answer came back `.optimal` without a warning, hence high and not critical.
Smallest repair (not built): measure both flags at `nearMissFactor` times the tolerances with `optimalityViolation`
and let the table's right column apply; the kept branch is then not always the postsolved answer.

**High 2. A near miss of the reduced answer excuses any violation the postsolve adds, in silence** (`U`, the
`if let reducedRun … != nil { return measured }`). `aNearReducedAnswerDoesNotExcuseAWrongPostsolve`, RAN, a whole
`Simplex(.dual, maxIterations: 1).solve` with the hook `.flipDual(step: 0)` on min -x0 - 5e-7 x1 - x2,
1e-20 x0 + x1 <= 1, 2 x2 <= 4, 0 <= x <= 10: the reduced answer is off by 5e-7, the expanded one by 0.5 (dual) and
2.0 (complementarity): `.optimal`, 0 repairs, no event, and the only warnings name 5e-7. The gate asks whether
the reduced answer violates, not whether it explains what was measured. The comment "misses the problem as given
by as much" is false for this case. Reach: needs a kept near miss (rare) and a faulty postsolve.
Smallest repair: skip only where each part of the expanded violation is within what the reduced one shows (for
instance clean at `nearMissFactor` times the tolerances), otherwise repair.

**Medium 3. The gate reads parts §4.2 never looked at.** `aReducedBasisThatIsShortIsNotPassedInSilence`, RAN: a
reduced basis with one basic entry too few (made by hand) gives basicCount -1 on both problems; `.optimal`, no
repair, no warning, no event. §4.2 reads primal and dual only, so nothing was said earlier either; the comment
"kept as near, with its warning" does not hold. Smallest repair: the gate reads `Simplex.unscaledViolation`.

**Medium 4. Three of four mutants survive the author's tests** (table below): the start from the expanded basis,
the deadline, and the second answer's own violation are not held by any test of the step that was run. Closed by my
confirmations `theSecondSolveStartsFromTheExpandedBasis`, `aPassedDeadlineStopsTheSecondSolve`,
`aNearFirstAnswerIsKeptBesideASecondThatViolates`.

**Low 5.** `theRepairsWarningComesAfterTheEngines`, RAN: the repair's warning stands before the engines' warnings in
the record; §4.2 puts it after them. Repair: append it last.

**Low 6.** `aShortBasisIsSaidInWords`, RAN: "-1 basic entries beyond one per row" for a basis that is short.

## The row against the code

| Clause | |
|---|---|
| on a violation, solve `original` without presolve | met, differently: also without scaling (§4.2's second run), where `presolve: false` alone would scale; not on every violation (the gate, high 2) |
| from `.basis(expanded)` | met (mutant M3); a node's start keeps `.incremental` (read) |
| `.optimal` without violation is returned | met |
| else the first answer with a warning | met as written, against §4.2 when the first is far (high 1); a certified claim replaces it (choice b) |
| `.postsolveRepaired` with the rules that fired | met; not recorded where the gate skips |
| `aCleanRunRepairsNothing` | met by the author's green log; I did not run that test |

§4.2 line by line, first answer near: optimal and clean -> second (RAN); optimal with a violation -> first (RAN);
limit or stop -> first (RAN); failure -> first (read); certified claim -> second (read); uncertified -> first (read).
First answer far: the column is never used.

## Open choices
- (a) no repair of a miss the reduced answer already has: keep the idea, not the test as built (high 2, medium 3).
- (b) a certified claim replaces the answer: keep; it is §4.2's row and the certificate is checked on `original`.
- (c) counts of both solves: keep; it is §4.2's text.

## Sound
- `everyTurnedStepOfTheSmallFamilyIsRepaired` (60 LPs with a free, a fixed column, a ranged row, equations, an empty
  row, both senses, both methods): 120 clean solves, 0 repairs; each step turned in turn: 128 repaired, 830 without
  a violation; all 958 answers hold and have the optimum of the solve without presolve.
- No false alarm: 150 LPs with singleton rows of coefficient up to 1e5, 24 solves where a row could enlarge a bound miss, 24 with
  bounds crossed within the tolerance: 0 repairs, statuses equal to the solve without presolve.
- A basis one short or one over starts the second solve and is repaired. Every rule has one name.

## Mutants (all four in one build, `scratch/mutants.log`; tree rebuilt clean after)
| Mutant | author's tests | mine |
|---|---|---|
| M1 the second answer's own violation not read | survives | killed |
| M2 the gate off | killed by `aMissThatThePostsolveDidNotMakeIsNotRepaired` | not run against |
| M3 second solve starts cold | survives | killed |
| M4 second solve without deadline | survives | killed |
Author's tests run against them: `aWrongPostsolvedAnswerIsSolvedAgain`, `aRepairThatIsNoBetter…`, `aMissThat…`,
`aFlippedDualIsRepaired`. `aCleanRunRepairsNothing` was not run against them; it starts no second solve.

## Seen in step 2
At a primal tolerance below rounding (5e-17) the complementarity part reports the whole reduced cost (4.2) for a row
one rounding off its bound, although nothing is violated in the primal or dual part.

## Not checked
The cost of a second solve on a large model (no bound but the caller's limits); a cancellation; a second solve that
throws a `SolverError` (it would leave the solve, as in §4.2; read); a certified claim of the second solve by a run;
netlib and the whole target; a release build; a problem with its own scale factors (read: not measured); the
branch for `.incremental` by a run.
