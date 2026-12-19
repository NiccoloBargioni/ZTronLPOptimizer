# Fix cycle 1 of two findings in the knapsack cover cuts: a critical one and a high one

You repair two findings in a Swift package (a linear and mixed-integer solver; Swift 6, Swift
Testing). Work only in the scratch copy `/private/tmp/claude-501/s/496794050816/scratchpad/pkgfix2`
(the repository's state; build it first: `swift build --build-tests`). Do not read or write
anything in `/Users/admin/Documents/ZTronLPOptimizer`. No downloads, no other agents, no commits.
Aim at 30 minutes; hand back at 45 whatever the state, saying what is done and what is not.

The code is `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` (read all of it: 490
lines): `knapsackRow` (a side of a problem row as `Σ w_j·x̂_j ≤ capacity` over binaries),
`greedyCover`, `minimalCover`, `extended`, `coverCut`, `coverCuts` (the round: every row, both
sides). Its tests: `Tests/ZTronLPBranchAndBoundTests/CutTests+Knapsack.swift`,
`CutTests+Cover.swift`, and the sections on CUT-08 and CUT-09 at the end of
`CutTests+ReviewGaps.swift`. `coverCuts` is not yet called by the search.

## Finding 1 (critical): a cover cut removes a point the solver admits

"The weights exceed the capacity" is decided exactly, on the stored doubles. A point is not
admitted exactly: the search admits a point by `IncumbentRule.admits`
(`Sources/ZTronLPBranchAndBound/IncumbentRule.swift`: each row within
`feasibility·unit + roundoff·Σ|a·x|`, `unit = min(1, largest |a| of the row)`, columns within
`feasibility + roundoff·|bound|`, integer columns exactly integral), and the oracle the tests
of the cuts are checked against admits it by `IntegerEnumeration.feasiblePoints`
(`Sources/ZTronLPTestSupport/Enumeration.swift`, `isFeasible`: each row within
`1e-9·max(1, Σ|a·x|, |bound|)`, columns within 1e-9). The default `feasibility` of a run is
`Tolerances().primalFeasibility`, 1e-7.

`0.8x + 1.1y ≤ 1.9` over binaries: the doubles nearest 0.8 and 1.1 sum to one unit in the
last place above the double nearest 1.9, so {x, y} is certified a cover and `x + y ≤ 1` comes
out; (1, 1) is admitted by both rules and is a point of the row on paper. The cut is violated
there by 1: no tolerance on the cut helps. Two reviewers found it independently (92 of 83,574
covers on random rows with one or two decimals; an instance where the cut removes the only
point the oracle lists).

The red test, which your repair must turn green (do not change what it expects; you may add
an argument to its calls of `coverCuts` if the signature changes):
`CutReviewFindingTests/noCoverCutRemovesAPointThatIsAdmitted` in
`Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift` (26 issues today: three
instances by hand and 22 of 4,000 rows of tenths).

### The mathematics is proved; build on it and on nothing else

`verification/lean/KnapsackTolerance.lean` (in the copy; compiled clean; read its header and
the statements T1e, T8, T9). In words:

- Both rules, with the rounding of the computed activity, give one inequality at an admitted
  point: `act − ρ·mag ≤ b + α` (act = Σ a·x, mag = Σ |a·x|, exact; b the side tested), with
  one pair that covers both rules (`T1e_search`, `T1e_oracle`, `T8_search`, `T8_oracle`):
  `ρ = γ + max(r, f₀)·(1 + γ)`, `α = max(f·unit, f₀·max(1, |b|)) + 2·η`,
  where f is the search's feasibility tolerance, r its roundoff (`IncumbentRule.roundoff`),
  f₀ the oracle's 1e-9, and γ, η the facts about doubles: the computed activity of a row of n
  entries is within `γ·mag + η` of the exact one and the computed magnitude at most
  `(1 + γ)·(mag + η)`, with `γ = n·2⁻⁵²` (which is at least `n·u / (1 − n·u)`, u = 2⁻⁵³, the
  bound of a sum of n products taken in order, for n ≤ 2⁵²) and `η = n·2⁻¹⁰⁷⁴` (products that
  underflow). The hypotheses `r·(1 + γ) ≤ 1`, `f₀·(1 + γ) ≤ 1`, `0 ≤ ρ ≤ ρ′ < 1` hold for
  every row a machine can store; check them in code where it costs nothing and answer `nil`
  where one fails.
- A column that is substituted (not a binary of the row) is taken at its **tolerant** bound
  β: below the lower bound (above the upper one) by at least `max(f + r·|bound|, f₀)`
  (`T2c_sub_pos`, `T2d_sub_neg`; the header says why the larger of the two).
- The admitted knapsack row (`T3_admitted_row`):
  `(1 − ρ)·Σ w_j·x̂_j ≤ capAdm = b + α + (1 + ρ)·Σ_{complemented} w_j − Σ_{substituted} (a_j·β_j − ρ·|a_j|·|β_j|)`.
- The capacity to store (`T9a_row_holds`, `T9_cover_with_K`): any `K` with
  `capAdm ≤ (1 − ρ′)·K`, `ρ ≤ ρ′ < 1`. With it `Σ w_j·x̂_j ≤ K` at every admitted point, and
  a cover decided as today (`s > K`, s a downward sum of the cover's weights) has a valid cut
  at every admitted point, with its extension. So **the cover functions do not change**: they
  are handed a knapsack row whose capacity is K. Every operation that makes K rounds upward
  (`Tableau.sumUpward`, `KnapsackCoverCuts.productUpward`, a quotient rounded upward; ρ′ at
  least ρ, so `1 − ρ′` rounded downward): the capacity must not be below the exact K, as
  today (`U5_up_chain` of `UpwardRounding.lean`).
- The lower side is the upper side of the negated row, with the same magnitude and `|b|`
  (`T5_lower_side`).
- What it costs (`T7_when_lost`, `T7_whole_data`): a cover is certified only when its excess
  over the capacity beats about `ρ·(the weights) + α`; on whole data that is a cover by one
  unit lost from weights of about 1e9 up. `T9c_examples`: `0.8x + 1.1y ≤ 1.9` has no cover;
  `3x + 4y + 5z ≤ 8` keeps {y, z}.

If your repair needs a claim these theorems do not cover, stop and report it instead of
building on it.

### What the repair must guarantee (the requirement; the mechanics are yours)

1. No cut of `coverCuts` is violated at a point that `IncumbentRule.admits` admits with the
   `feasibility` the round was given, or that `IntegerEnumeration.feasiblePoints` lists.
2. `coverCuts` is told the feasibility tolerance of the run: a parameter without a default
   (a default would let a run with a larger tolerance get cuts that remove its points). The
   oracle's 1e-9 is a constant of the package: enter it in
   `Sources/ZTronLPBranchAndBound/Constants.swift` as its neighbours are entered (read the
   head of that file and the entry `coverMinViolation`; `bash Scripts/lint.sh` checks
   literals), and add a test that it equals `IntegerEnumeration.feasibilityTolerance`.
3. `knapsackRow(row:upperSide:lp:bounds:integer:)` keeps answering as today (the row on the
   stored numbers: its 26 tests and the theorems K1 to K8 are about it). The admitted row is
   another face of the same code (a parameter, or a second function over one private core,
   as you find cleanest); `coverCuts` uses the admitted one.
4. The margin is the measured tolerance of the two rules and nothing more: no round number
   added "to be safe". A defense that refuses a healthy case is a defect here; say in the
   doc what the margin costs (T7).
5. Every cut that the tests of today expect on whole data is still returned, bit for bit.
6. The doc comments say what is true after the repair: the "Validity" paragraphs of
   `coverCuts` and of `KnapsackRow`/`knapsackRow` name the admitted points and cite the
   theorems; the hypotheses about doubles (γ, η) are named as what they are: facts about
   doubles that the Lean file takes as hypotheses.

## Finding 2 (high): the extension pushes a cut past the limit on terms, and the whole cut is lost

§6.6 step 2 extends a cover by every item at least as heavy as its heaviest; `Cut.clean`
(§6.7) rejects a cut of more than `max(Cut.supportFloor, lp.n / 2)` terms. A short cover in a
row of many heavy items then gives no cut, silently, where the cut of the cover alone would
be kept (15 of 90 optima of wide knapsacks, measured).

The red test: `CutReviewFindingTests/aCoverWhoseExtensionPassesTheTermLimitKeepsACut` (2
issues today).

The repair, decided: in `coverCuts`, where the cover with its extension has more terms than
the limit, the cut of the cover alone is offered instead (`V1_cover` of
`verification/lean/KnapsackCover.lean`; `V2_extension` with no item added); where the cover
alone is over the limit there is no cut, as §6.7 asks. Look at the limit before the cut is
built, from the sizes of the cover and the extension (two items on one column make one term:
decide the count so that no cut `clean` would keep is lost, and say how). An extension cut
short to the limit is another repair, not chosen here: do not build it.

## Rules

- A red test first for anything you find on the way; do not repair other findings of the
  suite `CutReviewFindingTests` (they are open on purpose and stay red), except where your
  change makes one of their sentences true as a side effect: then say which.
- New tests go in `Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift` or
  `CutTests+Knapsack.swift` (extensions of `CutTests`): the admitted capacity on examples
  worked by hand (the upper side, the lower side, a complemented item, a substituted column
  with a lower and with an upper bound, a row of many entries), the two examples of T9c, a
  point admitted by the search and not by the oracle and one the other way round (neither is
  removed), a run with a larger `feasibility` (the margin follows it), and the fallback of
  finding 2 with the limit exactly reached and passed by one. Existing tests of `coverCuts`
  get the new argument and nothing else changes in them; if one of them must change what it
  expects, stop and report it.
- Swift 6 strict: `swift build --build-tests -Xswiftc -warnings-as-errors` must be clean.
  `bash Scripts/lint.sh` must show only its two known lines about
  `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift`.
- Style of the code base: doc comments in plain declarative sentences; no force unwraps;
  what is handed in is data (a `nil`, not a trap, except documented preconditions on the
  shape of the arguments).

## What to deliver

In `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09-fix1/`:
- `files/` with every file you changed, at its path relative to the package root;
- `red.log`: the two red tests before your change (run
  `swift test --filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests' --no-parallel`);
- `green.log`: `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'` after (282 tests
  today, all passing, plus yours);
- `findings.log`: the findings suite after (85 tests and 148 issues today; say which tests
  and how many issues changed, each by name);
- `build.log` (the strict build), `lint.log`, `change.diff` (against the copy as you got it).

Then report: what you built (the formula as coded, operation by operation, with the theorem
each step rests on), every choice you made that this brief left open, the numbers of the logs,
what you could not do, anything you found that is wrong in this brief or in the Lean file, and
any finding of your own with its test.
