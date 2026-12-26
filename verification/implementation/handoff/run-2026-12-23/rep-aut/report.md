# rep-aut: the two findings of AUT-01 (§13.17 item 62 (a))

Repair agent, model claude-opus-5-6. PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg`.
Written as the work goes; the newest state is at the end of each section.

## (a1) One model, two answers

**Cause (confirmed).** `CPModel.scaledFloor` rounds a fractional side inward with an absolute snap of 1e-9
of the row's integer unit; branch and bound admits a point that misses a side by 1e-7·min(1, largest
coefficient) + 2.2e-12·Σ|a_ij x_j| (`IncumbentRule.admits`). Between the two lie the models of the finding.
Probe before the change, 162 models, 20 solves by `Automatic()` each at 2 and at 8 threads: two answers on 43.
Red test: `S/logs/red-before.log`.

**Repair.**
1. `Sources/ZTronLPCPSAT/CPModel.swift`, `sideAllowance`, `wholeSide`: a side is read as the outermost whole
   activity that the rule for incumbents admits there; the part for rounding is capped at 1e-6 of a unit
   (the presolve's `integerSnap`), because the letter of the rule moves whole sides from 4.5e11 on.
   `scaledFloor` keeps its arithmetic (its own tests stay as they are).
2. `Sources/ZTronLPCPSAT/LPRelaxation.swift`: the relaxation reads its rows with the same function.
3. `Sources/ZTronLPCPSAT/WholeSides.swift` (new, `package`): `CPSAT.withWholeSides`, the model with every
   side in doubt replaced by the whole activity; `nil` where there is none.
4. `Sources/ZTronLPOptimizer/Automatic.swift`, `Portfolio.swift`: both members, and branch and bound alone at
   one thread, solve that model; the final check and the stated violation are on the model as given.
5. The loader finds "no whole activity between the two sides" (the 2·Σx = 41 model of item 62 (b)).

**Exact arithmetic.** `S/lean/WholeSides.lean` (compiled clean at 03:16 UTC, before the code; axioms propext,
Classical.choice, Quot.sound): `a_point_of_the_reading_is_admitted`, `an_admitted_point_is_in_the_reading`,
`admitted_iff_read`, `a_whole_side_stays`, `nothing_between_the_sides`, `a_whole_side_is_read_alike`; refuted:
`the_snap_does_not_read_what_the_rule_admits`, `the_rule_is_not_a_threshold`,
`the_letter_of_the_rule_moves_whole_sides`, `a_tolerance_of_a_unit_reads_otherwise`.

## (a2) The optimum of a large integer box

**Cause (confirmed).** `IncumbentStore.checkGap` raises the stop flag as soon as incumbent − bound is at most
1e-4·|incumbent|: 1e6 whole steps at 1e10. The first incumbent of a lower-bound-first worker ends the search.

**Repair.** In CP-SAT, not in the facade (the finding asks `CPSAT(deterministic: true)` alone too, and a facade that
waits for the other member could wait without end). Within the relative gap the workers search on until the gap is
closed, each for at most as much work again as before, or 100,000 propagations / 1,000 simplex iterations where that is
more; counted, not timed. The columns of the objective head for the objective's end from there on. A limit, a
cancellation or a spent allowance within the gap still gives `.optimal` with the proven bound.

## Measurements

(probe: `S/authors/scratch/probe/`, the two changed modules compiled on their own and linked with the package's objects;
debug; "before" is the same program on `S/base`)

| set | models | before | after |
|---|---|---|---|
| `near.jsonl`: sides 4e-9 … 1e-1 off a whole activity, 20 × `Automatic` at 2 and 8 threads | 162 | two answers on 43 | 0 |
| `near2b.jsonl`: large sides, 0.1x+0.1y, 37.3x+37.3y, 5 × at 2 and 8 | 177 | (`Automatic` not run on these before) | two answers on 0 |
| `rand.jsonl`: random sides 1e-10 … 1e-4 off; not the optimum over the points the rule admits (exact fractions) | 600 | CP-SAT 85, `Automatic` 83 / 85, B&B alone 4 | 0, 0 / 0, 4 |
| `box.jsonl`: large boxes, a row across them, steps of 1e-6 | 21 | optimum lost in many runs | exact in all runs but "3 cols 1e9 mixed signs" (B&B's own gap) |
| `cost.jsonl`: random knapsacks, covers, general rows, costs 1e4 … 1e6 (nothing within the gap before the proof) | 60 | | conflicts, propagations, LP solves the same on 59 of 60; the 60th runs into the 20 s limit both times |
| `const.jsonl`: the 60 models of `cost.jsonl` with a constant of 1e10 (every point within the gap); 59 with a known optimum | 59 | exact: CP-SAT one worker 13, four 9, `Automatic` 11 (2 threads), 7 (8); worse than B&B alone in 62 of 118 runs | 53, 56, 19, 22; worse than B&B alone in 0 of 118 (B&B alone: exact on 16) |
| the same, debug seconds for all 59 | 59 | CP-SAT 0.74 (one worker), 0.58 (four), `Automatic` 0.70, 0.68 | 6.33, 8.27, 1.00, 1.57 |
| pigeonhole + 1e7 (every point within the gap, 8 to 12 pigeons), CP-SAT alone, one worker | 5 | 10000000 at once (no pigeon placed) | the optimum, 1e5 propagations, 5 to 8 s in debug |

The allowance: the finding's boxes close with 1 to 105 propagations; the hardest of the family ("3 cols 1e9 mixed signs" without the LP
propagator) needs 63,654, hence 100,000. On `const.jsonl` no model reaches it (at most 5,928); 8 of 60 end unclosed, so on the 1,000 iterations.

**The two integration tests** (debug, alone, seconds; `cpSatWithoutTheLPPropagator` / `cpSatClosesEveryPureIntegerInstance`): before 11.7 / 13.2,
12.4 / 14.3, 9.0 / 9.9; after 16.2 / 17.1, 13.8 / 15.6, 16.4 / 17.1 (`S/logs/integration-{before,after2}-{1,2,3}.log`), at a machine load of 80 to 130
from other lanes, and not in turn. In turn, on the three instances those tests run in debug (p0033, enigma, stein27; eight workers, twice each):
before 6.8, 6.3, 6.0 s (processor 15.3, 15.3, 15.6), after 6.5, 6.8, 6.7 s (15.7, 16.1, 15.4). One worker, six MIPLIB 3 instances
(p0033, enigma, lseu, mod008, p0201, stein27): the same conflicts, propagations and LP solves in 8 of 9 runs; the ninth (enigma) has 322 conflicts
for 321 once, and either number comes from both programs when they are run again. Nothing there is ever within the gap before the proof
(objectives below 10⁴ steps). Counted in instructions retired, which the load does not move, the three instances of the two tests, one worker, in turn
(B A A B B A): before 112.65, 112.71, 112.76, after 112.56, 112.68, 112.63 thousand million: the same to 0.2 %. The seconds above are the machine's load.

**Where the answer moved away from the optimum** (found 04:20 UTC, reference HiGHS 1.16 at gap 0 on the 60 models without the constant,
`cost-highs.json`: the same as CP-SAT's proven optimum on 59 of 59). `const10-{before,after3}.jsonl`: `Automatic()` ten times on each of the 60 models
with the constant of 1e10 (allowed gap 1e6). Exact runs of 600: 123 → 195 (2 threads), 79 → 240 (8). Distance from HiGHS, mean per model, summed:
5,666,320 → 4,938,582 and 10,052,320 → 4,625,318. Further from HiGHS than branch and bound alone: 167 → 0 and 386 → 0 runs of 600. But by model: nearer
on 27 and 48, equal on 21 and 7, **further than before on 12 and 5** (most: `general46` 255,949 → 364,101 at 2 threads, `general17` 102,628 → 205,256 at 8),
all within the gap. There CP-SAT's first answer within the gap used to win the race; now CP-SAT searches on and the answer of branch and bound,
which stops within the same gap, arrives first. `Portfolio` returns the first conclusion and does not look at the incumbent of the member it stops;
taking the better of the two would remove this. Not built (no build left, and a change of the facade's rule).
Debug seconds a solve in that run: B&B alone 0.018 → 0.026 (unchanged code: the load), `Automatic` 0.017 → 0.033 (2 threads), 0.019 → 0.052 (8).

No model runs into its time limit now that did not before (near, near2, box); 13 of `CPSAT(deterministic: true)` no longer do.

**HiGHS 1.16 (gap 0) beside every moved answer.** `CPSAT(deterministic: true)`, decided answers: random models 85 of 85 the
same as the new answer; `near` 56 of 56; `near2` 50 of 58, and the other 8 (`0.7x + 0.3y`, `12.5x + 7.3y + 0.4z`, misses 2e-8 to 1e-7)
are the new answer without its presolve and the old one with it; `box` 9 of 9. `Automatic`: `near` 41 of 41 (2 threads),
50 of 50 (8); `box` 9 of 9, 14 of 14. Not with HiGHS: the wide-rule rows of the next paragraph (HiGHS 10 on each, `near2-highs.json`, `extra-highs.json`).
Pigeonhole models with 4 to 12 pigeons: HiGHS 3 … 11 (without the constant), the same as the new answers.
Moved between two time limits, no decided answer: 4 + 14 models of CP-SAT alone.

Decision told in the report: where branch and bound alone takes a point by the final check's wider rule (rows with
coefficients above 1, misses between 1e-7 and 1e-6·|side|: `37.3x + 37.3y = 186.5 − 1.2e-7 … 1e-6`, `1000x + 1000y = 5000 − 5e-7`;
B&B alone and HiGHS 10), `Automatic` now follows the rule for incumbents at every thread count: infeasible (8 as ≤, 7 as ≥).
Before it was one or the other by the race.

A bug of my own found on the way (03:37 UTC, by reading README N-2) and repaired before the build: `wholeSide` divided a
side that saturates at Int64 by the row's divisor (2^40 for 2^23·x + 2^24·y ≥ 2^64 − 2^24, where the side is 2^41 − 2).
Test: `SideReadingTests.sidesBeyondTheExactRangeAreReadAsBefore`.

## Tests

Builds: 1 (before, 257 s), 2 (rc 0; one of my own tests indexed a dropped row and crashed the CP-SAT process), 3 (rc 0, the final state of the
sources and of what the tests ask), 4 (rc 0, 04:02 UTC: two comments of my own tests made exact, nothing else), 5 (rc 0, 04:15 UTC: the failing test
of the next section added to the finding file, nothing else; the kit is this tree). `ZTronLPOptimizerTests` on build 5: 123 tests, the 6 red names of
build 4 and the new one (`S/logs/ZTronLPOptimizerTests-kit.log`, names in `S/logs/ZTronLPOptimizerTests-names-kit.txt`).
On build 4 again: my 23 tests and the finding tests, and the two whole targets, the same red names as on build 3 (`S/logs/*-final.log`).

- Red before (`S/logs/red-before.log`), green after: `automaticAnswersARowWithinTheFeasibilityToleranceAsBranchAndBoundDid`,
  `automaticGivesTheOptimumOfALargeIntegerBoxAsBranchAndBoundDid`, `anOptimalPointStaysInsideLargeIntegerBounds`: 20 of 20 runs
  (`S/logs/green-after2.log`, with `OneModelTests`, `automaticAnswersALargeEquationAsBeforeTheGroup` and
  `cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible` in each run).
- Whole targets (`S/logs/<target>-after2.log`, names in `S/logs/<target>-names-after2.txt`): `ZTronLPOptimizerTests` 122 tests (7 mine), 6 red
  names, all of the session's list, none new, 5 gone: the three above, `automaticAnswersALargeEquationAsBeforeTheGroup` (item 70, through the
  facade's one model; branch and bound alone as before), `cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible` (item 62 (b), the loader).
  `ZTronLPCPSATTests` 132 tests (16 mine), 3 red names: the one of the list and two new ones, both the old behaviour as an expectation, left as they are:
  - `BoundConversionTests.smallBoundsAndSidesRoundAsBefore`, line 111 only (the side 2.99999999 read as 2: 1e-8 short of 3, inside the rule's 1e-7;
    HiGHS 3). Twin: `SideReadingTests.smallBoundsAndSidesAreReadByTheRule`.
  - `BoundOnOptimalTests.withinTheGapTheBoundIsTheProvenBound`, line 30 only (asks that 3.5 ± 1e-6·x over [0, 200] end short of its optimum).
    Twin: `ClosingTheGapTests.withinAGapThatDoesNotCloseTheBoundIsStillTheProvenBound`.
- New files: `Tests/ZTronLPCPSATTests/SideReadingTests.swift` (11 tests), `ClosingTheGapTests.swift` (5), `Tests/ZTronLPOptimizerTests/OneModelTests.swift` (7).
- `ZTronLPLivenessTests` on build 3 (27 tests, `S/logs/liveness-after2.log`): one red, `sixteenMegabytesIsEnoughAndIsRespected`, which asks
  `BranchAndBound` alone (untouched) and ends on its 60 s at a load of 120; §13.17 names it among the tests that read a clock.
  Alone on build 4: green (`S/logs/liveness-alone-final.log`, 63.6 s).
- `theRowThreeModelsAreWhatTheAuthorSays` (red by design) fails at the same two expectations (lines 515, 520) as in the other lanes' logs without my change.
- Lint on a copy: nothing new; the four `1e-9` of `CPModel.swift` are gone from the code (`tolerance-allowlist.txt` can shrink).

## Sentences no longer true (left as they are)

- `README.md` 597–599 ("rounds inward, except that one within 1e-9 of the next integer is that integer; if no integer is left between the bounds
  of a column …"): the allowance is the rule for incumbents, and the sides of a row count too.
- `README.md` 418, risk 10: CP-SAT no longer stops where 1e-4·|incumbent| is reached; the guarantee and "exact below 10⁴ steps" stand.
- `SPECIFICATION-v0.2.md` §9.4 (3218–3222: which model the members get; "keeps branch and bound alone"), row AUT-01.3 (5537: "proved by neither
  member"), AUT-01.4 (5538: "to the letter"), AUT-01.5 (5539), §13.17 item 62 (a), (b), (h), item 70's finding A through `Automatic()`.
- `VERIFICATION-FIXES.md` 18717–18722 ("never outward by more than `boundSnap` = 1e-9").
- `Sources/ZTronLPCore/Solve/Strategy.swift` 21 (the comment of `mipRelativeGap`: "B&B / CP-SAT stop when …"): not touched, it rebuilds everything.

## Found beside the brief, not repaired

**Low (a counter): the number of conflicts of `CPSAT(deterministic: true)` depends on the clock**, against "identical results" (§10.3, rule C9).
Red test: `ReviewAUT01FindingTests.aDeterministicRunCountsTheSameWithASlowListener` (`S/logs/red-determinism.log`: ten runs of "min x over [0, 100]",
the last five with a listener that takes 5 ms an event: conflicts 1, 1, 1, 1, 1, 0, 0, 0, 0, 0). The program before my change gives the same counts
(`S/authors/scratch/job14.out`), and `enigma` counts 321 or 322 from run to run in both. Cause (read in the source, and what the counts show): the store
raises the stop flag when the gap closes, and the worker sees it at the next check of its gate, whose stride follows the time of the ticks
(`WorkGate.check`): before the last conflict or after it. Status, objective, point and the other counters were the same in every run compared.
A repair would look at the flag where the worker itself has offered the incumbent or the bound (`CPSearch.swift` 181, 194, 230). Not done.

## Kit

`S/kits/REP-final`, 14 files (10 sources, 4 tests), made 04:17 UTC from the tree of build 5. At that time the ten files that exist in the repository are
the same there as in `S/base`, and the four new names are free. Not in the kit: `S/lean/WholeSides.lean`, which the comments cite as
`verification/lean/WholeSides.lean` (compiled again 04:06 UTC, rc 0, `S/logs/lean-WholeSides.log`). `S/authors/scratch/REP-final-of-build4` is the kit without
the failing test, superseded.
