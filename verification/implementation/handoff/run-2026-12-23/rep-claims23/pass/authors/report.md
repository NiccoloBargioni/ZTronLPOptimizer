# REP-CLAIMS23: repair of rows 23 and 24 (claude-opus-5-6), 2026-12-28

**Both samples: of the solves that were "optimal" before, how many have another status or an objective that moved by more than 1e-9 now?**
Sample 1: 0 of 23,187. Sample 2, which nobody had run: 0 of 23,232. A third one of my own, run by nobody either: 0 of 23,243. All of them are
the same to the last bit in objective, point and duals (section 1).

State of this file: 16:51 UTC. The kit is S/kits/REP-final (5 files: 3 sources, 2 test files), the state that build 5 was made of and that
the findings, the tests of the repair and every run of section 5 ran on.

**Two guards that no build has shown red** (their tests are newer than the last build with switches; both are green with the kit):
1. Simplex.swift 539, the step after a presolve by the rules of v0.1 alone. The switch that takes it out left the first form of its test
   green (24773 goes to the solve without presolve before it, because its claim holds by no more than the last places of the rows), so the test
   has 107,220 now, which reaches it. Mutant: the third change in authors/mutants/floors-and-sides.
2. `claim == nil` in the same condition: without it a claim that stands is asked a second time, which costs runs and cannot change the
   answer. Test: aClaimOfThePresolvedProblemThatStandsIsAskedOnce. Mutant: the second change in authors/mutants/scaled-claim.

## 1. Both samples: "optimal" before, and what became of them

| sample | solves | "optimal" before | another status now | moved by more than 1e-9 | the same to the last bit |
|---|---|---|---|---|---|
| 1 (5,820 seeds, both methods, with and without presolve) | 23,280 | 23,187 | 0 | 0 | 23,187 |
| 2 (seeds 200,000 to 205,819, run by nobody before) | 23,280 | 23,232 | 0 | 0 | 23,232 |
| one more (seeds 400,000 to 405,819, run by nobody before) | 23,280 | 23,243 | 0 | 0 | 23,243 |

"The same" is objective, point and duals. (logs/compare-1.txt, logs/compare-2.txt; scratch/compare23.py, partial23.py.) The third line is a
sample of my own, run after the kit was made: "before" by the proof build, whose sources are those of before with nothing asked, "after" by
build 4 (logs/before-5, logs/after-5). Nothing is replaced on it: every one of the 23,280 solves has the same status, objective, point and
duals; 44 optima were held against further runs and stay; 6,197,374 iterations before and 6,198,035 after (+0.011 %), 103 more at most
(402271 primal without presolve, 1,468 to 1,571). None of the 23,243 optima is more than 1e-6 off. Two healthy programs are called infeasible
there by their scaled run (section 8).

| | sample 1 before | after | sample 2 before | after |
|---|---|---|---|---|
| "optimal" | 23,187 | 23,189 | 23,232 | 23,232 |
| of them more than 1e-6 off | 0 | 0 | 0 | 0 |
| "infeasible" (all healthy) | 2 | 0 | 3 | 3 (section 8) |
| no answer | 91 | 91 | 45 | 45 |
| iterations | 11,782,477 | 11,785,981 (+0.030 %) | 5,924,992 | 5,926,587 (+0.027 %) |

New answers: 5748 primal, default, 2.2e-16 off, and 24773 dual without presolve, 1.2e-16 off (both "infeasible" before). No other change of
status. Largest growth of one solve: 502 iterations (5748: 50,325 to 50,827), then 170 (22173 dual, no presolve: 245 to 415). In 89
solves of sample 1 and 36 of sample 2 an optimum that nothing proves was held against further runs, none replaced.

Time: the runs of before and after of the samples were made under other loads (10 to 84 of 8 processors; the sums over all solves are 7,900 s
and 14,019 s on sample 1, 3,485 s and 5,275 s on sample 2, and 3,217 s and 2,537 s on the third, where the load was the other way round), so
they say nothing about the change. Measured for itself (logs/time13.txt, scratch/hold13.zsh): all four solves of the 115 seeds of samples 1 and
2 that the change reaches, four runs one after the other at loads 5 to 7, before, after, after, before. The 127 reached solves take 916 s and
920 s before and 962 s and 923 s after, 2.7 % more in the mean, with 0.23 % more iterations; the 333 others, whose work is the same, take
2.2 % more in the same runs. So no growth is seen beyond the noise. The same runs say again that of these solves only 5748 and 24773 have
another answer.

Red now and green before: ProvedAnswersTests/onlyAnOptimumOfTheSolveWithoutPresolveIsTaken, case 24773 only: it pins the wrong
"infeasible" of row 23. Left as it is; its corrected twin is ProofBesideAnAnswerTests/theSolveWithoutPresolveThatIsAskedLastAnswers24773.

## 2. Source files changed, and why each

- Sources/ZTronLPSimplex/Simplex+ProvedAnswers.swift: the repair. What the run without scaling leaves as an answer and nothing proves, an
  optimum that its own duals do not prove or an "infeasible" whose certificate leaves room for a point, is held against the further runs of
  item 119 (`unlessAProofContradicts`). The first of them that ends in a proved optimum takes its place only where it contradicts it
  (`contradicts`, `shutsOut`). The loop over the runs is a function of its own now (`provedRun`), for `provedAnswer` as well.
- Sources/ZTronLPSimplex/Simplex.swift: an "infeasible" of a presolved problem has steps of its own (items 95 and before: the mapped
  certificate, the solve without presolve). Where these leave it standing, it is held against the same runs, on the presolved problem
  (`solveReduced`); the same after a presolve by the rules of v0.1 alone, which has no such step. `standing` keeps the events of those runs.
- Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift: one doc comment.

No constant, no public declaration, nothing in the branch and bound or the core.

## 3. The three cases, untouched sources (logs/cases.log, logs/cases/) and now (logs/cases-after.log)

- 5748 primal, default: scaled run optimal (16 it.), misses a bound by 0.0066; run without scaling "infeasible", certificate passes; mapped
  back it passes and does not prove; the solve without presolve has no answer (50,000 it.); the claim stood. First further run (the primal
  method from the scaled basis at 1e-9, 8 it.) proves the planted optimum. Now: optimal, 2.2e-16 off, 50,827 iterations (50,325 before).
- 24773 dual, no presolve: scaled run optimal (27 it.), misses a bound by 1.6e-7; run without scaling "infeasible" (231 it.). First further
  run (1 it.) proves the planted optimum. Now: optimal, 1.2e-16 off, 232 iterations (231).
- 110648 primal, default: scaled run optimal (10 it.) with a reduced cost of the wrong sign (3.3e-5); run without scaling "optimal" 3.67e-6
  off, within the tolerances, not proved by its duals. First further run (2 it.) proves the planted optimum; the third ends "optimal"
  3.67e-6 off as well, and is not proved. Now: optimal, 1.8e-15 off, 22 iterations (20).

Certificates in exact fractions (logs/exact-certificates.txt, scratch/exact.py: the stored numbers as fractions, no rounding):

- 5748: the combination of the rows is worth 7.542375472900614e-05 with four columns left out (9, 10, 16, 17: free or without the bound that
  their multiplier leans on; the largest multiplier 2.46e-5 is 1.6e-15 of its terms). At the planted point those four carry
  7.684551985473765e-05, more than the whole value: the certificate is refuted. Two of the four carry nearly all of it.
- 24773: value 1.6785547376851838e-4 with two columns left out (14, 18). At the planted point they carry -6.69e-4, |z||x| = 6.69e-4 > the
  value, and the point is short of the combination by 8.3705e-4, which is what it misses the rows by in their last places (one unit roundoff
  of the rows' terms, weighed with the multipliers, is 2.677e-3): refuted.
- 107220 primal without presolve (a third one, on neither sample): value 1.2557e-10, left out 1.852e-10: refuted.

## 4. Places where the run without scaling is made (logs/places-1, -2, -3)

678, 361 and 941 places on samples 1, 2 and on 6,000 more seeds (100,000 to 114,999). Unproved optima 86, 35, 131: all right within 1e-6
but 110648 primal. Of the 208 with a proved further run all but 110648 are at most 7.2e-8 from it. So a proof beside an unproved optimum is
no reason to replace it: the 207 right ones would move in their last places. Claims "infeasible" 10, 8, 3.

At 317 claims of programs without an optimum 27 have a proved further run: 26 beside a right "unbounded", which is why an "unbounded" is not
asked, and 1 beside a right "infeasible" (300569 primal without presolve: a point 4.5e-6 out, and a certificate that holds by 1.41e-7 with
nothing left out: it shuts the point out, and the "infeasible" stays; ProofBesideAnAnswerTests/anInfeasibleWhoseCertificate...Stays).

## 5. What must not move

- Both samples: section 1. Programs without an optimum (logs/after/none-*.txt, scratch/none23.py): 53,760 solves of 13,440 programs (640 healthy
  ones with their objective held below the optimum, with two tight rows turned against themselves, by 1e-3 to 1e-9 of a side, and with a
  column that falls for ever). No "infeasible" became an optimum: 180 were held against further runs and all stayed; no optimum was
  replaced: 506 asked, all stayed. An answer can only have moved where one of these two warnings says so. On the sixteenth of them that was
  run before as well (3,360 solves) every status and objective is the same. (Many programs of this family that are short of a point by
  1e-6 and less end "optimal" before and after, at points within the tolerances: 237 of 960 turned ones in that part.)
- netlib, 13 models, both methods, with and without presolve: 52 solves the same to the last bit, 7,303 iterations before and after.
- The steps of the items 107, 112, 115, 116, 117 and 119 are not changed, and what they see moves only where an answer is replaced: a
  proved optimum in place of the claim or the optimum. An answer that stays comes to them with the same point, duals, basis and ray, with
  more iterations and one more warning. Item 119's further runs are the same runs in the same order with the same limits; a lost answer is
  replaced as before (234 solves on the two samples, every answer the same to the bit).
- The crossover of the interior point is not reached: InteriorPoint.swift 686 calls `secondRun` itself. The solve that the interior point
  makes where a postsolve broke its answer (InteriorPoint+CertifiedPostsolve.swift 271) is a whole solve by the simplex and is reached.
- The nodes of the branch and bound do not come to the new steps: they are in `solveReduced` and in `secondRunOrProvedAnswer`, which the node
  engines do not call. Its whole LP solves do, the root relaxation among them (`engine.solve` in BranchAndBound.swift 683, 786, 944 and 1420,
  TreeSearch.swift 993, PointSearch.swift 75, RuleReading.swift 227 and 298), and so does every strategy of the facade that solves by the
  simplex. By the rule of section 1 an answer moves there only where it is replaced.
- Tests, all on build 5, the kit as it is, how each one ended and with how many issues against a run on sources without the change
  (scratch/ends.py, logs/ends.txt):

| run | tests | other end or other count of issues |
|---|---|---|
| filter of the brief (filter-after.log against filter-before.log) | 257 | green now: the two findings; red now: onlyAnOptimumOfTheSolveWithoutPresolveIsTaken, case 24773 (section 1). 29 red names before, 28 now |
| 26 suites of the search and the presolve (search-searches.log against rep-reduce21b's searches-after.log) | 650 | two that read a clock: aLimitOfTheCallerLeavesTheOldAnswer, red there and green here; propagationChangesNoAnswerOnTheReviewsFamily, red here because one search ran into its 20 s beside my count of the third sample: green when asked alone (search-alone.log, 0.7 s, load 5) |
| 'ReducedEnds\|PlainEnds\|...' (search-filter.log against rep-reduce21b's filter-after.log) | 400 | none (43 red names) |
| 81 more suites of the simplex target (more-simplex.log against whole-Simplex.log of the proof of item 119) | 427 | none (52 red names) |
| facade, interior point, conditioning, integration (more-others.log against the whole runs of the same proof) | 260 | none by this change: four that item 120 has made green since, one that reads a clock and is green now, and the by-catch of item 120, theDefaultSearchFindsTheOnePointThroughPrimalNodes, red since its own pass |

## 6. PROOF

1. Red before: logs/cases.log and logs/filter-before.log (both names, untouched sources, build 1). Green after: logs/own-5.log and
   logs/filter-after.log (the kit as it is, build 5).
2. The fix taken out, the kit's tests kept (logs/build-fix-out.log, logs/fix-out.log; the folder authors/mutants/fix-out as it is): both findings
   red, and of the tests of the repair aClaimAfterThePresolveOfV01... (its first form), aClaimOfThePresolvedProblemThatWouldStand...,
   aClaimThatStandsHasTheEventsOfBothSolves, aRightOptimumThatNothingProvesStays, aThirdHealthyProgramIsNotCalledInfeasible,
   anInfeasibleWhoseCertificateShutsTheProvedPointOutStays, anOptimumIsHeldAgainstShortRunsOnly, anOptimumOfAPresolvedProblemIsAskedOnce,
   anOptimumThatAProofContradictsIsReplaced, noProgramWithoutAPointIsGivenOneOnASeededFamily, noRightAnswerMovesAndNoWrongOneStays...,
   theSolveWithoutPresolveThatIsAskedLastAnswers24773. Seven stay green there because they hold what is right today or a rule that is still
   declared; each is red under a mutant: aProofIsAPoint... (without-the-checker, without-the-duals), whatContradictsAnOptimum (any-proof,
   floors), whatACertificateShutsOut (stored sides, no reach), whatIsProvedAsksForNoFurtherRun (after-a-proof), aClaimOfThePresolvedProblem-
   GoesToItsOwnStepFirst (own-step), anInfeasibleOfTheScaledRunStandsAsItIs (scaled-claim), aStopAScaleFactorAndAnyOtherEnd... (the guards
   for scale factors and for a stop). The sources of the kit were put back and compared file for file.
3. Nothing else moved: section 5 and the filter.
4. No finding of the repair's own. One other defect was met (section 8).
5. The pinned tests stay: noRightAnswerMovesAndNoWrongOneStaysOnASeededFamily (2,000 healthy programs, both methods, without presolve: 114 places,
   31 asked, 1 wrong answer replaced, none wrong now, every right one the same to the bit) and
   noProgramWithoutAPointIsGivenOneOnASeededFamily (640 programs without a point: 31 claims, all asked, all stay).

Mutants (authors/mutants, prove-names.zsh beside them). Seen red behind switches at their places in the real files (logs/build-3-mutant-*.log,
logs/build-4-mutant-*.log): after-a-proof, without-the-checker, without-the-duals, scaled-claim, no-warning, any-proof, claim-unasked,
floors-and-sides (its two parts one by one); and without a folder no-reach, proved-claim, own-step, standing-step, no-scale-guard, no-stop-guard,
long-doubt, identity-too, optimum-twice, old-standing, half-record, no-own-floor, own-floor-only, other-floor-only. Green: v01-step and claim-
twice, whose tests are new since (above). fix-out is the only folder that was built as it is.

## 7. Builds

1 (15:11): untouched sources with the diagnostic tests; the "before" of both samples, of the filter, of netlib. (A first
attempt stopped at a line of the diagnostic.) 2 (15:39): the repair with
its tests; showed that the work of a proof that is not taken was not counted (my own tests red), corrected. (A first attempt stopped at a
line of the test file.) 3 (15:42): the corrected sources with every mutant behind a switch that nothing sets; the counts of after and 18
switches are run on a copy of its test bundle. 4 (15:58): the same after a condition went out that nothing needs (`case .infeasible` in the
step after the second solve: anything else comes back untouched), with tests for conditions that had none, and their switches. (A first
attempt stopped at two lines of the test file.) All solves of the seeds that the change reaches were run again on it, 888 of
sample 1 and 436 of sample 2: the same in every column but the time. Proof run (16:00): the fix taken out. 5 (16:12): the kit as it is.
So six builds that came to an end, five and the one for the proof, and three attempts that stopped at a line of my own tests.

## 8. Other defect met, not repaired

ClaimOfTheScaledRunFindingTests/aHealthyProgramIsNotCalledInfeasibleByItsScaledRun (bare, red): 200823 dual, 204772 primal and 205548 dual,
without presolve, are called "infeasible" by their first, scaled run. No run without scaling is made and no run of these solves has an
optimum, so nothing here can answer them. The default solve answers all three. 3 of 11,640 solves without presolve of sample 2, and 2 of
11,640 on the third sample (400223 dual, 401349 primal, not in the test; the default solve answers both). Other runs
end at the planted optima (logs/cases-after.log): 200823 by the dual method under equilibration alone, 43 iterations; 204772 by the dual
method, 49; 205548 by the dual method without scaling, 966. So a repair could hold a claim of the scaled run that leaves columns out
against other runs, as this one does with a claim of the run without scaling.

## 9. The claim and its proof (lean/ProofBesideAnAnswer.lean)

Compiled 16:26 with ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean: exit 0, no warning, no `sorry`, axioms propext, Classical.choice and
Quot.sound (logs/lean-ProofBesideAnAnswer.log). Exact arithmetic over Rat, nothing about doubles.

- a_replaced_value_is_no_optimum: a value more than e below a proved one is below every point's, one more than e above it is beaten by a point.
- the_optimum_is_never_replaced; what_is_returned_instead_is_within (e of the optimum).
- a_value_below_the_floor_is_no_optimum: why the proved value is held against the floors of both answers.
- a_claim_that_stands_shuts_the_point_out: a certificate that holds with the point's box and the moved sides leaves the point with a row missed.
- Refuted: the_proved_one_can_be_the_worse_one (a proof is no reason to replace), a_problem_without_a_point_has_a_proved_one_within_the_tolerance
  (min x, x >= 1, x <= 1 - 1e-7: why an "infeasible" is asked for its certificate), a_point_within_the_tolerance_can_be_worth_less_than_any.
- Not proved: that a further run finds a proof where there is one; that the Swift code meets the hypotheses.

## 10. Not checked

- The tests of the search, the facade and the interior point that are in no run of section 5; release builds; models larger than netlib's.
- Programs without an optimum before the change, beyond a sixteenth of them (that no answer was replaced is read off the warnings).
- That an "unbounded" of the run without scaling is right: it is not asked (26 of 26 with a proved run beside them were right).
- The two guards at the top, but by reading: under the third change of floors-and-sides the claim of 107,220 comes back as it was, and under the
  second change of scaled-claim the sink gets a second warning. (A debugger on the build that exists would have shown both; the machine's developer
  mode is off, and I left it so.)
- An answer that a further run contradicts without a proof of its own: it stays. So a wrong optimum or claim beside which none of the four
  runs proves another is still returned; none is seen on the samples, all of whose optima are within 1e-6. Row 25 of the open high findings
  (anOptimumThatNoPointIsWorthIsReplacedOnTheMixedModelToo) is not one that this repair turns; it is red as before.
- `isProved` is one-sided: a proved point can miss the problem by the checker's tolerance and be worth less than any point
  (Lean, R3). The new step holds it against the floors; item 119's `provedAnswer`, which replaces a lost answer, does not, as before.

## 11. Decisions taken alone

1. An optimum is asked by four runs of at most 500 iterations each, a claim by runs of 3 times the scaled run's or 500.
2. A proof beside an answer is no reason to replace it: only one that contradicts it is (207 of 208 right optima would have moved).
3. An "unbounded" is not asked.
4. A claim of a presolved problem goes to the steps that it has first, and is held against the runs only where these leave it standing.
5. onlyAnOptimumOfTheSolveWithoutPresolveIsTaken is left red at 24773; authors/proposed/Tests/ZTronLPSimplexTests/ProvedAnswersTests.swift has the
   case re-read (not built, not in the kit).
6. `standing` is internal instead of private: a test calls it.
7. Beyond the five builds and the proof build: type checks of the simplex target alone (swiftc -typecheck, no product, inside the hold), ten of
   them, of the kit and of every mutant's folder over it: all pass without a warning (logs/typecheck-*.log). Three attempts before them missed
   a C module.
8. Three counts that the brief does not ask for: the third sample, the 1,737 tests of the last four rows of the table in section 5, and the time runs.

## 12. Proposed text

SPECIFICATION-v0.2.md §4.2, in the place of the last sentence of "Where the run without scaling leaves no answer" ("What the run without
scaling returns as an answer or as a claim ..."):

> **Where it leaves an answer that nothing proves** (added 2026-12-28 with the repair of §13.17 item 121). The table is not changed. An
> optimum that its own duals do not prove, and an `infeasible` whose certificate leaves room for a point that the checker of §13.4 accepts,
> is held against the same further runs, in the same order. The first that ends in a proved optimum takes its place, with a warning that
> names the run, only where it contradicts it: the two optima are worth more than 1e-6 of the objective apart, and the proved one does not
> lie below the floor that the duals of either put under the points; or the certificate, read with every missing column bound at the size
> of the point's coordinate and with the sides moved out by the rounding of their rows at the point, does not shut the proved point out.
> Everything else that the table returns stands to the last bit, with a warning. A proof beside an answer is no reason to replace it: of 208
> unproved optima with a proved one beside them 207 are right and at most 7.2e-8 from it, and a problem without a point can have a proved
> optimum within the tolerances. Each run has at most 500 iterations where an optimum is asked, and the limit of a lost answer where an
> `infeasible` is. An `unbounded` is not asked. On a presolved problem an `infeasible` goes to the steps that it has (the mapped certificate,
> the solve without presolve) and is held against the runs where these leave it standing (`Simplex.unlessAProofContradicts`).

Constants.swift, not changed by the kit, whose comments are true but do not name the new use: `furtherRunTolerances` ("where the run without
scaling left none", and now also where it left an answer that nothing proves) and `checkedRunIterations` (also the most iterations of a run that an
unproved optimum is held against).
