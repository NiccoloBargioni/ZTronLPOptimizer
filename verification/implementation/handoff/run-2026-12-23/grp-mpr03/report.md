# Group review of MPR-03 (row MPR-03.7): doubleton equations in the MILP presolve

Reviewer: claude-fable-5-2 (Fable 5.2), 2026-12-24, 05:52 to about 07:15 UTC.
Tree: `/private/tmp/claude-501/s/642156962994/scratchpad/lu06/review/tree` (`TREE`), debug builds only.
Nothing was repaired. The sources of `TREE` equal `G/ref` again at the end (see "State at the end").

Words used below. **RAN** means a command of mine printed the number; **read** means I read the code or
the specification and ran nothing for the sentence. "The rule" is `.doubletonEquations`. "The family" is
my seeded generator of planted doubletons, `ReviewMPR03Group.model(seed)` in the test file: twelve kinds
by `seed % 12` (0 a continuous pair with ratios from 1e-6 to 1e6; 1 a continuous and an integer column;
2 an integer pair with a whole ratio; 3 an integer pair without one; 4 a chain of 2 to 12 equations;
5 a partner that stands in 5 to 30 other rows; 6 costs from 1e4 to 1e14 beside costs of 0.3; 7 values
and sides from 1e5 to 1e10; 8 free and half-free columns; 9 ends that cross within 1e-5; 10 ends that
cross by 1e-3 or more; 11 an unbounded pair). "The checker's rule" is a miss of at most
1e-6·max(1, |b|) on every side and bound, whole numbers within 1e-6. "HiGHS" is HiGHS 1.16.1 with
`mip_rel_gap = 0`, run from `G/scratch`.

## 1. Findings

Every finding is a test in suite `ReviewMPR03GroupFindingTests`, file
`Tests/ZTronLPOptimizerTests/ReviewMPR03GroupTests.swift` (copy in `G/`). RAN on the sources as given,
build 5: `swift test --skip-build --filter ReviewMPR03GroupFindingTests`: 5 tests, 5 red, 7 issues
(`G/review.log`). **The sixth test, the one of finding 1.2, is written and parsed but not compiled:**
I found 1.2 after my fifth and last build. What it asks is measured by two runs of the binary of
build 5 (named in 1.2). The next build of the test target compiles it; if it does not compile, the
fault is in that one test and the list `chainOfTwelve` above it.

### 1.1 Critical, behind the option `presolve: .reduce`: "infeasible" for a model with an exact point

Test `aModelWithAPointIsNotInfeasibleBehindTwoSubstitutions` (seed 895 of the family, kind 7).

- The model has 5 columns and 5 rows, sides of 1e10. The point (1, −3, −1, 1, 2.5e9) holds every row and
  bound of the model as typed; in fractions over the stored doubles its largest miss is 1.3e-13 of what
  the checker's rule allows. Its objective is 6.
- RAN: `BranchAndBound(engine: Simplex(.dual), presolve: .reduce)` answers `.infeasible`, with every
  other option at its default, with the exact gap, with the dual and with the primal engine. The search
  with `.boundsOnly`, `Automatic()`, the same reduction without the rule, and HiGHS all answer 6.
- Cause (RAN, the diagnostic test `whatHappensOnTheModelsNamed` with `MPR03_SEEDS=895`): the rule
  substitutes x4 through `0.3 x4 + 0.007 x1 = 749999999.979`. That moves 4·2499999999.93 out of two
  sides of 1e10. What is left is 14.780000686645508 where the exact side is 14.78, and
  −12.219999313354492 where it is −12.22. Each is off by 6.9e-7, in opposite senses, and both rows are
  tight at the model's optimum. The root LP of the reduced problem is still optimal; the tree under it
  runs empty after 3 nodes.
- Why the guards did not stop it (read): `losesDigits` compares the rounding of a moved side with the
  rounding floor of the row as given, which is 7.6e-6 here because the row held terms of 1e10. After the
  substitution the row holds terms of 15 and the engine keeps it to 1e-7.
- Why the search did not catch it (read, specification §13.17 item 89 (c)): the search asks the model
  again when the reduced root is infeasible. The specification says in so many words that an
  "infeasible" at a node inside a reduced tree is not asked of the model. This is that case, measured.
- How often: 1 of 122,400 models (1 of 44,648 on which the rule fired).

### 1.2 High, critical by the letter, behind the option: "optimal" 2.94 above a point the checker accepts

Test `aChainDoesNotLoseAWholeValueThatTheCheckerAccepts` (seed 64504, kind 4), written, not compiled.

- The model is a chain of twelve equations `x_k − 100 x_next = −1` under the whole column x1 in [0, 2].
  Several columns of the chain have their lower bound at the value the chain gives them for x1 = 1.
- RAN (`MPR03_SEEDS=64504` on the diagnostic test, `G/scratch/diag3.log`): with the rule the presolve
  solves the model alone, fixes x1 at 2, and the search answers `.optimal` 3.3566919192, with the dual
  and the primal engine and with every other option at its default. The default search, `Automatic()`,
  the same reduction without the rule and HiGHS answer 0.4191919192 with x1 = 1.
- **Which side the checker's rule is on** (RAN, in fractions): both points pass, the rule's with 6e-6
  of what the rule allows and the others' with 4.8e-5. The lower value is the others'. So the rule's
  "optimal" is 2.94 above a point that the checker accepts and that every other solve returns.
- What happens (read from the step list, the numbers RAN in fractions): the step on row 14 hands the
  lower bound of the removed column x9 to the kept column x7 and raises the end of x7 from 0.01010102
  to 0.010101020000008258, by 8.3e-15. That is the rounding of the bound of x9 as a double (1.0e-18
  above the decimal 0.010101010102) times 1e4. The four equations above x7 multiply it by 1e8: the
  relaxation with the rule has x1 = 1.0000008258612134, and the presolve fixes the whole column at 2.
  Without the rule x1 ≥ 1 + 4.8e-11 and the answer is 1.
- The model is ill-posed when taken exactly: the stored bounds of x13 and x14 (one double, 8.6e-19
  above 1/99) ask x1 ≥ 8586 through eleven equations, so in fractions the stored model has no point at
  all. Every answer on it is an answer by tolerance. That is why I grade this high and not critical.
  By the letter "optimal that is not the best point the checker accepts" it is critical.
- What neither repair measures: the growth limit bounds how an error of the kept column grows into the
  removed one (1e-4 here). Nothing looks at a kept end that moves by less than any tolerance and is
  worth 8.3e-7 four rows on.
- How often (RAN, 122,400 models, the 10,200 chains among them): 7 models where the search with the
  rule answers `.optimal` above a point that the checker accepts and that the same reduction finds
  without the rule, by 0.26 to 3.2. HiGHS sides with the lower value on 3 (64504, 80824, 93124) and
  with the rule's value on 4 (26968, 45160, 71668, 93436). The misses are in fractions for the five of
  the second range, and in doubles for 26968 and 45160 (0.0002 and 0.011 of the limit).
- RAN as a red test of build 5: `MPR03_FROM=64504 MPR03_PER=1` on
  `withTheRuleTheSearchAnswersWhatItAnswersWithoutIt` fails with "the rule is the difference on
  [64504]" (`G/review.log`, last part).

### 1.3 High, behind the option: "optimal" below the optimum by 3.7 and 8.2 times the default gap

Tests `aColumnWithACostIsNotPutOnAnEndMovedOutward` (seed 29346) and
`anEndMovedOutwardCostsNoMoreThanTheGap` (seed 48438), both kind 6.

| Seed | `.reduce` answers | Optimum (HiGHS, `.boundsOnly`, the reduction without the rule) | Off by |
|---|---|---|---|
| 29346 | −0.9753730349 | −0.975 | 3.7e-4, 3.7 default gaps |
| 48438 | 1008.6615096654 | 1009.4904761905 | 0.829, 8.2 default gaps |
| 55866 | 8.2246761850 | 8.225 | 3.2e-4, 0.4 default gaps |

- Cause for 29346 (RAN, the step list of the presolve): the rule hands x1 ≥ 1.75 on to x2 through
  `0.0005 x2 − 7000 x1 = −12250`. The exact end is x2 ≥ 0; the rule writes x2 ≥ −1.2434e-8, moved
  outward by the rounding of 1.75 divided by the ratio 7.1e-8. The dominated-column rule then puts x2,
  cost 30000, on that end.
- Cause for 48438 (RAN, the step list): with the rule in the rule set the free column x4, cost −7e11,
  is left with the upper end 1.18e-12 where the exact end is 0, and the empty-column rule puts it there.
  Without the rule the same column has the upper end 0. I did not isolate which line widens the end
  (the mark `handsOnComputedEnds` is my reading, not a measurement).
- **Which side the checker's rule is on** (RAN, in fractions, `judge.exact_miss`): it accepts every
  returned point. The points of the five seeds named here miss by 7e-11 to 6e-10 of what the rule
  allows; in 29346 the point is 9e-16 below the bound x1 ≥ 1.75 and holds every row. So this is not a
  point outside the model; it is a value that no exact point reaches, bought with a miss far inside the
  tolerance and a cost of 3e4 to 1e12. I grade it high and not critical for that reason. By the letter
  "optimal with a value that is not the optimum beyond the gap" it would be critical. It is the other
  face of 1.2: there the rule takes an end as exact and loses a point, here it moves an end outward and
  gains one.
- Second range (RAN, `run5.log`, `diag3.log`): seed 109158 answers `.optimal` 7.858 with the rule,
  where HiGHS answers 10.872 and the reduction without the rule, the default search and `Automatic()`
  12.193. The three points pass the checker in fractions (2e-6, 6.3e-6 and 8.2e-6 of the limit). Costs
  of ±7e11 again. Seed 106806 is 0.19 below HiGHS's 7000.996, inside the default gap. No test for
  either: no build was left.
- How often: 2 of the first 61,200 beyond the default gap. On 3 more the value is below HiGHS's inside the
  default gap and beyond 1e-6 relative (55866, 41430, 33907), and the steps show the same thing each
  time: a column with a cost of 1e12 put on an end of 3.2e-16 or 5.5e-17 where the exact end is 0, and
  in 33907 an end that a row with a term of 1e9 gives 2.6e-6 further out. The cost-loss limit of the
  second repair pass does not look at this: it bounds what the update `c_k − c_j·q` loses, not what a
  column with a cost gains at an end that was moved outward.

### 1.4 By-catch, critical, in the default search and in `Automatic()`; the rule does not run there

These are not the rule's. I found them because the family compares every solve with HiGHS. I did not
check them against every red name of the checkout (the lists hold more than 200 names); they look like the class
of item 85 (b) and of the "known" note 3 of my brief, but with a worse value and not a point outside.

- Test `theDefaultSearchFindsTheOptimumBehindASideOfEightyMillion` (seed 43507). RAN:
  `BranchAndBound(engine: Simplex(.dual))` and `Automatic()` answer `.optimal` 6.5. The point
  (−1, 2, 2, −2.125, 3, 777000000) holds every row and bound exactly at 2.5; HiGHS and the search with
  `.reduce` answer 2.5. The row is `0.1 x5 − 0.001 x2 = 77699999.998` with x2 whole in [2, 3]; the
  default search loses x2 = 2. Read, not measured: the end of x2 is computed as 2.00001 from a
  difference of two numbers of 7.8e7 and rounded up to 3.
- Test `theDefaultSearchFindsThePointBehindSidesOfBillions` (seed 10195). RAN: the default search
  answers `.infeasible`; HiGHS answers −2500000006.070513 and so does the search with `.reduce`, at a
  point the checker's rule accepts.
- How often (RAN, 122,400 models, default gap as the measure, HiGHS optimal): the default search answers
  `.optimal` with a worse value on 12 models of kind 7 (seeds 1711, 9511, 19339, 20887, 43507, 48775,
  69691, 84115, 101527, 106543, 108775, 120499) and `.infeasible` on 3 of kind 7 and 1 of kind 10. With
  `.reduce` the first count is 0 in kind 7.
  `Automatic()` gave the same wrong value on each of the four I ran it on (1711, 9511, 19339, 43507).
  I checked the better point in fractions by hand for 43507 only; for the others HiGHS's point passes
  the checker's rule in fractions (`judge.py`).

## 2. What is sound, with counts

All RAN on the sources as given unless marked.

- **Where the rule runs.** Test `theRuleIsInNoDefault`, green. Over 60 models of the family: 41 firings
  with `Rules.milp` in mode `.reduceMILP`, 0 with the default options of the LP presolve, 76 when the
  rule is named in mode `.full`, 0 in `.boundsOnly`. Read: the rule is in `Rules.milp` and in no other
  named set; `Automatic()` builds the default search, which is `.boundsOnly`. Read: with
  `presolve: .reduce` the search has no public switch that takes the rule out alone.
- **The family, 3,600 models (seeds 0 to 3599).** Test
  `withTheRuleTheSearchAnswersWhatItAnswersWithoutIt`, 24 cases, green, 4.5 s. The rule is the
  difference on 2 models, both named in the test: seed 895 (finding 1.1) and seed 1746, where the search
  proves the optimum only with the rule. No "optimal" of the search with the rule comes with a point
  that the checker's rule refuses.
- **The family, 61,200 models (seeds 0 to 61199), exact gap, one thread, deterministic.** Run with
  `MPR03_PER=2550 MPR03_DUMP=2`, 109 s, `G/scratch/run4.log`. The rule fired on 22,316 models in the
  search's presolve and on 37,231 relaxations in mode `.full`. 276 models were flagged for any
  disagreement between two solves and all 276 went to HiGHS. The same reduction with the rule and
  without it answers differently on 27 models:

  | What the rule does on the 27 | Models | Seeds |
  |---|---|---|
  | wrong "infeasible" | 1 | 895 |
  | "optimal" below the optimum beyond 1e-6 relative | 5 | 29346, 48438, 55866, 41430, 33907 |
  | ends without the proof that the reduction without it gives | 3 | 29262, 30860, 57895 |
  | gives the proof that the reduction without it does not | 12 | 1746, 16687, 20887, 26452, … |
  | "optimal" above a point the checker accepts (finding 1.2) | 2 | 26968, 45160 |
  | agrees with HiGHS where the reduction without it does not | 3 | 9270, 15726, 60366 |
  | ours agree with each other and not with HiGHS | 1 | 51842 |

  The three lost proofs come from the gap of 1e-9 that I asked for: the reduced root's bound and the
  value of the point brought back differ by 2e-7 (seed 29262: bound −4.2151787622, point
  −4.2151785714), the search says so and ends `.feasible(stoppedBy: .searchExhausted)`. With the
  default gap all three are `.optimal` (RAN, `G/scratch/diag2.log`). Not a finding. Seed 51842: every
  solve of ours answers −0.857142854 at a point that the checker's rule accepts in fractions (0.027 of
  the limit); HiGHS answers 2.5. The checker's rule is on our side there.
- **The family, 61,200 further models (seeds 61200 to 122399)**, the same run from `MPR03_FROM=61200`,
  with the binary of build 5 and no build, `G/scratch/run5.log`, 308 flagged models to HiGHS
  (`judge5.txt`). The rule fired on 22,332. The reduction with the rule and without it answers
  differently on 24: 5 chains as in finding 1.2 (64504, 71668, 80824, 93124, 93436), 6 models of kind 6
  whose values differ in both directions (85590, 85974, 87534, 101682, 106806, 109158), 10 proofs
  gained, 2 proofs lost at the gap of 1e-9, 1 within 1.3e-6. No wrong "infeasible" in this range.
  On four of the six of kind 6 the rule's value is HiGHS's (85590, 85974, 87534, 101682). On 87534 the
  default search and `Automatic()` answer −35.957 where the rule and HiGHS answer −2.65: a free column
  with the cost −3e14 stands at 1.1e-13, a point the checker accepts. Not graded, no test.
- **Through `Simplex` with the rule named in mode `.full`** (the relaxations of the same 61,200): both
  solves are optimal with different values on 26 models, 22 with a substitution (16 of them chains,
  kind 4) and 4 without one. I sent 18 of them to HiGHS as linear programs (`G/scratch/lp.py`). HiGHS
  with its presolve agrees with our solve with the rule on 10 and is within 2e-6 of it on 1; it agrees
  with our solve without presolve on 3, ends without a status on 3 and says "infeasible" on 1. HiGHS
  without presolve agrees with our solve without presolve on 17 of the 18. So on these chains, whose
  values reach 1e12, two answers both pass the tolerances, and HiGHS's own presolve moves the answer
  the way the rule does. Not a finding of the rule; the default LP solve does not run it.
- **Points that the checker's rule refuses, with the status "optimal"** (61,200 models): 3 from the
  search with the rule (seeds 13660, 16528, 59860) and 6 from the search without it (six other seeds).
  All nine are chains of kind 4 with values up to 4e12, and the miss is 1.9 to 7.6 times the limit,
  which is below one rounding of the row's largest term. HiGHS's own points miss by more on the three I
  looked at. Not the rule's.
- **`Automatic()`** (every sixth group of twelve seeds, 10,200 models): it does not run the rule. Against
  HiGHS its value is off by more than its default gap of 1e-4 on 8 of them, 7 of kind 6 (costs up to
  1e14) and 1 of kind 0. The search with the rule and the search without it are below HiGHS's value by
  more than that gap on 16 and 18 of the first 61,200 models, most of them chains. See also 1.4.
- **Seeds 0 to 3599, every model sent to HiGHS** (run 1, `G/scratch/run1.log` and `judge1.txt`; the gap
  asked there was absolute 1e-9, which leaves large objectives without a proof). Outside kind 9 the
  search with the rule agrees with HiGHS on 3,265 of 3,300 models and the search without it on 3,238.
  The rest, with the rule: 23 without a proof, 6 "optimal" where HiGHS says infeasible (the same 6
  without the rule), 2 other values, 1 wrong "infeasible" (seed 895), 3 where HiGHS gave no answer.
- **Kinds 9 and 10, the tolerance edge.** The rule fired on 132 of 5,100 models of kind 9 and on none
  of kind 10, and the reduction with it and without it answer alike on every one of them. In run 1 the
  300 models of kind 9 split the same way with the rule and without it: 234 agree with HiGHS, 32 are
  "infeasible" where HiGHS is optimal, 23 "optimal" where HiGHS is infeasible, 3 without a proof, 8
  where HiGHS gave no answer. The relaxation is optimal with the LP presolve and "infeasible" without
  presolve on 131 models of kind 9 and 16 of kind 10 (of 5,100 each). One model of kind 10 (seed 29350)
  is "infeasible" in `.reduce` and in the default LP solve ("row c3 has no variables left and requires
  9.99e-07 <= 0", a row of 800) where HiGHS and the default search find the optimum. All of this is
  the absolute 1e-7 against the checker's relative 1e-6, item 80's open choice as I read it, and none
  of it is the rule's.
- **The eight tests of the rows**, green: `anIdentityOverlayChangesNothing`, `rowAndColumnViewsAgree`,
  `doubletonsAreRecognised`, `theRemovedColumnsBoundsMoveToItsPartner`, `aDoubletonIsSubstituted`,
  `doubletonsExpandToSatisfyTheirRow`, `plantedDoubletonsAreRemoved`, `plantedDoubletonsKeepTheKnownPoint`.
- **The existing tests of the rule** (filter
  `[Dd]oubleton|ReviewMPR03Step|ReviewMPR04|CostLoss|HandedOnEnds|OutwardEnds|PresolveGrowth`): 300 tests
  in four targets, 36 red names with 60 issues. Each of the 36 is on one of the checkout's lists of
  known red names (`R/verification/implementation/handoff/run-2026-12-23/*names*.txt`). The set is the
  same with my switched mutants compiled in and switched off.
- **Cost on a model of 115,000 entries** (10,000 columns, 14,000 rows of five entries, 15,000 planted
  equations). Test `whatTheRuleCostsOnAModelOfAHundredThousandEntries`, green, run alone, debug build,
  best of two, two runs of the test: the presolve of mode `.reduceMILP` takes 14.6 s and 13.5 s with the
  rule, 25.2 s and 16.6 s without it (the machine was shared with another project's tests). The
  rule makes 14,979 substitutions and leaves 9,840 columns and 13,936 rows where the presolve without it
  leaves 24,862 and 28,923. The rule pays for itself here. No release build.
- **MIPLIB 3** (10 models from `R/.corpora/miplib3`, copied to `G/scratch/miplib3`; test
  `howOftenTheRuleFiresOnTheCorpus` with `MPR03_CORPUS`): egout 19 substitutions (52 columns and 40 rows
  left, against 71 and 59 without the rule), flugpl 1 (15 and 15 against 16 and 16); none on enigma,
  lseu, misc03, mod008, p0033, p0201, stein27, stein45. Without `MPR03_CORPUS` that test checks nothing.

## 3. The rows against the code

| Row | Against the code today | Its test |
|---|---|---|
| MPR-03.1 | read: `columnOverlay` and `entries(ofColumn:)` are as written. "Every reader" is false for the propagator; that is the known red `everyReaderOfAColumnIsSaidToReadTheOverlayAndOneDoesNot`. | green (RAN) |
| MPR-03.2 | read: `entries(ofRow:)` reads the stored row, takes overlaid values, skips dropped entries, appends the fill. Mutants 10 to 12 below. | green (RAN) |
| MPR-03.3 | read: differs from the row since the first repair. Of two continuous columns the order follows the growth when it is above 2, and a column of up to 100 entries may leave where the short one would let an error grow. `doubletonMaxColumn` is still 4. | green (RAN) |
| MPR-03.4 | read: differs from the row since the second repair. A continuous end is moved outward by its rounding and is not the plain quotient. That is the mechanism of finding 1.3; finding 1.2 is the end taken as exact through a chain. | green (RAN) |
| MPR-03.5 | read: as written, with the limits of the repairs before it (growth 2, lost digits, cost loss). The older test of the 1e8 limit is red because the growth limit refuses first (it turns green under mutant 3). | green (RAN) |
| MPR-03.6 | read: `doubletonValue` is `(b − a_k·x_k)/a_j` in one fused step, and `p − q·x_k` for an integer pair. `reducePrimal` exists; I did not read it line by line. | green (RAN) |
| MPR-03.7 | the generator's code was not read. This review is the row's review. | both green (RAN) |

## 4. The two repair passes (items 76 and 85): what their limits cost

RAN, family seeds 0 to 3599, 2,559 substitutions as given. Each line is one mutant that takes a limit out.

| Limit taken out | Substitutions gained | Answers that move | Existing tests that notice |
|---|---|---|---|
| growth limit 2 (mutant 3) | 9 | 2 models, and 1 "optimal" with a refused point (seed 1732) | 6 |
| cost-loss limit (mutant 4) | 91 | 8 models, all of kind 6 | 1 |
| lost digits of a moved side (mutant 6) | −1 | 0, and 1 new disagreement (seed 559) | 2 |
| coarse kept column (mutant 9) | 0 | 0 | 0 |

The limits refuse few healthy steps on this family (0.4 % and 3.6 % of the substitutions) and each one
that I took out let an answer move. What they do not cover is in findings 1.1, 1.2 and 1.3.

## 5. The mutants

Thirteen, each one line behind an environment switch, compiled into `TREE` twice (builds 1 and 4) and
taken out again. "Existing" is the filter of section 2; "family" is seeds 0 to 3599.

| Mutant | Existing tests that turn red | Family |
|---|---|---|
| 1 `growth(of:)` forgets the removed column's growth | 1 (`aChainOfEquationsKeepsTheOptimumOfALinearProgram`) | nothing moves |
| 2 `allowedMiss` ignores the load | 1 (`aMissWithinTheToleranceIsNoReasonToRefuse`) | 1 count moves |
| 3 no growth limit | 6 | 2 answers, 1 refused point |
| 4 cost loss not asked | 1 (`aDoubletonEquationKeepsTheDigitsOfTheOtherCostToo`) | 8 answers |
| 5 `settledBox` answers "crossed" where it is unclear | **0** | nothing moves |
| 6 `losesDigits` never set | 2 | 1 new disagreement |
| 7 the rule does not set `handsOnComputedEnds` | **0** | nothing moves |
| 8 always the row's order | 6 | 4 answers |
| 9 the guard on a coarse kept column skipped | **0** | nothing moves |
| 10 `entries(ofRow:)` does not read the fill | 43, three of the rows' tests among them | red in 13 of 24 parts |
| 11 `entries(ofRow:)` reads the stored value of an overlaid entry | 5, then the test process stops ("Index out of range") | stops on a precondition of `RowActivity` |
| 12 `entries(ofRow:)` still reads a dropped entry | 24, `rowAndColumnViewsAgree` among them | nothing moves |
| 13 `entries(ofColumn:)` does not see the overlay | 21, then the process stops on a precondition of `RowActivity` | red, 25 issues |

For mutants 10 to 13 the filter was
`[Dd]oubleton|[Oo]verlay|rowAndColumnViewsAgree|[Ff]ill|EditedRow|ReviewMPR03Step|ReviewMPR04|plantedDoubletons`
(35 red names as given). All four mutants of the overlay's readers are noticed. The family does not
notice mutant 12: an entry that cancels exactly is rare in random models.

Mutants 5, 7 and 9 are noticed by no existing test and by none of my 3,600 models. For 7 the reason is
read, not measured: rule M1 sets the same mark in nearly every run. I tried a test for 9
(`x0 + 2 x1 = 2e10` with x0 in [0, 5], so that x1 lies at 1e10): the rule does not fire on that model
with the guard or without it, the test was green both ways, and I took it out. I wrote no test for 5
and 7. These three are gaps in the tests, not defects that I found; they have no failing test.

## 6. The open findings of the step reviews (item 76 (d)): worse or moot

RAN, from the red names of the filter and from the mutants; none of them was analysed again.

- Still red, and the repairs did not touch what they say: `theWorkLimitCountsTheWalksOfTheOverlay`,
  `readingAnEditedRowDoesNotCostTheLengthOfItsColumns`, `aDroppedEntryIsInTheRowsRounding`,
  `aForcingRowWithFillRecordsItsColumnsInAscendingOrder`,
  `everyReaderOfAColumnIsSaidToReadTheOverlayAndOneDoesNot`, and the tests on false sentences.
- Moot as defects, red by a decision of the repairs: `aSecondRowOfTheSamePairIsJudgedAsAnEmptyRow` and
  `theRoundingOfAZeroMovesNoDual` turn green when the repair's order rule is taken out (mutant 8), and
  `theLimitComparesAWrittenCoefficientWithTheEntriesOfItsRow` when the growth limit is (mutant 3). Each
  has a green twin in `DoubletonRepairTwinTests.swift`. They record the old behaviour, not a defect.
- Worse: none that I measured. The cost of the overlay walks is not worse on the model of 115,000
  entries (section 2); I did not measure a chain of 10,000.

## 7. Decisions taken alone: my judgment

- **Order of two continuous columns follows the growth above 2 (item 76, decision 1). Keep.** Taking it
  out moves 4 answers of 3,600 and turns 6 tests red. It is HiGHS's own factor by the repair's report.
- **Growth limit 2, with the exemption for a box at least 1/2 wide (item 76, decision 2). Keep, and the
  owner must say whether 0.09 on a range of 1e6 is acceptable.** Taking the limit out gives 9 more
  substitutions and one "optimal" with a refused point; the exemption itself I did not measure.
- **A column of up to 100 entries may leave (item 76, decision 3). Keep.** No answer of the family
  depends on it that I saw, and kind 5 (a partner in 5 to 30 rows) shows no disagreement in 5,100 models.
- **The rule stays out of `Rules.all` (item 76 (g), the owner's decision). Keep.** Findings 1.1 to 1.3
  are reasons not to move it into a default now.
- **Ends are handed on outward, and a verdict on computed ends is checked against the model (item 85).
  Change one thing: a column that a rule fixes should take the end the model gives, not the end that
  was moved outward.** The outward end protects the verdict "infeasible"; as a place to put a column
  with a cost it gives finding 1.3.
- **A kept end that the removed column's end improves by less than any tolerance is still moved
  (MPR-03.4 as repaired). The owner must say.** On 7 chains of 10,200 an end moved by 1e-14 costs a
  whole value four rows further up (finding 1.2), and HiGHS goes both ways on them. A way out: leave
  the kept end alone where the improvement is below the tolerance of the bound. Read, not tried.
- **The cost-loss limit (item 85, `CostLoss.lean`). Keep.** Taking it out moves 8 answers of 300 models
  of kind 6.
- **An "infeasible" inside a reduced tree is not asked of the model (item 89 (c)). The owner must say.**
  Finding 1.1 is its price, 1 model in 122,400; asking costs a second search on every infeasible model
  solved with `.reduce`.
- **The guard `losesDigits` measures against the floor of the row as given (item 76/85). Change:**
  measure against the floor of the row as it is after the substitution. Read, not tried.

## 8. What I did not check

- No release build, no whole test target, no MIPLIB 2017 model, no search on a MIPLIB 3 model (the
  presolve's counts only, on 10 of them).
- Which line widens the end in seed 48438.
- The models of kind 9 in fractions; the dual side (MPR-04's).
- The generator of row MPR-03.7 and `reducePrimal`, line by line; the Lean files.
- Whether the two by-catch tests of 1.4 repeat a red test that the checkout already has under another name.
- A test for mutants 5 and 7; determinism across thread counts (every run was one thread, deterministic).
- That the sixth finding test compiles and is red: it is parsed (`swiftc -frontend -parse`, exit 0) and
  uses only what the five compiled tests beside it use.
- The steps of the chains 26968, 45160, 71668, 80824, 93124 and 93436; I read those of 64504 only.
- Which rule of the presolve raises x1 from 1 + 8.3e-7 to 2 in seed 64504: the list shows the fixing,
  not the tightening before it.
- Anything in `R`: I read the specification, two reports and the lists of red names there, and ran nothing.

## 9. State at the end

- Five builds, the limit: builds 1 and 4 with my switched mutants in two source files of `TREE`
  (`PresolveRules+Doubleton.swift`, `PresolveWorkspace.swift`), builds 2, 3 and 5 on the sources as given.
  Every number of sections 1 and 2 is from builds 2, 3 or 5.
- After the last mutant run both files were copied back from `G/ref` and compared with `cmp`.
  `diff -rq G/ref/Sources TREE/Sources` prints two `.DS_Store` files and no source, as it did when I
  began; `diff -rq G/ref/Tests TREE/Tests` prints my test file alone. Build 5 was made after that. Five
  short holds of the lock followed it without a build: the diagnostic test on sixteen seeds in two
  holds (`G/scratch/diag2.log`, `diag3.log`), the family on seeds 61200 to 122399, the family on seeds
  64504 to 64527 with a parse of the test file, and one more parse after its comment was corrected.
- The lock `g-mpr03` is released. No program of mine is running.
- Files: `G/report.md`, `G/review.log` (the runs of build 5 as printed, then the run and the parses of 1.2),
  `G/ReviewMPR03GroupTests.swift` (the copy), and in `G/scratch` the runs (`run1.log` to `run5.log`),
  the judge (`judge.py`, `judge1.txt` to `judge5.txt`, `*.highs.json`), the diagnostics (`diag1.log` to
  `diag3.log`), the mutant runs (`mutantK-existing.log`, `mutantK-family.log`), the mutated rule file
  (`PresolveRules+Doubleton.mutants.swift`), the script that puts all thirteen mutants in
  (`apply_mutants2.py`) and the ten MIPLIB 3 files.
- The test file has two suites. `ReviewMPR03GroupFindingTests`: 6 tests; 5 are compiled and red, as they
  should be, and `aChainDoesNotLoseAWholeValueThatTheCheckerAccepts` was added after build 5, so the
  test file in `TREE` is one test ahead of the binary there.
  `ReviewMPR03GroupConfirmationTests`: 5 tests, green. Two of the five need a variable to do anything:
  `howOftenTheRuleFiresOnTheCorpus` (`MPR03_CORPUS`) and `whatHappensOnTheModelsNamed` (`MPR03_SEEDS`,
  a diagnostic that prints and asks nothing). `whatTheRuleCostsOnAModelOfAHundredThousandEntries` reads
  a clock and takes 65 to 100 s in a debug build; it was run alone. The family test fails when it is
  run over more seeds than its 3,600 (`MPR03_PER`, `MPR03_FROM`), on the seeds of section 2 that it
  does not name.
