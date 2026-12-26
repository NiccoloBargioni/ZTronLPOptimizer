# Review of SPX-04.6 to SPX-04.9: the conclusion on kept factors

Reviewer: claude-opus-5-6 (the row asks for Opus 5.5, high). 2026-12-22. Work done only in the
frozen tree. HiGHS is 1.16.1 (binary and source). "Exact" means a simplex in rational
arithmetic on the stored doubles, with every row and bound relaxed by the amount given.

## Point 1: the wide-scale finding is the wrong way round

**The answer on kept factors is right. The answer after refactoring is the odd one.**

| who | objective | iterations |
|---|---|---|
| kept factors, primal (the default) | -6.867995126 | 50,019 |
| dual, both conclusions | -6.867994959 | 50,017 |
| after refactoring, primal | **-7.113652577** | 56 |
| HiGHS dual, presolve off / on | -6.8680025 / -6.8679968 | 20 / 26 |
| HiGHS primal, presolve off / on | -6.8679931 / -6.8679958 | 24 / 21 |
| exact, relaxed by 1e-12 / 1e-10 / 1e-9 | -6.86802 / -6.87018 / -6.88982 | |
| exact, relaxed by 1e-8 / 1e-7 | -7.08621 / -9.05020 | |

HiGHS's interior point method, presolve off, also says -6.86799. With presolve on it printed
-6.86799 beside the status "Infeasible".

(a) **True optimum**: -6.8680. As stored, the LP is infeasible by 1.1e-13 (its equality rows are
rounded). The point at -7.1137 misses row c15 by 1.58e-7 (terms of 1.2e9), so it passes the
relative rule but not the absolute 1e-7; its basis is singular to a fresh factorization, and the
engine warns of that. The kept point misses one bound by 1.02e-6 and rows by at most 2.4e-9; the
engine warns of that too. The 6th, 7th, 9th and 10th LPs of the seed come out the same way: kept
factors, dual, HiGHS and exact agree; "after refactoring" is off.

(b) **The 50,019 iterations.** The first run, scaled, is optimal after 19 iterations and 2
factorizations. Unscaled, its point exceeds a bound by 1.02e-6, so the second run, without
scaling, starts. It reaches the cap of 50,000. `Simplex.resolved` then returns the first answer
with a warning that names the iteration limit, and adds up the iterations. So "optimal" belongs
to the first run's vertex, not to a point at the cap. The second run is stuck: one basis in 200
of 200 passes watched (dual). Column 4 enters for 16, the fresh factorization calls the basis
singular, `repairBasis` puts 16 back, and the same pivot is chosen again.

(c) **The dual** gives the same right value under both conclusions, so no older wrong value
exists. The older defect is the endless repetition: finding 2.

(d) **Same pick as HiGHS, or half of it?** The rule itself is the same pick. What surrounds it in
HiGHS is not there, and was not there before these steps:

| HiGHS (`highs/simplex`) | this engine |
|---|---|
| `HEkk.cpp` 1991 `rebuildRefactor`, 3855 `factorSolveError`, 1e-8 | same: `SimplexEngine.swift` 792, 849 |
| rebuild recomputes primal and dual on kept factors | same: `SimplexEngine+Dual.swift` 441-452, `+Primal.swift` 745-755 |
| `HEkk.cpp` 1861-1877: a singular basis goes back to the last good one, update limit halved | absent: `repairBasis` (601) swaps in logicals |
| `HEkk.cpp` 1587, 3162: the pivot that made a basis singular, or that cycles, is forbidden | absent |
| `HEkkDualRHS.cpp` 424-428: `value > upper + Tp` | `v - upper > tol` (`+Dual.swift` 475): finding 1 |
| `HEkk.cpp` 4256: a proof of infeasibility needs a gap above the tolerance; `HEkkDual.cpp` 3006: otherwise the row is set aside | any gap above rounding noise passes (`FarkasCertificate.swift` 24) |

With `no_unnecessary_rebuild_refactor` off, HiGHS gives the same optimum on this LP.

**Grade.** Not critical and not high: the default gives the better answer here. What remains is a
false sentence in the finding test (finding 3) and the lost time (finding 2).

**How special is it?** Only scales of 10^±6 show a difference. Release scan of random LPs, both methods:

| scales up to | LPs | runs where the two conclusions differ |
|---|---|---|
| 1 | 360 | 0 |
| 10^±2 | 2,400 | 0 |
| 10^±4 | 3,000 | 0 |
| 10^±6 | 2,400 | 24 of 4,800 |

Of those 24, against HiGHS to 1e-4: only "after" near in 7, only "kept" near in 4, both in 2,
neither in 11. **The default is therefore also the worse one on some LPs**: `scan-6-150-2` (dual)
gives 11.610 where HiGHS gives 18.604, and `scan-6-148-5` (primal) says "infeasible" where HiGHS
gives -11.0453. The first is inside the tolerance (exact: 18.53 at 1e-12, 11.26 at 1e-8). The
second is infeasible by 2e-12 as stored, and is accepted on a gap of 2e-12. On the first half of
the scan (1,200 LPs), "kept" matches HiGHS to 1e-5 in 2,087 of 2,400 runs and "after" in 2,086.
Neither conclusion is better as a rule; such LPs do not fix their optimum at a tolerance of 1e-7.

## Findings

**1. High. An ordinary LP is called "infeasible" under the default options.**
`SimplexEngine+Dual.swift` 475 and `SimplexEngine.swift` 862.
- LP: min z + w, 0.29 z + 0.5 w >= 290000000.25, z + w >= 0, 0 <= z <= 1e9, 0 <= w <= 0.5.
  `Simplex()`, presolve on, says "infeasible". HiGHS says "optimal" with both methods, presolve on and off.
- z has to pass its bound by under 1e-7. It is computed one unit in the last place above the bound, and
  `v - upper` is 1.19e-7. HiGHS compares `v > upper + tol`, which rounds to "no".
- Of 99 coefficients 0.01 to 0.99 in this LP, without presolve: kept factors lose 2, after refactoring
  loses 9 (2 "infeasible", 7 a numerical failure), HiGHS loses 0. So the rule is older than these
  steps, and the default is not the worse of the two.
- Same cause as the red `KeptFactorsFindingTests`. New: presolve on meets it, and `.afterRefactoring`
  does not avoid it.
- In its favour: in exact arithmetic the LP is infeasible, by less than 1e-7. Read strictly, this is medium;
  I grade it high as the first finding was, because a user can write it.
- Repair: write both comparisons as HiGHS does. Tried on a scratch copy of the module: 0 of 99 lost under
  both conclusions. On the 19 LPs at 10^±6 where the conclusions differ (76 runs), it changed the answer of one:
  `scan-6-220-4`, dual, 9.0994 (HiGHS) becomes 7.4858, under both conclusions. That LP allows both within the
  tolerance (exact: 9.04 at 1e-9, 7.17 at 1e-7). No other test was run with the repair.
- Ran it. Test: `aRowThatNeedsABoundWithinTheToleranceIsNotInfeasible`.

**2. Medium. A solve repeats one singular pivot until the iteration cap.**
`SimplexEngine.swift` 601 (`repairBasis`).
- 18 rows, 12 columns: 50,017 iterations and 49,979 factorizations (dual, both conclusions). HiGHS: 20.
- The answer is right, but the time is set by the cap. Older than these steps. In the 10^±6 scan with a
  cap of 3,000, 15 to 20 of 2,400 runs reach the cap, by method and conclusion.
- Repair: remember the pivot whose basis was found singular and refuse it until another pivot is made. Not tried.
- Ran it. Test: `aSingularBasisIsNotVisitedUntilTheIterationCap` (cap set to 3,000).

**3. Medium. The comment of `KeptFactorsWideScaleFindingTests` is false.**
`Tests/ZTronLPBranchAndBoundTests/KeptFactorsWideScaleFindingTests.swift`.
- It says that the kept answer "is called optimal 3.5 % above a point of the LP". See point 1.
- Repair: correct the comment, and compare the default with -6.8680 instead of with `.afterRefactoring`.
  My green `theDefaultGivesTheOptimumOfHiGHSOnTheLPOfWideScale` does that and can replace it.
- Test: `theWideScaleFindingDoesNotCallTheRightAnswerWrong` (reads the text).

## Point 2: the first finding (0.7 z >= 7e8, and 7e11)

A different cause from point 1. In doubles 7e8/0.7 is 1000000000.0000001, correctly rounded; the
kept factors give that, a fresh factorization gives 1e9, and the solve error is 0, so no
tolerance on it can help. HiGHS keeps its factors too and reaches the same value, but its comparison
calls it feasible: "optimal" after 1 iteration, with the option on or off. The repair of finding 1 settles
the 7e8 case. It does not settle 7e11: there the row is short by 4.4e-5, far over the tolerance.
"Infeasible" is true, HiGHS says "Unknown" without presolve and "Infeasible" with it, so that red test
asks more than HiGHS gives. `RowAgainstABoundEngineTests` has the same expectation.

## Point 3: `.afterRefactoring`

By reading, it is the old engine: `keptAt` stays -1, `keepsFactorsToConclude()` returns false without
measuring, and every changed condition reduces to the old one. The recorded plunge matches to the last
bit (author's green test, run), and my test shows that the tolerance is not read. Records of tests that
name the old conclusion are unchanged in the diff, except 13 clique records: the cut loop builds its own engine
(already red). `HotStartTests` line 861 weakens `>` to `>=`, with a second expectation beside it: sound.

Places that build a `Simplex` of their own:
- `CutLoop.swift` 124: ignores the caller's conclusion and tolerance (known, red).
- `BranchAndBound.swift` 641: the same (known).
- `NodeLPStrategy.swift` 306, `InteriorPoint.swift` 76, `CPSAT/LPRelaxation.swift` 225,
  `Automatic.swift` 110, 159, 165: the caller has no way to name a conclusion there, so nothing is ignored.
- `Tableau.swift` 95: only factors.

## Point 4: is a conclusion on kept factors sound?

- `factorSolveError` is HiGHS's measure: min(50, (m+1)/2) random entries, both solves, largest absolute
  error over those entries, 1e-8. Differences, all harmless: its own generator, a value that is not finite
  gives infinity, the tolerance is compared as given also when it is zero or negative.
- Still done on kept factors: primal values, the residual check (which refactors when it fails), reduced
  costs, flips and shifts, infeasibilities, the objective. Primal phase 2 also needs an acceptable residual.
- Skipped: only the fresh factors. Whole solves still end in `refine()`, which rebuilds them. Node LPs with
  a cutoff do not; the cut loop checks its bound by weak duality.
- The user's last defense still runs: the violation on the problem as given is computed on the final point
  (`Simplex.swift` 1164). On the wide LP it reports 1.02e-6 and a warning. My test pins this.

## Point 5: the records read again

- **13 clique records**: status, nodes, iterations and points unchanged, root bound off by 1 to 5 units in the
  last place. Honest, but they pin the ignored setting and will move again when that is repaired.
- **Two objectives of `aDeterministicReducedSearchIsTheSameInAnotherProcess`**: 1 and 2 units in the last
  place. The test is about two processes agreeing. Fine.
- **`wideScaleResolvesSayWhatColdSolvesSay`**: `Array(0..<13) + [29]` keeps the infeasible re-solve, since
  seed 29 alone has it. The time of that set was not measured.
- **`cutRoundsReportBoundImprovements`**: the 1e-9 rule is the search's own, and a new test bounds the rounds
  it does not report at 4e-14. Fine.

## Point 6: the plunge claim of row SPX-04.9

**The row's sentence is wrong, not the code.** Run again, with the updates carried watched:

| | root | ten children | allowed by the row |
|---|---|---|---|
| dual | 2 | 1 (at 20 updates, in the seventh child) | 1 in 64 iterations |
| primal | 2 | 3 (after 20, 16 and 18 updates) | 2 in 111 iterations |

The root builds two: its start and the refinement pass. The children rebuild when the updates hold more than
m² = 400 entries, which on 20 rows comes after about 20 updates, long before the interval of 100. The row counts
only the interval. It should say: 2 for the root, then one each time the factorization itself asks.

## Point 7: mutants

28 one-line mutants of the kept-factors lines were run against the 62 tests of the HotStart, KeptFactors and
review suites. The whole Simplex target and the branch-and-bound tests were not run, so "survives" means
"survives those".

| mutant | result |
|---|---|
| `<` for `<=` at the tolerance | killed by my `aSolveErrorAtTheToleranceKeepsTheFactors` only |
| kept pass without reduced costs (dual, primal) | killed by my `aConclusionOnKeptFactorsIsTakenOnRecomputedReducedCosts` only |
| primal "optimal" without `keptAt != iterations` | killed by my wide-scale test only |
| solve error from the forward solve only | survived; now killed by `theSolveErrorReadsBothSolves` |
| dual "infeasible" never on kept factors | survived; now killed by `theDualLoopConcludesInfeasibleOnKeptFactors` |
| kept pass without primal values or without residual check; "optimal" (both) or "unbounded" never on kept factors; one sampled entry | killed by the author's tests |
| `keptAt != iterations` dropped (dual twice, primal "unbounded") | **survives**; repeats a measure, up to 8 times |
| `verifications += 1` dropped (dual, twice) | **survives** |
| flag not cleared at a refactorization (dual, primal) | **survives**; one more recomputation |
| dual kept pass without flips, without shifts | **survives**; not reached by these tests |
| primal: keeps factors when `verify` is false (twice) | **survives**; by reading it could loop where the residual stays bad |
| primal: residual not asked on kept values (twice) | **survives** |
| solve error from the backward solve only | **survives** |

The last four lines are open gaps; I found no input that reaches them, and wrote no test for them.

The mutants were put into `tree/Sources/ZTronLPSimplex` behind an environment variable and taken out again. All six
source files compare equal, byte for byte, to the copies taken first, and `review.log` is from the restored sources.

## Tests

`ReviewSPX04Steps6to9Tests.swift`: 10 tests, 1.2 s in debug. 3 findings red (4 issues), 7 confirmations green.

## Not checked

- No whole test target, no branch-and-bound test, no netlib. The figures 0.49 and 1.23 factorizations
  per node LP and the 196 s are the authors'.
- The records of point 5, and the claim that the diff is the whole change, were read and not run.
- The repair of finding 1 was tried only on the LPs above; that of finding 2 was not tried.
- Sparse factorization (over 1,500 rows) under the kept conclusion.
- HiGHS was not run on the LPs at 10^±4 and below; there only the two conclusions were compared.
- The surviving mutants were not proved harmless.

## For the owner

Keeping the factors is the same pick as HiGHS's: the same measure, the same limit, and the same recomputation before
an answer is given. The alarm about the wide-scale LP was the wrong way round: the default gives HiGHS's answer
there, and the old way does not. The two gave the same answers on 5,760 random LPs of scales up to 10^±4; at
10^±6 they differ in 1 run of 200, and neither is better as a rule. What it costs today is one gap around the rule,
older than it: a comparison with a bound is written differently from HiGHS's, so a model with numbers near 1e9 can be
called infeasible. The smallest change is to write that comparison, in two places, as HiGHS does; the saving
(0.49 factorizations per node LP against 1.23) should stay, since the rule is not touched, but I did not measure it again. A second,
separate change would stop the engine from repeating a pivot that has just failed, which can cost 50,000 iterations where 20 are enough.
