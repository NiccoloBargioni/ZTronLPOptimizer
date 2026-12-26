# rep-tre01f: finding F1 of the group review of TRE-01 (repair agent, claude-opus-5-6)

**Second cycle: take `kits/REP-final3`, sections 13 to 22. What follows here, down to section 12, is the first cycle's and stands as it was handed in at 18:22 UTC.**

**Kit held: `kits/REP-held` (made 18:12:28 UTC, 2026-12-25, six files). There is no REP-final and no proof build.** Both finding tests are
green on it, and it brings back the answers that item 92 of 13.17 was repaired for as critical: 4.0733 for 4.25 on seed 1305 and on the model beside it, in the
search and in `Automatic()`, and a value below the optimum on 218 of the 2,184 siblings in the search (the facade's test is red too). The session holds the reading of the brief too wide as written; that question is the owner's.
Sections 10 to 12 have what decides it, taken offline after the last build; sections 1 to 9 describe the kit as it was built.

"One model, one optimum; and no "optimal" that is worse than a point the search's own rule admits." Tests
`anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits` (red on 63, 85, 406, 793, 980) and
`oneModelHasOneOptimumWhicheverEngineSolvesItsNodes` (red on 85, 155, 778) of `ReviewTRE01GroupTests.swift`.

The reading the kit was built to is the session's: `.optimal` promises the optimum among the points that the search's own rule for
incumbents admits on the problem as given (`IncumbentRule.admits`).

## 1. The mechanism, as measured

The rule for incumbents takes a point up to 1e-7 of a row's unit beyond a side. Three places call a part of the model empty by the
sides as written, and by less than that:

1. Rule M1 (`boundTightening`) of the root presolve, with the rounding of an integer column's end behind it: 63 (x5 is read
   [2, 2], and [1, 3] on the sides as the rule reads them), 155 (x5), 406 (x1), 772 (x3), 980 (x3). Rules one at a time, on
   the five: without `boundTightening` no end is lost; `boundTightening` with `integerRounding` alone loses each of them; no
   other rule matters.
2. A node LP, or the LP of a strong-branching probe, that the engine calls infeasible: 778 primal (node 8: x5 = 1, x4 = -1,
   x2 in [0, 1], x7 in [0, 1], a certificate worth 1.13e-8 as written and -1.14e-8 on the sides as read; the dual simplex solves
   it as a leaf, 4.69263909), 793, and without the presolve's rules 63, 155, 772, 778, 980.
3. A leaf whose LP point the rule refuses and whose own whole solve says "infeasible": 85 primal, leaf x2 in [1, 2], x8 = 2,
   x6 in [2, 3] (the dual one has a point there that the final check's rule takes).

## 2. Counts before anything was built (brief, point 1)

Searches that ended `.optimal` with at least one part called empty by less than the rule allows, deterministic, both engines:

| family | such searches |
|---|---|
| planted mixed 1...1000, every default (about 1,260 `.optimal`) | 108 (55 models): 64 ends, 40 to 42 probes, 3 leaves, 1 node |
| the same without the presolve's rules | 82 (42 models): 73 to 76 probes, 7 leaves, 2 nodes |
| 1,300 healthy models (2,200 `.optimal`, 13,216 certificates asked) | 2 (one model, `pureint-166`) |
| the review's own family, 300 models (480 `.optimal`) | 11 (six models) |
| MIPLIB 3, 10 files, 500 nodes | 0 |

Every `.optimal` of the planted family that was worse than the own rule's optimum (54 of 2,000 searches, 46 without rules) had one.

## 3. What was built

`Sources/ZTronLPBranchAndBound/RuleReading.swift` (new) and edits of `TreeSearch.swift`, `BranchAndBound.swift`, `Constants.swift` of
that target. No presolve file changed, no public declaration added, renamed or removed, no new event.

- `CompiledLP.withSidesAsAdmitted`: the problem with its sides where the rule reads them (the sides of `ownrule.py`).
- `RuleReading`: as the search calls a part empty it asks the same evidence on that problem (the certificate of a node's or a
  probe's LP, the ends of the root presolve; a leaf whose own solve contradicts its LP point is kept as it is). A part for which
  it does not hold is kept. Where all of it holds, the answer is what it was and nothing else is run.
- `BranchAndBound.bestAdmitted`: where a part is kept, one more search, over the sides as the rule reads them, of those parts and
  of nothing else, with the answer in hand as the objective to beat and every point judged on the problem as given. Better
  point: that is the answer. Nothing better: the answer stands. Neither: `.feasible(stoppedBy: .searchExhausted)` with the best
  point, and a warning.
- `TreeSearch.offerFromInside`: a leaf of that search whose point the engine put beyond the rule (its own 1e-7 comes on top) is
  solved again with its integers fixed, its sides at 0.95 (then 0.5) of the allowance, in units 128 times finer.

## 4. Measured and not built

- **The same with the bounds that close a part asked too, and the second search over the whole model** (build 4). It reached
  `ownrule.py`'s value on six more hostile models, and changed answers that are right as written: 0.29 to -9,999,999.7 (a cost of 1e14),
  2.4 to -997.6, -19.54 to -101.0000001, -0.2280 to -0.2380, 27 and 35 of 60 models with a multiplier of the wrong sign by 0.01.
  Taken out: a point a hair beyond the sides of a part that has points as written is better only by what a side is worth.
  Left with today's answer are `cancel`-35, 62, 140, 143 and `wide`-136, 232 (-23.07714, -77.88298, -6.93266, 0.7372371, -89.35586,
  -74.67546; the own rule's optima: -23.57405, -77.89194, -6.957965, 0.724029, -90.35332, -74.71040).
- The part for rounding of the rule (2.2e-12 of the size of the terms) in the moved sides: 14 models of `cancel` and 4 of
  `wide` then left values on which the reference and HiGHS agree.
- A second search after every answer: the same answers on every family, for 70 % more time on the healthy models.
- Parts that the tree drops by the bound of their parent: marks on nearly every MIPLIB 3 file.
- Not tried, on the brief's word: one primal tolerance of 1e-6.

## 5. Pinned tests that the reading supersedes (left as they are, red now, green before)

| test | what it asks | why it is superseded | corrected twin |
|---|---|---|---|
| `SearchRepair4Tests.theLeafThatTheCheckerAcceptsIsReturnedAndCalledOptimalWhereItIs` (model 52) | `.feasible`, 16.42 | the brief's table: 12.0 | `AdmittedOptimumTests.theSearchEndsOnTheOptimumOfItsOwnRule` |
| `theRowReadingOfM1IsNotReadByTheReducingRun` | the value without the point x0 = 1 | x0 = 1 is an admitted point worth -1 (HiGHS default -0.99999998, at 1e-9 -0.04999998) | `AdmittedOptimumTests.theWholeNumberThatTheRootPresolveTookIsLookedAt` |
| `withoutTheOptionTheEngineIsNotAsked` | no certificate is asked for without `dualProofs` | the repair has to ask | `RuleReadingTests.everyCertificateThatIsAskedForHolds` |
| `besideNodePropagationEveryRowHoldsAtEveryFeasiblePoint` | the test's recorder pairs a certificate with the LP that any worker began last; probes run beside each other | the recorder, not the certificates | the same twin, with `.mostFractional` |

**Not superseded, broken by the kit** (red on build 6, green before; the first in the early lists, the others in the suites of the Optimizer target that
were asked by filter, `logs/optimizer-suites-after.log`):

| test | asks | build 6 |
|---|---|---|
| `LargeSidesRepairOrderTests.seed1305IsAnsweredInEveryOrderOfItsColumns` | 4.25 in three orders | 4.0733 in all six runs |
| `seed1305`, `theModelBesideSeed1305` | 4.25, search and `Automatic()` | 4.0733 in both |
| `theSiblingsOfSeed1305` | 2,184 exact optima | 218 below (entry 1/100: 44, 1/1000: 59, 1/10000: 56, 1/100000: 59) |
| `theSiblingsOfSeed1305InTheFacade` | the same through the facade | red |
| `aSearchThatHadNoProofHasOne`, seed 29680 | -3.333710875 | -11.3081414805 |
| `aBoundThatDecidesInItsLastPlaceHasOneOfItsTwoOptima`, seed 62572 | 13.5076 or 15.5076 | 12.2275755721 |

**Seed 1305.** 4.25 is the optimum of the model as typed and HiGHS's at its defaults. The six runs answer 4.0733333 at whole numbers (0, 0), for which
the model as typed has no point. The rule for incumbents takes that point, so by the reading as written it is the answer to give; item 92 calls it wrong.
Both cannot stand. Section 10 has the numbers.

**What the reading does to the planted family**, by HiGHS 1.16.1, of the 30 models whose answer moves with every default: today's value is the
optimum at 1e-9 for 23; HiGHS at its defaults gives the new value for 18, today's for 8, none for 4. Without the presolve's
rules, 27 models: 21; 18, 6, 3. (`authors/scratch/rightnow.py`, `rightnow5.txt`.)

**Model 831** (22.526084 before, 19.00000045 now, both engines, with the presolve's rules and without) is the one answer of the families that leaves the value of
the reference run. The reference is wrong there. In exact arithmetic the new point misses no side by more than 0.978 of the plain part
of what the rule allows (rows 0, 2, 3, 4: 0.926, 0.978, 0.900, 0.894), so it is a point of the reference's own problem; HiGHS on that problem
gives 19.0000004500005 at its defaults, and at 1e-9 with the whole numbers of the new answer 19.0000004499995 (at 1e-9 and free: 22.526, the value
that the reference has). `authors/scratch/m831.py`.

## 6. The defect of my own that build 5 showed, and its correction (build 6)

On build 5 some answers that are right went from `.optimal` to `.feasible(stoppedBy: .searchExhausted)` at the same point: planted 13 of 2,000
searches, without the presolve's rules 11, the review's own family 3 of 600, hostile (without planted) 9 of 2,400, healthy 0 of 2,600; and
`WholeRowsRepairTests.aModelWhoseIntegerRowRefusesTheWiderPointsHasItsOptimum` (model `cancel`-34, primal). Cause: the second
search looks only in the parts that were kept, and the answer in hand lies in none of them. Where every part is closed, the
least of their bounds is above the objective to beat, `SearchTree.checkBound` takes that for a contradiction and keeps no
bound, and the caller read "infeasible without a bound" as "nothing shown". Correction, `BranchAndBound.swift`: "infeasible" from the tree (at
least one node processed) is the proof; only one from before the tree proves nothing. The session allowed one build for it.

| family | searches | the same in everything on build 6 | moved | right today and moved |
|---|---|---|---|---|
| planted, every default | 2,000 | 1,942 | 58 (54 `.optimal`, 2 `.feasible`, and 831 twice) | 0 |
| planted, without the presolve's rules | 2,000 | 1,949 | 51 (46, 3, and 831 twice) | 0 |
| the review's own | 600 | 600 | 0 | 0 |
| healthy | 2,600 | 2,600 | 0 | 0 |

"Right" is by the reading: each value that moved was worse than the rule's optimum and now equals it (`authors/scratch/rightbyrule.py`; for 831
see above). By the model as written it is another count: section 5.

## 7. Cost

Sum of the searches' own seconds, one run each: healthy 55.15 before, 54.76 on build 5 (load 5 to 7); own 6.62, 7.08; planted without
rules 4.69, 4.79; planted 5.10, 8.41 (the first of that run; 5.76 on build 4). On build 6 the machine had a load of 55 to 72 and the times say
nothing. The reading costs one more bounds-only presolve (egout 23 ms; p0201 17 ms of 23.5 s), and one certificate check for each
part that is called empty.

## 8. What is left, with today's answers

- A part that has points as written is judged as written: `cancel`-35, 62, 140, 143, `wide`-136, 232 keep an answer that is worse than the
  rule's optimum (12 searches of the 4,400 hostile ones; values in section 4). On purpose, see there.
- `.reduce` and cuts kept as rows have no reading: their LPs do not have the rows of the problem as given. So the two presolve modes can
  differ: on the model of `theRowReadingOfM1IsNotReadByTheReducingRun`, `.boundsOnly` answers -1.00000008 and `.reduce` -0.04999998. Planted family
  on build 4, worse than the rule's optimum before and after: `.reduce` 30 and 30, cuts 30 and 11.
- `.infeasible` answers are as they were: where the rule has a point and the search says "infeasible" (planted 353 primal, 348 dual), model 67 with the
  primal simplex (the dual one answers -52.1192), 271, and 406 without the presolve's rules among them.
- Nothing is asked of: an engine that shows no certificate, two bounds that cross, parts dropped by the bound of their parent, reduced-cost
  fixing, the propagation of an option, the rows of `dualProofs`, a leaf's whole solve without a refused point before it.
- With a gap of 1e-9 the models 268, 270, 417, 729, 772 ended `.feasible(stoppedBy: .searchExhausted)`, each with a better point than before (build 4).

## 9. Which run was made on which build

- Build 4 (the design with bounds, section 4): the lists bb1 to bb6 of the search target; the other options (3 workers, `nodePropagation`,
  `dualProofs`, interior point, gap 1e-9, cuts, `.reduce`); MIPLIB 3.
- Build 5 (the design as handed in, with the defect of section 6): list bb3 whole; the 20 names of the early lists; all families.
- Build 6 (as handed in; one comment of a test was corrected after it, no code): the finding's tests, all tests of mine, all families, the names of the
  early lists, the neighbouring suites.
- Build 6, by filter only: 75 tests of the Optimizer target (its suites on seed 1305, on ends and on the family of MPR-03); a 76th,
  `whatTheRuleCostsOnAModelOfAHundredThousandEntries`, a timing, was still running and was stopped by me.
- **Never taken**: on build 6 not one whole list. Whole on build 5: bb3. Whole on build 4 only (the older design): bb1 to bb6. Never whole on any build: Optimizer.
  Never at all: Integration, CPSAT, the pins, Core, Simplex, InteriorPoint (no file of theirs changed). No release build. No proof build, so the new tests were not
  seen red with the repair taken out (two of them were red on build 5's defect). `lean/ClosedOnTheRule.lean` is not compiled.
- `bigside`-77 (hostile, 68,703 nodes) ended at the runner's limit of 30 s on build 6 at a load of 65. On build 5, at a load of 8, it was the same as before in
  nodes, iterations and answer.

## 10. What decides the reading (offline, exact arithmetic on the doubles as stored)

Scripts in `authors/scratch`: `gen.py` (the models, number for number; 29680 and 62572 ported from the test's generator), `measure.py`, `least.py` (exact linear programs in fractions), `separate.py`, `inpart.py`,
`table1.py`, `narrower.py`, `says.py`, `sibsays.py`, `variant.py`, `variantsays.py`, `last.py`. The points are build 6's own (`decide.out`, no new build).

**The points of the wrong value.** "Allowance" is 1e-7 times the row's unit (1 in every row here), or 1e-7 of a bound, without the part for rounding. Every
point found sits at 1.0000 of it on the sides that hold it, because the second search is an LP over the moved sides. What tells more is the least share of the
allowance at which that choice of whole numbers has a point at all.

| model | value, exact | misses of the point found (side) | least share | beyond the end that M1 shows as written |
|---|---|---|---|---|
| seed 1305, whole (0, 0) | 4.0733333, 4.25 | row 2 (-12000.0004), row 3 (15), row 4 (4.3): 1e-7 each; x4 >= -4: 4.1e-10 | 0.0044 (4.4e-10) | x2 = 3.98667 for x2 >= 4.00000002: 0.01333 |
| the model beside it | 4.0733333, 4.25 | the same rows (side -12000.000399); x4: 7.8e-11 | 0.0011 | x2 >= 3.99: 0.00333 |
| sibling 40000/39990/100/4 | 4.0633125, 4.25 | row 2 (-12000.04), row 3 (15.023125), row 4 (4.3): 1e-7; x4: 3.3e-9 | 0.033 | x2 = 3.99900 for 4: 0.0010 |
| seed 29680, whole (4, -3, -1) | -11.3081, -3.3337 | the eight chain rows (side -1), row 1 (-0.8889), row 5 (-2.6139): 1e-7 each; x12 >= 0.11111113: 2.1e-8 | 0.27 (2.7e-8) | x2 = -1 for 2: 3; x4: 3.75 |
| seed 62572, whole (2, 3) | 12.2276, 15.5076 | the ten chain rows (side 0.5), row 1 (-1.5826), x2 >= -1: 1e-7 each | 9.9e-8 (9.9e-15) | x1 = 3 for 4.000036: 1.00004 |

**Does item 92's code shut them out?** Yes in the first search, by the ends of rule M1 on the sides as written, and never by the reading of a row of whole
numbers (none of these models has a row of whole columns alone). 1305 and its siblings: the end of the continuous x2 from row 2, handed to the engine because the row
does not show it (`isHeld`: 1e-7 times 3000 over 1e-4 is 3 units of x2, more than `boundTighteningImprovement` = 1e-3). The two chains, whose pins are
item 100's (`PlainEndsRepairTests`): the end of the whole column at the head, after 8 (29680) and 7 (62572) rounds of M1, rounded inward
(`PresolveRules+MILP.swift`, `wholeEnd`). The ends and rounds are from M1 run in fractions here; the package's own ends were not printed. The kit's second
search loses both, because its presolve starts from the moved sides: x4 lower by 1e-7 is 3e-4 in row 2 and 3 units of x2.

**The better points of the finding's nine models** (52, 63, 85, 155, 406, 772, 778, 793, 980: the models whose answer moves; the tests' own are the last
eight without 772). The largest miss of each point found is 0.9965 to 1.0064 of the allowance too (over 1 by the rule's part for rounding), at sides from
1e-10 to 1.2e7.

| | 52 | 63 | 85 | 155 | 406 | 772 | 778 | 793 | 980 |
|---|---|---|---|---|---|---|---|---|---|
| least share | 0.900 | 0.900 | 0.900 | 0.900 | 0.900 | 0.900 | 0.519 | 0.900 | 0.898 |
| least distance beyond the root's ends | 8.6e-8 | 2.1e-7 | 9.0e-8 | 3.4e-7 | 9.0e-8 | 1.2e-7 | 1.0e-8 | 7.6e-8 | 1.3e-7 |

**Is there a measure that tells them apart?**

- **The rule's own measure: no, and it is the wrong way round.** The wrong points need less of the allowance (9.9e-8 to 0.27, the siblings 3.3e-5 to 0.513) than the
  finding's (0.519 to 0.900; all 36 moved models from 0.503, and `hair`-63 needs 2, in a row of whole columns alone, which the rule reads to 1e-6).
  An allowance that takes the finding's points (0.900) takes every wrong one; a lower one loses the finding's first. Nearest pair that crosses: planted 778
  (0.519) and sibling 39605/39451/100/400 (0.513). The size of the side does not tell them apart either (0.5 to 1.2e6 for the wrong points, 1e-10 to 1.2e7 for the finding's).
- **Ends inside a part (whole numbers fixed): no.** 62572 is at 1.0e-6 and planted 980 at 1.1e-6; planted 712 is at 2.6e-3 and sibling 39900/39890/100000/400 at 1.0e-3.
- **Ends at the root: yes.** Take for each column the ends that rule M1 gets on the model as written, run on until nothing moves (whole columns between their bounds,
  not rounded), and measure how far the point lies beyond them, in the column's own units. All 36 models that moved: at most 6.6e-7 (the nine: at most 3.4e-7). The
  wrong points: at least 9.95e-4 (203 siblings), 3.3e-3, 1.3e-2, 1, 3.75. One round of M1 is not enough (62572: 0).
  **Threshold: 1e-6, absolute, in the column's own units.** Margins: 1.5 to the furthest moved model (3.0 to the nine), 995 to the nearest wrong sibling.
  It is HiGHS's own line: on one small model per distance (`line.py`, `line2.py`: a whole column whose row shows the end, and a continuous column behind a whole
  choice, ends of 1, 2, 20 and 200) its defaults take the point at 0.99e-6 beyond the end and not at 1.01e-6. Without its presolve it takes the continuous one at every
  distance tried, up to 1e-2. The gap between 6.6e-7 and 9.95e-4 is one between two families of tests: the distance is the miss times the row's
  largest entry over the column's own, and models can be made for any value in between.
  One pin lies inside: `theRowReadingOfM1IsNotReadByTheReducingRun`, x0 = 1 for x0 <= 0.9999996, 4e-7; HiGHS's defaults take that point.

**What such a rule would answer** (HiGHS at 1e-9 on the model as the rule reads it, with those ends as bounds; no code of the package):

| models | rule as it is | with the ends, 1e-6 absolute |
|---|---|---|
| 1305, beside, 29680, 62572 | 4.0733, 4.0733, -11.308, 12.228 | 4.25, 4.25, -3.33371, 15.5076 |
| 2,184 siblings | 217 below | 2,184 exact |
| planted, 30 moved; without rules, 27 | build 6's value on 29, 26 (not 831, see 5) | 30, 27 |
| hostile, 35 moved (30 of them planted) | 33 (not 831; `hair`-164 "Infeasible") | 34 (`hair`-164 "Infeasible", with the ends and without) |

With 1e-6 or 1e-5 times max(1, |end|) the same, but 13.5076 (the optimum as typed) on seed 62572 at 1e-5.

A better point under the narrower rule is one under the wider rule too, so it can move no answer that the kit leaves.

**HiGHS 1.16.1 on the same models** (default, default without presolve, at 1e-9):

| model | default | no presolve | 1e-9 |
|---|---|---|---|
| seed 1305 | 4.24999997865 | 4.25 | Infeasible (it is, as stored, by 2.1e-8 of x2) |
| beside | 4.249999999167 | 4.249999999167 | 4.249999999167 |
| 29680 | -3.333710875 | -3.333710878 | -3.333710875 |
| 62572 | 15.5075757573 | 13.5075757574 | 15.5075757573 |
| the 203 siblings that my runner finds wrong on build 6 (one worker, deterministic; the package's test counts 218) | 199 exact, 4 "Infeasible" | 193 exact, 10 below | not asked |
| the nine | the kit's value on 52, 772, 778, 793; today's on 155; "Infeasible" on 63, 85, 406, 980 | the kit's on 85 too, today's on 980 | today's on 155, 778; 22.816 on 52; else "Infeasible" |

So item 92's papers are confirmed: 4.25 at its defaults, with its presolve and without.

## 11. How to pick it up, if the narrower rule is chosen

The mechanism of section 3 stays. To add (none of it is written or built):

1. `RuleReading.swift`, beside `CompiledLP.withSidesAsAdmitted`: the root's ends of the model as given, run on, rounded outward, each moved out by
   1e-6 (a constant beside `insideShares` in `Constants.swift`). The bounds of the first search's presolve will not do: whole ends are rounded there.
2. `BranchAndBound.bestAdmitted`: those ends as column bounds of the second search's problem, before its presolve.
3. `TreeSearch.isAdmittedByTheRule` in a second search: a point beyond them is refused.
4. `RuleReading.init(_:searched:feasibility:)`: a whole number beyond them opens no part.
5. The promise of `.optimal` in `BranchAndBound.swift` (346 to 355) and the twins; the pins of the second table in section 5 should be green again.

## 12. By-catch: item 92's answer in today's search, where the end does not show at the root

The siblings with the lower bound of x4 moved to 16 times its size and asked for by a row only where x0 = 0 (`x4 + 10 x0 >= -size`, `models/variant.txt`): the
optimum stays, and the first search itself (its own point, no second one's) answers 230 of 2,184 below it, `.optimal` (the rule takes 217 of the points, the checker all). HiGHS on those
230: 114 below at its defaults, all 230 without its presolve, none at 1e-9. Ten more are above by at most 8.2e-5 of the value, inside the search's relative gap of 1e-4.
Seen on build 6; the state before the kit was not run on them. No test was written.

# Second cycle (18:25 to 19:24 UTC, 2026-12-25)

## 13. The decision, and what is handed in

`.optimal` promises the optimum among the points that the rule for incumbents admits on the problem as given **and that lie at most 1e-6, absolute, in the
column's own units, beyond the ends that rule M1 shows at the root on the model as given** (run on until nothing moves, whole columns between their bounds and
not rounded, the ends rounded outward). The decision is the session's; I have not widened or moved it.

**Take `kits/REP-final3`** (19:24:16 UTC, eight files; the tree that the sixth build compiled). `kits/REP-final2` is the tree of the fifth build and stays as it was: the
same code, with wrong numbers in three comments and one test case less. `kits/by-catch` holds the finding test of section 12 and is no part of the repair.

What was built, by the five points of section 11:

| point | where | what |
|---|---|---|
| 1 | `RootEnds.swift` (new), `Constants.swift` | the ends; `rootEndsReach` = 1e-6 is the threshold and stands once, with its measurement; `rootEndsStep` 1e-9 and `rootEndsSweeps` 16 end the run |
| 2 | `RuleReading.swift`, `bestAdmitted` | the second search's problem has its columns no further out than the line (`RootEnds.narrowing`), before its presolve; so have the LPs "from inside", by the same shares as their sides |
| 3 | `TreeSearch.isAdmittedByTheRule` | in a second search a point beyond the line is refused (`RootEnds.hold`) |
| 4 | `RuleReading.init`, `close`, `leaveOpen` | a part is kept as far as it reaches within the line, and not at all where it lies beyond it |
| 5 | `BranchAndBound.swift` | the promise in the doc of the type; the verdict takes "infeasible before the first node" for a proof where the answer in hand lies beyond the line itself |

## 14. The ends, and what they cost

Each row gives each of its columns an end from the ends of the others. The sums are kept in two doubles, and an end is moved outward by more than the sum and the
quotient can be off by, so no point that the model has as written lies beyond one (test `noPointAsWrittenLiesBeyondAnEnd`, 2,000 models met exactly by a planted
point; Lean T4). The rows of a column are asked again after a step above 1e-9. The run ends after 16 sweeps over the nonzeros at the latest: 200 of 2,200
planted and hostile models reach that limit, the mean is 4.5 sweeps, seeds 29680 and 62572 take 6.0 and 4.4.

Cost, debug, load 4.5, on build 3: 0.06 s beside 4.8 s of root presolve on 96,000 nonzeros (20,000 columns, 12,000 rows); 4 to 11 % of a root presolve on the ten
MIPLIB 3 models. Not taken again with the change of section 15, which adds comparisons and no sweep.

**The hole of build 3, my own.** The run stopped where two ends of a column cross. Then a row that contradicts itself in the last places takes the line away
from the whole model: behind `1000 y + 0.001 z = 1000.001` with y and z fixed at 1 (missed by 2.4e-14, z's ends cross by 2.4e-11) **207 of 222 models were `.optimal` below their
optimum**, by both engines, seed 1305 among them with 4.0733 for 4.25. The 222 are the four models of items 92 and 100 and the 218 siblings whose admitted point beats the optimum. HiGHS has all 29 of them
that I asked right, at its defaults. Nothing of the lists asked for would have shown it.

M1 itself goes on past a crossing within its tolerance (`tighten`: the column takes the row's value). From build 4 on the run goes on too:
- an end that crosses the other by at most 1e-9 meets it;
- where they cross by more, the column keeps both, and a row reads it where the line lets it lie, 1e-6 beyond both;
- where a column has no value left within the line (crossed by more than 2e-6) the run is over, there is no reading, and the answer is the first search's, as before the kit.

Six ways to read a crossed column were tried offline (`authors/scratch/ends5.py`). Taking the row's value as M1 does, the other end as HiGHS does, or what lies between puts the
better point of model 980 at 1.2e-6 to 1.8e-6, beyond the line, because the contradiction of a planted model (about 1e-7) grows from row to row. The way taken leaves it at 1.3e-7 and keeps
the siblings' false points at 9.95e-4.

Test: `aRowThatContradictsItselfInItsLastPlacesTakesNoEndFromTheOthers`, all 218 siblings behind that row and behind the same with its side 1e-10 less (z's ends cross by 1e-7), both
engines, 872 searches, all right. So both rules for a crossing are tested by an answer. On build 4 all 222 models behind the first row were right by both engines (`contra-c2b4.out`).

## 15. The 14 planted points that crossed the line with that change

`thePlantedPointsBeatNoAnswer` counted 935 points within the line and 65 beyond on build 3, and 921 and 79 since build 4. The 14 are seeds
180, 235, 353, 357, 411, 570, 593, 700, 709, 810, 847, 862, 881 and 885 (`authors/scratch/crossed14b.py`, which makes the 1,000 models bit for bit as the package does).

Why: none of the 14 has a point as written, and two ends cross in each, because the planted point stands at nine tenths of what the rule allows in several rows at once. Build 3 stopped at
the first crossing, in the middle of a row, where the point was 9e-8 to 8.0e-7 beyond an end. Read on, the other rows put an end 1.0e-6 to 3.5e-6 from the point in 13 of them and 2.8e-4 in 881.
All 14 are answered "infeasible" by both engines, before the kit and with it, and none is among the models whose answer moved. So the count moved and no answer did.

## 16. What had to hold

- **Both finding tests** green, unedited, on every build of this cycle.
- **The seven pins** green, unedited, on every build: `theSiblingsOfSeed1305` (2,184 of 2,184), `theSiblingsOfSeed1305InTheFacade`, `seed1305`, `theModelBesideSeed1305`,
  `seed1305IsAnsweredInEveryOrderOfItsColumns`, `aSearchThatHadNoProofHasOne` (29680), `aBoundThatDecidesInItsLastPlaceHasOneOfItsTwoOptima` (62572). By my runner also with the dual
  simplex: 2,184 of 2,184.
- **Families** (build 4 against the state before; "the same" is status, objective to the last digit, nodes and iterations):

| family | searches | the same in everything | moved |
|---|---|---|---|
| planted, every default | 2,000 | 1,942 | 58, of 30 models |
| planted, without the presolve's rules | 2,000 | 1,949 | 51, of 27 models |
| the review's own | 600 | 600 | 0 |
| healthy | 2,600 | 2,600 | 0 |
| hostile (holds the planted ones again) | 4,400 | 4,332 | 68, of 35 models |

- **Every answer that build 6 moved still moves**, to the same status and value; no other answer moves. bigside-77, which build 6 stopped at my runner's 30 s, is again as before the kit. All moved points are
  taken by the rule and by the checker, and lie within the line; `f` is `.feasible(searchExhausted)`, all others are `.optimal`:

  | model | searches | before | now | beyond an end by at most |
  |---|---|---|---|---|
  | 14 | 4 | -4.9011302 | -6.9011313 | 1e-07 |
  | 52 | 4 | f 16.42127 | 12 | 1e-07 |
  | 63 | 3 | 8.9999999, f 9 | 4.9999999 | 9e-08 |
  | 82 | 4 | 16.606091 | 8.8958178 | 1.3e-07 |
  | 85 | 2 | -13.698465 | -16.701237 | 1e-07 |
  | 141 | 4 | 8.170803 | 1.9999994 | 3.6e-07 |
  | 155 | 3 | 0.070885476 | -0.29880626 | 3.4e-07 |
  | 178 | 2 | 22.762192 | 16.890672 | 1e-07 |
  | 186 | 4 | -12.450242 | -19.272535 | 1e-07 |
  | 256 | 4 | -15.302729 | -17.931028 | 1e-07 |
  | 270 | 2 | -3.3505129 | -5.9205578 | 1e-07 |
  | 326 | 4 | -7.2397428 | -10.396154 | 9e-08 |
  | 382 | 4 | -14.204229 | -16.346011 | 1e-07 |
  | 393 | 4 | 2.2114603 | 1.9997832 | 8.8e-08 |
  | 406 | 2 | -21.422789 | -25.000002 | 1.8e-07 |
  | 499 | 4 | -11.863104 | -11.999999 | 1.8e-07 |
  | 559 | 4 | 9.1455112 | -1.6132966 | 1e-07 |
  | 657 | 2 | 21.483599 | 21.280765 | 1.7e-07 |
  | 674 | 4 | 1.2450862 | -2.1183345 | 1.1e-07 |
  | 712 | 4 | 1.2687737 | 0.99999833 | 1e-07 |
  | 729 | 4 | -28 | -32.000001 | 1e-07 |
  | 758 | 4 | 0.50412587 | -5.1125487 | 8.6e-08 |
  | 772 | 4 | -7.9161474 | -11.418112 | 1.2e-07 |
  | 778 | 3 | 10.720209 | 4.6926384 | 1e-07 |
  | 793 | 4 | -25.934901 | -31.619559 | 1e-07 |
  | 800 | 4 | -12.053699 | -22.365834 | 1.8e-07 |
  | 815 | 4 | 1.4873902 | -9.6397753 | 1e-07 |
  | 831 | 4 | 22.526084 | 19 | 9e-08 |
  | 853 | 2 | 12.618035 | 12.28962 | 6.6e-07 |
  | 940 | 4 | -57.932049 | -66.050193 | 1.5e-07 |
  | 980 | 4 | 16.434008 | 11 | 1.3e-07 |
  | hair-63 | 2 | -8.9999995 | -11 | 9e-08 |
  | hair-64 | 2 | 2.1025302 | -5.046311 | 2e-07 |
  | hair-130 | 2 | 13.291419 | -7.3752478 | 2e-07 |
  | hair-138 | 2 | -23.208403 | -25.763626 | 2e-07 |
  | hair-164 | 2 | 12.000001 | 6.0000001 | 2e-07 |

  831 is the one that beats the reference, which is wrong there (section 5).
- **The four superseded tests** are red under the narrower reading as well, all four, each with its green twin of section 5: `theLeafThatTheCheckerAcceptsIsReturnedAndCalledOptimalWhereItIs`
  (model 52: 12.0, 1e-7 beyond), `theRowReadingOfM1IsNotReadByTheReducingRun` (4e-7 beyond; HiGHS -0.99999998 at its defaults and -0.04999998 at 1e-9, in the twin's doc), `withoutTheOptionTheEngineIsNotAsked`,
  `besideNodePropagationEveryRowHoldsAtEveryFeasiblePoint`.
- **The other lists, by filter, on build 4**: the names of the early lists, 21 tests, red exactly those four; the neighbours, 66 tests, and the 75 Optimizer tests in 20 suites: nothing red that was not red before the first
  cycle. `theModelsListedAsFailingWithTheOptionStillFail` (F4) is red as it was before me.

## 17. The line, on both its sides

- Siblings of seed 1305 (`thePointsOfTheSiblingsLieBeyondTheLineAndBeatNoAnswer`): 1,560 have a point with x1 = 0 that the rule takes, all beyond the line, by 9.9e-4 to 0.80; 218 of them beat the optimum; every answer is exact.
- Planted models (`thePlantedPointsBeatNoAnswer`): 921 points within, 79 beyond, none better than an `.optimal` answer.
- One whole column (`aWholeNumberBesideTheEndOfItsColumn`): 0.99e-6 taken, 1.01e-6 refused, as HiGHS 1.16.1 at every one of 19 distances from 0.9e-6 to 1e-3.
- One continuous column behind a choice (`aContinuousColumnBesideItsEndBehindAChoice`): ours turns between 1.09e-6 and 1.11e-6, HiGHS between 0.99e-6 and 1.01e-6. The row beside the column may be missed by
  1e-7 as well, so the best point lies d - 1e-7 beyond the end: by the words of the decision it is within the line up to d = 1.1e-6.

**A limit, for the session to judge.** On that second model at d = 1.11e-6, 1.15e-6 and 1.2e-6 (ends 1, 20, 200, both engines) the answer has the right value, 1, but is `.feasible(stoppedBy: .searchExhausted)` with a warning;
at 1.09e-6 and below and from 1.25e-6 on it is `.optimal`. The first search alone calls it `.optimal`, and so must the state before the kit, which has no second one (by reasoning: it was not run on these models). Cause: the node engine meets the line within its own 1e-7, the point it finds lies just beyond, and the
second search leaves the leaf open. By the letter of the first brief ("changes an optimal that is right today") that is a change; no model of the families lies in that strip. Remedy, not built because the brief says "nothing else": ask the leaf's LP once more over the whole
share in the finer units of `insideUnits` and close the leaf where it has no point; about ten lines in `offerFromInside`, and the strip would shrink from about 1e-7 to about 1e-9 (an estimate).

## 18. The by-catch

`ReviewTRE01GroupLineFindingTests.noSiblingWithItsBoundInARowIsAnsweredBelowItsOptimum` (Optimizer target; primal simplex, default gap, deterministic): 2,184 answers, all `.optimal`, **230 below the optimum**. The narrower reading does not
change the count: 230 on build 6 and on builds 1 to 4 of this cycle; by my runner one and the same set of models on build 6, on builds 3 and 4, and there by the dual simplex too. They are points of the first search's own leaves, about which the line is not asked. HiGHS on those
230: 114 below at its defaults, 230 without its presolve, 0 at 1e-9. By 0.004 to 0.19; the rule takes 217 of the points, the checker all 230. Ten more answers are above the optimum, by at most 8e-5 of the value and so within the default gap.
**Not run on the checkout without the kit**, which is what the session does with it. Its header comment was corrected after build 4 (type checked).

## 19. Mutants for the session (line numbers of `kits/REP-final3`; none was built)

| | file, line | as it is | replacement |
|---|---|---|---|
| A | `RootEnds.swift` 41 | `        var sweep = (0..<problem.m).filter { hasASide[$0] }` | `        var sweep: [Int] = []` |
| B | `BranchAndBound.swift` 1296 | `            let parts = await search.reading?.openParts ?? []` | `            let parts: [[BoundChange]] = []` |
| C | `BranchAndBound.swift` 1326 | `                    && (second.nodesProcessed > 0 \|\| !RootEnds(of: problem).hold(held))` | `                    && (second.bound != nil \|\| !RootEnds(of: problem).hold(held))` |
| D | `RootEnds.swift` 114 | `                if lower[j] - upper[j] > 2 * BranchAndBoundConstants.rootEndsReach { return nil }` | `                if lower[j] > upper[j] { return nil }` |

(In C the two bars are plain `||` in the file.) What has to turn red, by reasoning, and for A and B from build 6 and the state before the kit:

- **A**, the ends taken out: the seven pins; of mine `thePointsOfTheSiblingsLieBeyondTheLineAndBeatNoAnswer`, `aRowThatContradictsItselfInItsLastPlacesTakesNoEndFromTheOthers`, `thePlantedPointsBeatNoAnswer` (its count), `aWholeNumberBesideTheEndOfItsColumn`,
  `aContinuousColumnBesideItsEndBehindAChoice`, `noPointAsWrittenLiesBeyondAnEnd` (its count), `theEndsRunOnUntilNothingMoves`, `endsThatCrossLeaveTheColumnWhatIsInReachOfBoth`, `aColumnKeepsWhatLiesWithinTheLine`, `aPartIsKeptAsFarAsItReachesWithinTheLine`.
- **B**, the second search taken out: both finding tests; of mine `theSearchEndsOnTheOptimumOfItsOwnRule`, `noModelOfTheFamilyHasTwoOptima`, `everyOptimalAnswerOfTheFamilyIsTheOptimumOfTheRule`, `theWholeNumberThatTheRootPresolveTookIsLookedAt`,
  `theAnswerOfTheSecondSearchIsWhole`, `anAnswerThatTheSecondSearchLeavesOpenIsNotCalledOptimal`, `thePlantedPointsBeatNoAnswer`, `aWholeNumberBesideTheEndOfItsColumn` and `aContinuousColumnBesideItsEndBehindAChoice` (at 0.99e-6). The pins stay green.
- **C**, the correction of build 6 taken out: `RuleReadingTests.theSecondSearchLooksOnlyInThePartsItIsAskedAbout` with the primal simplex. Perhaps also `WholeRowsRepairTests.aModelWhoseIntegerRowRefusesTheWiderPointsHasItsOptimum`, red on build 5 from the same defect; with the line not established.
- **D**, not asked for, the hole of section 14: `aRowThatContradictsItselfInItsLastPlacesTakesNoEndFromTheOthers` (its second row; behind the first the ends meet before that line), `endsThatCrossLeaveTheColumnWhatIsInReachOfBoth` (1e-7 and 1.9e-6), and the count of `thePlantedPointsBeatNoAnswer` (934 and 66 by my prototype).

## 20. Lean

`lean/ClosedOnTheRule.lean` is brought up to date and **not compiled**. New since the first cycle: T4 `no_point_beyond_the_ends` and `ends_that_cross_show_no_point`; T5 `nothing_better_within_the_line`; T6 `how_far_beyond_the_end_of_a_row`; refuted, R3 `an_admitted_point_can_lie_far_beyond` and
R4 `a_point_within_the_line_can_be_none_as_written`. So: no point as written is beyond the line; where every part that was called empty has nothing within the line, or has been searched there, nothing of the rule within the line is better but by what a bound's
own sides are worth. It does not say that 1e-6 is the right line, and nothing about a point beyond it, about doubles, or about the ends of the others behind a column whose ends cross.

## 21. Which run was made on which build, and what was not checked

| build (UTC) | what | asked on it |
|---|---|---|
| 1 (18:41 to 18:47), 2 (18:53), 3 (18:56) | the five additions; 2 has no allocation in the loop, 3 corrects tests | the finding, the pins, mine, the by-catch, all families, the early lists; neighbours and Optimizer suites on 1 and 3 |
| 4 (19:12) | the hole closed: **the code of the kit** | all of that again; the four, the siblings and the variants of section 18 by both engines; the 222 contradictions; 152 searches along the line |
| 5 (19:18), granted | three numbers in a test and two comments: `REP-final2` | the finding, the pins, my 28 tests: green but for F4 |
| 6 (19:23), granted | three comments, one more case in one test: `REP-final3` | the same: green but for F4 |

Between build 4 and REP-final3 no line of code in `Sources` changes, only comments (checked by diff).

**Not checked:** no whole list on any build of this cycle (the session takes all twelve). No mutant was built. Lean not compiled. Debug builds only. The families are deterministic searches with one worker, by both simplex methods; several workers, node propagation, the
rows of `dualProofs`, the interior point method, cuts and `.reduce` were asked on build 4 of the first cycle only, without the line. No MIPLIB model's answer was compared in this cycle. `whatTheRuleCostsOnAModelOfAHundredThousandEntries`, a timing, was left out. HiGHS was asked about 29 of the 222 models behind a contradiction, for each of the two rows.

## 22. Decided alone

- The run goes on past a crossing, and how a row reads such a column (section 14); it ends at 16 sweeps and below steps of 1e-9. An end left further out lets in more points and none less.
- Where a column has no value within the line there is no reading and the first search's answer stands: by the decision no point is left to compare it with.
- "Infeasible" from before the tree is a proof where the answer in hand lies beyond the line itself.
- A computed value of a continuous column may lie beyond the line by the rule's own part for rounding (2.2e-12 of the end); a whole one may not.
- The points of the first search's own leaves are not asked about the line (section 18). It is said in the doc of `BranchAndBound`.
- `RootEnds` stands in a file of its own, so the kit has eight files and not six.
- The strip of section 17 is left as it is and reported.
- The by-catch test is in the Optimizer's target, where the siblings are.
- Two numbers that I had written into comments without computing them were wrong by a factor of 1,000, and a third was out of date after build 4; they are the reason for the sixth build.

**To apply:** copy the eight files of `kits/REP-final3`. At 19:18 UTC the checkout's `BranchAndBound.swift`, `Constants.swift` and `TreeSearch.swift` were still those of `S/base`, and the other five files do not exist there.
