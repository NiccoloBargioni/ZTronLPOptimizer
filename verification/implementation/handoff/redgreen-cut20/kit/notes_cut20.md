Written on 2026-12-18. Proof: `verification/lean/MIRRounding.lean` (41 claims in sections R, M,
D, K, U, T, written before the code by an Opus 5.5 · high sub-agent, compiled clean with the
4.36.0 binary, committed as a509d620), after an exact model in fractions
(`handoff/redgreen-cut20/model/`). Logs, the mutant table and the kit of the run:
`handoff/redgreen-cut20/` (its `README.md` first). Reports: `handoff/review-cut20.1/` to
`review-cut20.5/` (one Opus 5.5 · high review a step), `handoff/review-cut20/` (what became of
their findings, `SETTLED-steps.md`; the closing review of the group, Fable 5.2 · xhigh,
`report.md`, and what became of its findings, `SETTLED.md`). Nothing of the group is called
from the search. No line of code was changed after step 6: the reviews found no critical or
high defect, and what they found is settled by tests and corrected sentences or open.

**What CUT-21 and CUT-22 are handed**

- **The chain**, all in `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`:
  `MIRCuts.mirCut(base:x:lp:vubs:integer:) -> Cut?` is the whole of it for one base inequality:
  `substituteContinuous` → `substituteIntegers` (CUT-19) → `relaxed` → `point(of:x:lp:)` →
  `complementationPass` (which calls `bestRounding`, `divisors`, `mirRow`, `complemented`) →
  `cut(of:lp:)`. `nil` means "no cut of this base at this point", never an error. For an
  aggregated row (CUT-21) build a `MIRBase` of it and call `mirCut`: nothing in the chain asks
  that the base be a row of the problem. The variable upper bounds are found once a problem
  (`MIRCuts.variableUpperBounds(of:)`) and passed in.
- **The cut comes back uncleaned**: family `.mir`, `efficacy` 0, columns ascending, one
  coefficient a column, no zero coefficient, stored as `−a·x ≥ −rhs` (`Cut(…atMost:)`).
  `Cut.clean` is the caller's (CUT-22), and it relaxes a `.mir` cut by 1e-9 as it does a Gomory
  cut (step 6 made its part 3 a switch over the families: a new family has to say which way
  it goes). `CutPool.precedes` ranks `.mir` after the cover cuts.
- **Every stored number is on the side that keeps the cut implied by its base** (the house rule
  since CUT-05.12; `D5_stored_cut_implied`, `K1`, `U4_stored`): in `mirRow` each coefficient is
  not above the formula's and each weight not below it, with ⌊β⌋ exact; a turned row's side
  and the cut's side are held to second order and stored not below the exact ones; a binary
  reached by several terms has its sum stored not above the exact one. So the cut is valid at
  every exact point of the problem, in doubles, without a relaxation of its own. What that
  gives away is a unit in the last place of the number stored.
- **The cut is for exact points** (open, item 50 (a)). At a point admitted with a tolerance E
  on a bound of a continuous column, or on the row of a variable upper bound, and missing the
  base by τ, the cut can be missed by up to (τ + Σ|c′|·E)/(δ·(1 − f)), the sum over the
  continuous terms, dropped or kept: 2e-6 for 1e-9 on `z − 1000x ≤ 0.5`, and 1 on
  `z + 1e9·x ≤ 0.5`. The Gomory cuts stand the same way; the cover cuts alone keep a margin
  for the points the test oracle admits. CUT-21.6's validity test by enumeration uses
  `worstCutViolation`, whose LPs are solved to the solver's tolerances: it measures, it does
  not prove (the two such tests here pass with 8.9e-16 and 0 as their largest violation).
- **The window is read on the double** (open, item 50 (b)): 0.05 ≤ f ≤ 0.95 on the computed
  fraction, so decimal sides at the ends are mostly refused (74 of 100).
- **"Strictly between its bounds" has no tolerance** (open, item 50 (c)), in the divisor list
  and in the pass: a column 1e-12 off its bound counts. At a point from the interior-point
  engine every integer column would count.
- **The pass costs the square of the number of integer terms** (open, item 50 (g)): one search
  of the divisors (a sort and up to nine roundings) for each term strictly between its bounds.
  100 terms 0.11 s, 400 terms 1.4 s, 800 terms 7 s in a debug build. CUT-22's budget of rows
  and CUT-21's aggregation (rows only get longer) have to reckon with it, or the pass be capped.
- **A row whose roundings are not violated counts as efficacy 0** in the pass (open, item 50
  (e)): one change can give it its first violated rounding, two changes in a row cannot.
- **A term is turned only where its `upper` is below 2⁵³** (`exactRangeLimit`); a term without
  an upper bound is never turned.
- **A cut can be refused on the way back**: a column reached by several terms (the binary of a
  variable upper bound that is an integer term too, or of two bounds) whose lower bound is
  below 0 gives `nil` (the sum is stored downward, which is the weak side only on a column
  that is at least 0); a cut without a term gives `nil`.
- **The bounds are read from `lp` again on the way back** (`⌊xl⌋`, `⌈xu⌉` for an integer term,
  `xl`, `xu` for a slack term), as CUT-19 left it: `cut(of:lp:)` must be given the problem the
  substitution read. A cut made from the bounds of a node holds in that node only.
- **`MIRPoint`** (`integer`, `slack`) is the point in the substituted space; `point(of:x:lp:)`
  reads it for a `RelaxedRow`, turned terms included (a turned term is `U − x` or `x − L`
  again, the range being exact below 2⁵³); the pass returns the point it ended on.
- **Constants** (all in `Sources/ZTronLPBranchAndBound/Constants.swift`, which the group's
  *Files* line did not name; amended): `mirMinFraction` 0.05, `mirMaxFraction` 0.95,
  `mirMaxDivisors` 6, `mirDivisorTolerance` 1e-9, `mirHalvings` [2, 4, 8],
  `mirComplementationGain` 1e-9.
- **`Cuts.mir`** is `false` by default and in `.none`; `Cuts.init` has the parameter after
  `knapsackCover`. `Cuts.anyFamilyOn` counts it, though no separator reads it before CUT-22:
  with `mir` alone the search enters the cut loop, which ends without a round
  (`mirAloneEntersTheLoopAndFindsNothing`).
- **Tests to build on**: `MIRCutTests.relaxedRow(_:uppers:weights:rhs:)`,
  `roundingCase(_:)` (random rows with a point), `fixedChargeModel()`, and the two oracle
  tests: `mirCutsHoldAtEveryPointOfSmallMixedModels` (the models of CUT-19.1, which have no
  variable upper bound) and `mirCutsHoldAtEveryPointOfModelsWithVariableBounds` (the models
  of `variableBoundModel(_:)`, in `MIRCutTests+ReviewGaps.swift`). CUT-21.6 and CUT-22 should
  enumerate on both kinds.
- **`mirCut` takes no `WorkGate`**: a stop cannot end a call, and a call on a long row is not
  short (the pass, above). The separator of CUT-22 calls it for each side of each row and each
  state of the aggregation; it has to look at its gate between the calls at least.

**What is open** (each with a test that fails on purpose in `MIRCutReviewFindingTests`, the
sections "Review of CUT-20.x"; none critical or high; all in §13.17 item 50, told to the owner
once; by the owner's word of 2026-12-13 open findings wait for the sweep)

| Finding | Grade | Test |
|---|---|---|
| 20.1 (1): a point admitted with a tolerance on a bound is cut off by many times that tolerance | medium | `aPointAdmittedWithAToleranceIsNotCutOffByMoreThanThat` |
| 20.2 (3): decimal sides at the window's ends are refused by how they are stored | low | `aDecimalSideAtTheWindowsEndIsRounded` |
| 20.3 (3): a value that is noise at a bound gives a divisor | low | `aValueThatIsNoiseAtABoundGivesNoDivisor` |
| 20.4 (1): a tie of decimals is decided by the last bit, and the tie rule chooses the divisor that is divided | medium | `divisorsThatGiveOneRowAreATie` |
| 20.4 (2): a row that needs two terms turned gets no cut | medium | `aRowThatNeedsTwoTermsTurnedGetsItsCut` |
| 20.4 (5): a coefficient above 1.34e154 has no efficacy | low | `aRowWithAHugeCoefficientHasAnEfficacy` |
| 20.5 (1): the pass costs the square of the number of terms, with no cap | medium | `thePassIsNotQuadraticInTheTerms` |

**State at the end**: `MIRCutTests` 109 of 109 in a debug and in a release build;
`MIRCutReviewFindingTests` 19 tests failing on purpose (12 of CUT-19, 7 of CUT-20; 18 in a
release build, where one of CUT-19 is not compiled); `CutTests` and `CutOptionsTests` 432 of
432 after step 6; the build with warnings as errors
clean in a scratch copy; `Scripts/lint.sh` names no file of the group; reviews owed: none.
Only `verification/lean/MIRRounding.lean` is committed (a509d620).

**Costs of the agents**: the Lean file 124,801 tokens, 6.2 minutes (Opus 5.5 · high); two
reads of HiGHS's source 38,980 and 37,491 tokens; the five step reviews 553,912 tokens, 25.1
minutes together (Opus 5.5 · high); the closing review 304,870 tokens, 17.6 minutes
(Fable 5.2 · xhigh). The six steps took 833 s on the journal's clock.
