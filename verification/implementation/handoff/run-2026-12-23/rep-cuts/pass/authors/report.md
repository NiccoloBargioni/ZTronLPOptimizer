# REP-CUTS (2026-12-28): cuts that healthy rows lose. Model: claude-opus-5-6

- 04:23 UTC start; hand back by 06:27 UTC.
- 04:24 before-run of the filter (no build): `S/logs/cut-filter-before.log`, 902 tests, 137 s, names in `cut-filter-before-names.txt`.

## 04:35 UTC, measured on PKG as it is (build 1 of 5: only my diagnostic file ZZCutsFamily.swift added; copy in authors/scratch)
- Reviewer's family (generator of review-cut06-closing), seed 2026, 4,000 problems, 34,064 cases, every basic integer column, minEfficacy -inf:
  18,420 accepted rows, 17,059 cuts, 889 `.unbounded`, 472 `.cleaned`. At the product's optimum (exact factorization): 2,628 rows,
  2,463 cuts, 118 `.unbounded`, 47 `.cleaned`.
- Exact check (check06.py, Fractions, 101,149 point pairs, 17,059 recession cones): 0 violations. Logs: logs/diagnostic-before.log, logs/check06-before-2026.txt.
- netlib, every structural column taken for integer, 5 rounds of 1,048 rows: 388 cuts, 660 refused, 0 `.unbounded`, 234 `.cleaned`,
  digest ba7f712d8d031829, best round 0.9583 s (load average 2.04 3.89 5.78).
- Lean: lean/GomoryJointPay.lean compiled at 04:34 with the 4.36.0 binary: exit 0, no error, no warning, no sorry (lean/GomoryJointPay.compile.log).

## 04:43 UTC, the candidate repair of finding 1, tried on the dump before any source was changed (authors/scratch/proto*.py, no build)
- One joint pay over the rows with a nonbasic logical (or of the cut), base multipliers from a small phase-1 simplex, certified by J7 of the
  Lean file: wins 813 of the 889 `.unbounded` rows; at the optimum (exact) 112 of 118, at a node 28 of 28. 0 violations of the won cuts (check06.py).
- payable.py (exact linear program): of the 118 at the optimum 114 can be paid by any combination of sides at all; 2 of these have an exact
  coefficient below the floor on a free column that no side brings to 0: 112 is all there is.
- The same step on `.cleaned` rows would win 34 of 47 at the optimum: not in the brief, not built, reported.
- Lean: GomoryJointPay.lean again 0 errors, 0 warnings, 13 headline theorems, axioms propext, Classical.choice, Quot.sound.

## 04:45–04:55 UTC: both repairs written into PKG, build 2 started

Sources (all under `PKG/Sources/ZTronLPBranchAndBound/`):
- `Cuts/GomoryJointPay.swift` (new): `Substitution.payFreeColumnsTogether(of:lp:bounds:basis:)` and its parts
  `columnsPaidTogether`, `inverse(ofRowsIn:)`, `multipliers(meeting:values:signs:least:)`, `margins(errors:residual:)`,
  `addSide(times:within:lower:upper:)`.
- `Cuts/GomoryCuts.swift`: `gomoryCut` tries the joint pay for a row whose first try ends in `.unbounded`;
  `Substitution.add` is internal instead of private (the new file uses it); docs.
- `Cuts/Cut.swift`: `clean` drops the cheapest of the raised terms where §6.7's rule leaves more terms than the limit.
- `Constants.swift`: `jointPayColumns` = 16, `jointPayPivot` = 2⁻⁴⁰.

Tests: `CutTests+JointPay.swift` (suites `CutJointPayTests`: 200 seeded models of the family of finding 1 for each of its two tests, every cut
checked without rounding; `CutSupportLimitTests`: 5 tests of finding 2) and `CutTests+JointPayParts.swift` (suite
`CutJointPayPartsTests`: the step itself, guard pairs). The second file uses names that only the repair adds: it has to be
moved aside where the sources of `S/base` are put back; the first one compiles on both.

Correction to the first draft of `multipliers`, found by reading before the build: the tolerance for "nothing left to
meet" was relative to what was left, so that rounding left in a line could end in `nil`; it is now relative to the
largest term of a right-hand side.

## 04:56 UTC, build 2 of 5: FAILED (four type errors in my own test file, none in the sources, which compiled without a warning)
- logs/build-2.log. Fixed with explicit types.
- The prototype once more (proto5.py, tries=1 against tries=2): the second try of steps 4 and 5 wins nothing at an optimum or a node
  and 2 of 401 rows at random bases. It is taken out: one try, 811 of the 889 rows expected.

## 04:58 UTC, build 3 of 5 (54 s, no warning in my files): both finding tests green, mine green but for one threshold of my own
- logs/build-3.log, logs/mine-3.log, logs/diagnostic-3.log. Family, seed 2026: `.unbounded` 889 -> 77 (at the optimum, exact: 118 -> 6),
  cuts 17,059 -> 17,871, check06.py 0 violations (logs/check06-after-3-2026.txt); the 17,059 cuts of before are the same bit for bit.
- netlib: 388 cuts, digest ba7f712d8d031829 as before; best round 0.972 s (load 3.6).
- 05:02 filter in its own hold (logs/cut-filter-build3.log, 917 tests, 135 s): green now: both finding tests,
  aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother, anExactTinyCoefficientOnAFreeColumnThatNoRowCanBringToZeroKeepsItsCut.
  Red now: my threshold; theBoundsHandedInAreTheOnesOfThePayOfTheWeakeningAndOfTheCleaning (its pin was the finding itself).
- The pin re-read (CutTests+ReviewGaps.swift): `.unbounded(column: 1)` -> a cut violated by more than 0.99 that differs from the node's.

## 05:06 UTC, build 4 of 5 (13 s): 19 tests of mine and the findings green, both seeds and the searches
- The first guess of the margins also covers the least that `margins` adds: `.unbounded` 889 -> 75.
- seed 777, 2,000 problems: 8,732 cuts, 0 violations; `.unbounded` left at the optimum (exact) 2 of 1,296 rows.
- netlib best round 0.967 s (load 1.94). Family of my own test: 107 of 200 rows accepted, 74 (two sides) and 106 (one side) without
  single pays, 0 lost now, 5,079 points, 0 cut off.

## 05:11 UTC, before build 5 (the last): one weakness found by reasoning on the sign test, tried in Python first (mult.py, proto7.py)
- `multipliers` measured what is left to meet by the largest number of ALL lines: a coefficient of 3e-20 beside one of 1e-7 was taken for met,
  and the row then refused by the sign test although it can be paid. Each line is now measured by its own numbers. Same counts on the family
  in the prototype (363, 236, 112, 74, 14, 14), and the sign test never has to refuse there any more. 20,000 random systems: all answered.

## 05:12 UTC, build 5 of 5 (12 s, no error): the final tree; kit S/kits/REP-final (snap.sh)
- logs/build-5.log; logs/mine-5.log: 21 tests of mine and the two findings green.
- Family, seed 2026 (4,000 problems, 18,420 accepted rows): cuts 17,059 -> 17,873; the 17,059 of before the same bit for bit (same.py);
  814 of the 889 `.unbounded` rows have their cut, 118 -> 6 at the optimum with an exact factorization, 75 -> 1 off, 28 -> 0 at nodes.
  check06.py: 0 violations over 108,500 point pairs and 17,873 recession cones (logs/check06-after-5-2026.txt). Seed 777 (2,000 problems):
  8,732 cuts, 0 violations (logs/check06-after-5-777.txt).
- netlib: 388 cuts, 234 `.cleaned`, digest ba7f712d8d031829 as before; best round 0.912 s (load 2.31) against 0.958 s before (load 2.04).
- 05:12:50-05:15:29 filter in its own hold (logs/cut-filter-build5.log): 920 tests, 157 s (load 2.3 -> 7.0), 146 red names;
  red before and green now: 4 (both findings, aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother,
  anExactTinyCoefficientOnAFreeColumnThatNoRowCanBringToZeroKeepsItsCut); red now and not before: none.
- lint.sh on the lane: no message names a file of mine (logs/lint-before-build5.log; the 91 lines are of other files).

## 05:16-05:18 UTC, the proof run (the one extra build, 70 s; authors/scratch/proof.sh; all sources those of S/base, `diff -rq` clean)
- logs/build-proof.log, logs/proof-base-sources.log. Red with the sources of S/base: both findings, the two tests of others that the kit
  turns green, the pin re-read, rowsThatShareTheirFreeColumnsKeepTheirCutsAndNoneCutsOffAPoint (74 of 107 rows lost),
  rowsWithOneSideAreAddedInTheirDirectionOnly (106 of 107 lost), and four of the five CutSupportLimitTests.
  aCutWithinTheLimitIsCleanedByTheRuleAlone stays green there on purpose: it says that a cut within the limit is cleaned as before.
- CutTests+JointPayParts.swift tests functions that S/base does not have. It ran against a copy of the kit's GomoryJointPay.swift in the test
  target (authors/scratch/ZZJointPayMutants.swift, made by make_mutants.py): green as the kit has it, red with 10 of 12 one-line
  changes (margin, side, zero, limit, anyside, scale, closure, untested, transposed, least). Not red: `sign` (step 6 not asked) and `residual` (the
  inverse taken for exact): since the multipliers keep a margin of three no input of mine reaches either. Both are hypotheses of J7 and stay.
- The same dumps on S/base: seed 2026 byte for byte the dump of 04:35; seed 777: 8,445 cuts, 328 `.unbounded` -> 8,732 and 41, the 8,445 the same.
- 1,500 searches with Gomory cuts (seed 9000, 300 nodes), S/base against the kit: every status the same, every optimal objective the same to
  1e-14; cuts applied 490 -> 494; authors/scratch/search-base.txt, search-5.txt.
- The kit's files put back, `cmp` clean for all 7; the lane differs from S/base in these 7 files and no other.

## 05:19-05:27 UTC, after the proof run (no build; what the numbers above can carry)
- The new cuts alone (authors/scratch/newonly.py, then check06.py): 814 (seed 2026) and 287 (seed 777), 0 violations over 7,285 + 1,922 point
  pairs. The checker sees a cut that is too strong: the 814 with the right side raised by 1e-6·(1+|lower|) give 1,000 violations.
- The searches vary from run to run on one binary (worker threads): three runs on S/base differ in nodes or a last digit in 7 to 14 of the 1,500,
  with and without cuts; no status differs in any run. Only 416, 510, 513 and 961 differ between the kit and all three runs of S/base:
  each applies one more cut, same status, same objective. 918 stops at the node limit and its incumbent differs from run to run.
- Validity tests by enumeration, by name, green before and after: gomoryCutsAreValidByEnumeration, cliqueCutsAreValidByEnumeration,
  coverCutsAreValidByEnumeration, aggregatedCutsAreValidByMixedEnumeration, mirCutsAreValidInTheLoop, theLoopIsValidOnSmallModels,
  theCutsOfGeneratedProblemsHoldAtEveryIntegerPointOfTheirBoxes, mirCutsHoldAtEveryPointOfSmallMixedModels,
  theCutOfARowWithAMissHoldsAtEveryFeasiblePoint, theTextbookCutHoldsAtEveryIntegerPoint,
  theRowOfAnIntegerColumnWithoutABoundHasItsCutAtEveryIntegerPoint. The brief speaks of 5,000 models: no single test has that count.
- Reach: Cut.clean and gomoryCut are called by the cut separators only, and `cuts` is `.none` by default: the default search runs none of it.

### Met on the way, not from the repair (S/base answers the same), no test written (no build was left): low
- Seed 9000, 1,500 searches (port.py makes the models, highs_all.py asks HiGHS, exactmip.py answers over the rationals; triage.txt, feasible.txt).
  With cuts on, five models (105, 153, 506, 1149, 1198) are "optimal" at 5e14 to 9e16 where the search without cuts and HiGHS say infeasible;
  exactly, 105 and 1149 have an optimum elsewhere (2.7e15, 3.6e17), 153 and 506 have no point, 1198 is not settled (limit of 4,000 nodes).
  Of the 173 models called infeasible none was found to have an exact point within 1e12; nine have one whose largest number is 5e15 to 3e25
  (doubles of that size tell no whole numbers apart). Nine of the 173 are not settled: limit of 1,500 nodes.
- 800: the search answers 20.88 with and without cuts, the exact optimum and HiGHS 99,816.9 (entries of 1e-9 beside 1e10; a point that the rule
  for incumbents admits by its tolerance is my guess, not looked into).

### For the session
- The lane's .build is the one of the PROOF run (sources of S/base, two ZZ files): build before any `--skip-build`.
- Build 5 and the proof build had the diagnostic ZZCutsFamily.swift in the test target; the kit's files use no name of it (checked by grep),
  but the tree without it has not been built.
- prove-kit.sh: putting the sources back does not build with CutTests+JointPayParts.swift. A folder with the fix taken out, NOT COMPILED:
  MUTANTS=(fix-out); MUTANT_FILES[fix-out]=S/authors/mutants/fix-out (Cut.swift of S/base; GomoryCuts.swift of the kit with line 1926 `return first`)
  MUTANT_NAMES[fix-out]: the 11 names under "RED" of the proof run (logs/proof-base-sources.log), each with "()".
- Two lines of the step are held by the proof in Lean and by no test: the sign test of step 6 and the measured residual of step 3.
- Specification, a sentence each. §6.5 step 4, for "The cut is rejected where the pays, one column and one row side at a time, find no side":
  "Where they find none, the free columns with rounding, and every free column that shares a row with them (at most 16), are paid once together:
  one multiplier for each of their rows, known to within a margin that is proved to hold the exact ones; every free column is then exact,
  every other column and the constant are charged for the margins (`verification/lean/GomoryJointPay.lean`, J1 to J10). The cut is rejected where no such
  multipliers are found." §6.7, before "and the cut is rejected when it has more than max(100, n/2) terms": "where that leaves more than
  max(100, n/2) terms, as many raised terms as there are too many are dropped instead, those first whose drop takes least of the violation
  beyond the raise".

# Second round (05:34-05:53 UTC): the two guards of J7 that no test held; kit S/kits/REP-final-2
- Asked by the session: split the step, hand the second half wrong choices, and show `sign` (step 6) and `residual` (step 3) red on the real file.
- **The split** (Cuts/GomoryJointPay.swift): `payFreeColumnsTogether` (line 60) does 1, 2 and 4 and calls `payTogether` (line 116), which does 3, 5, 6
  and 7 for any inverse, base and choice of the columns brought to 0. `signs(ofRows:lp:bounds:)` (169) is the old expression, asked by both. No
  expression changed; 3 now runs after 4, and neither reads anything of the other. Build 6 (logs/build-6.log): the dumps of seeds 2026 and 777 byte for
  byte those of REP-final (`cmp`; same.py 17,873 and 8,732 cuts), netlib digest ba7f712d8d031829, 0.829-0.830 s in three runs (load 2.6).
  The kit differs from the file of build 6 in comments only.
- What `payTogether` assumes: that `system.entries` are the entries of lp. It reads them from step 1 and does not test them; its doc says so.
- **Five tests** (CutTests+JointPayParts.swift 200-316). One expectation of the first draft was wrong and the code right: an inverse off by 1e-3 is
  not wrong enough by itself. J7 holds for it, and the margins grow. At ordinary size it is accepted; beside an entry of 7e5 it is refused where
  the error falls on the diagonal of the residual and accepted beside it. The tests hold all three.
- **One build of the real file with a temporary switch** (authors/scratch/mutants2.py, switched.sh; in no kit; logs/real-mutant-*.log), 16 tests of the parts:
  unchanged green; all twelve one-line changes red: sign 2 names, residual 3, margin 5, side 1, zero 4, limit 1, anyside 5, scale 1, closure 1,
  untested 3, transposed 2, least 3.
- **The harm**, computed exactly from the numbers in those logs. `residual`: the inverse of 1024 handed in for the entry 1 is taken, the margin is
  1.001·2^-40 where 2^-30 is needed, and (2^30, 2^30), which the cut before and the row admit, is short of the new cut by 0.99902.
  `sign` alone: `true` in place of `false`, but NO point is cut off. addSide asks the sign again and charges the side that is not there, the
  constant's error is infinite, and weakenedCut answers `.notFinite`. With the finite side taken in addSide as well (`sign+side`) the
  point (2^30, 0) is short by 1 for the base 0 and by 2^30 + 1 for the base -1. `side-only` (addSide alone changed) turns nothing red and harms
  nothing while step 6 stands.
- **The folders** authors/mutants/sign, residual, fix-out: each built and asked (logs/build-folder-*.log, folder-*.log): 2, 3 and 11 names red;
  authors/mutants/prove-names.zsh has them for prove-kit.sh.
- **The final tree**, no ZZ file: logs/build-final2.log; 28 tests green (logs/mine-final2.log). Filter in its own hold (logs/cut-filter-final2.log): 925 tests,
  136 s (load 3.0 -> 5.9), the 146 red names of REP-final, none gone, none new. The lane's .build is this tree's.
- lean/GomoryJointPay.lean names no Swift step and no function of the split: unchanged (sha 8afbea46...).
- Builds of this round: 6 (split with the diagnostic, switched, three folders, final).
