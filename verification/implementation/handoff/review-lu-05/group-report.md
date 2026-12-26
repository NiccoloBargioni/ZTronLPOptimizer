# Group LU-05 (`SparseLU`: the initializer from a basis, `ftran`, `btran`): review of the whole group

Reviewer: `claude-fable-5-2`, 2026-12-22. Read-only on the owner's checkout: everything was read
and built in the frozen copy `group/tree`. "Ran" means run by me in that copy or in the
standalone release harness `group/scratch/harness` (the tree's own source text of
`SparseLU.swift`, `Constants.swift`, `DenseLU`, `DenseLUBasis`, compiled `-O`; the harness
checks first that its rule-variant copy with the default rule equals `SparseLU` bit for bit on
200 bases: 0 differ). "Read" means read only.

## Findings

**No new finding.** Nothing in the group does what the grades call high or medium beyond what
the step reviews and the LU-04 reviews already hold as failing tests: no solve that does not
solve, no wrong index space, no trap, no cost off the factors' nonzeros, no false doc sentence
that a step review did not already name, no change of LU-01 to LU-04. So the test file has no
suite `ReviewLU05GroupFindingTests`.

What is known and is only measured again here (not reported again, no new test):

- The false "singular" (step 1, high; G2; LU-04 group, finding 1) and the absolute drop
  tolerance (G1; LU-04 step 4, medium): one picture, one recommendation, in point 3.
- The absolute drop tolerance in the accuracy of the pair: point 1 (5.4e-9 against 1.2e-12 on
  one basis of order 2,000).

## The seven points

### 1. The two solves as a pair, against the matrix itself (ran)

Bases: my own LP-like family (`harness/Gen.swift`, pasted into the test file): a hidden column
chain (45% of the positions, 60% of it logicals, the rest singleton and short columns), a row
chain (25%), a sparse nucleus (30%), a few long rows and columns; every structural entry a core
value of order 1 times 10^(ρ_row + γ_column), so the magnitudes spread over `decades` decades
as in an LP nobody scaled; rows, positions and column numbers shuffled apart. 230 bases per
spread: order 30, 60, 120, 250, 500, 1,000, 2,000 (60, 60, 40, 30, 20, 12, 8 seeds), two dense
right-hand sides and two unit vectors each. B is built by my code from the same numbers;
residuals in twice the working precision (Dot2).

| spread | thrown (sparse / dense) | pivots with row ≠ position | worst componentwise backward error, dense rhs: `ftran` / `btran` | `DenseLUBasis` on the same |
|---|---|---|---|---|
| 4 decades | 0 / 0 | 55,458 of 55,700 (99.6%) | 1.30e-11 (m = 2,000) / 2.59e-12 (m = 1,000) | 1.18e-7 / 4.60e-8 |
| 8 decades | 1 / 1 (not the same basis) | 55,208 of 55,450 | 5.43e-9 (m = 2,000) / 1.35e-10 | 7.26e-8 / 3.60e-6 |

Worst per order at 4 decades, `ftran` / `btran`: 3.4e-15 / 4.1e-14 (30), 2.5e-14 / 4.1e-14
(60), 3.4e-13 / 5.1e-14 (120), 1.7e-12 / 1.2e-13 (250), 5.1e-13 / 1.2e-12 (500), 5.2e-12 for
`btran` at 1,000, 1.3e-11 / 1.5e-12 (2,000). Against m·ε: m·ε is 4.4e-13 at 2,000, so the
largest is about 30 m·ε at 4 decades and about 12,000 m·ε at 8.

Where the excess comes from (ran, `harness diag`): the absolute drop tolerance of the
elimination, LU-04 step 4's finding. The basis with 5.43e-9 gives 1.20e-12 on factors made with
no drop (`btran`: 9.5e-11 against 2.2e-12); the one with 1.30e-11 gives 2.6e-13. At order 250
(one basis looked at) no entry is dropped and the two agree (1.1e-14). The solves themselves add nothing: see the
scaling below.

Unit vectors are judged by the largest residual over the largest |b|, not componentwise: a
component of x that is zero in exact arithmetic comes back as a rounding residue (1e-17), and
its row, whose b is 0, then has a componentwise error of exactly 1. That happens once for the
sparse `ftran` (m = 1,000, also with no drop) and always for the dense path. Not a defect.

**Scaling by powers of two** (ran, `harness scale`; 200 bases of order 20 to 180 at 4 decades,
R·B·C with R, C random powers of two):

| scaled by | thrown after scaling | same pivot order | results bit-exact | with both tolerances off: same order / exact |
|---|---|---|---|---|
| columns 2^±3 | 0 | 36 | 49 | 35 / 50 |
| columns 2^±10 | 1 | 15 | 23 | 15 / 25 |
| columns 2^±20 | 182 | 6 | 6 | 14 / 19 |
| rows 2^±3 | 0 | 12 | 13 | 12 / 16 |
| rows 2^±10 | 3 | 7 | 7 | 7 / 8 |
| rows 2^±20 | 184 | 1 | 1 | 2 / 4 |
| both 2^±3 | 0 | 7 | 8 | 7 / 10 |
| both 2^±10 | 138 | 0 | 0 | 0 / 0 |

Reading: **whenever the pivot order is kept, the scaled results are exact** (84 of 84), and
the solves on factors scaled by hand are exact always (the green test
`scaledFactorsGiveExactlyScaledSolves`): neither solve holds an absolute number. The pivot
order is rarely kept, and that is not the tolerances: with both switched off it is kept as
rarely (35 against 36, 15 against 15). It moves because §5.2 breaks a tie of Markowitz counts
by the larger magnitude, and under row scaling because the threshold test is relative to the
column. Where the results are not exact they differ by at most 1e-10 componentwise and each is
as accurate as before (backward error after scaling at most 8e-12). What the tolerances do add
is the throws (182 and 184 of 200 at 2^±20): step 1's finding, measured in point 3.

### 2. Against `DenseLUBasis`, as LU-08 will switch (ran, `harness p1` and `harness conv`)

Agreement: over 920 solves at 4 decades, max|x_s − x_d| / max|x_s| is at most 0.011 · κ̂·ε
(κ̂ the dense path's own estimate; 7e-5 of it at 8 decades). In the test
(`sparseAndDenseAgreeToTheConditioningsAllowance`) the bound is κ₁·ε with κ₁ = ‖B‖₁·‖B⁻¹‖₁
computed (B⁻¹ from `ftran` of the unit vectors): largest 0.002 of the allowance on 12 bases.
On these unscaled bases the sparse path is the more accurate of the two by 1 to 4 orders
componentwise (table of point 1): Markowitz with the 0.1 threshold against dense partial
pivoting.

Conventions (the rows LU-07.1, LU-07.3 and LU-06.2 name the optional, the fill ratio and the
lists; step 5's review already listed the NaN, the sign of a zero, the state before `refactor`
and the replaced buffer, for `btran`):

| | `SparseLU` | `DenseLUBasis` |
|---|---|---|
| order of the result | `ftran`: b by row in, x by position out; `btran`: c by position in, w by row out | the same |
| in place | `inout`; the caller's buffer is replaced by a new vector of m at every call (`swap`) | `inout`, written in place |
| sign of a zero | arithmetic's: the all-logical basis turns it (+0 → −0), a mixed basis gives either | a zero vector comes back as it went in; (1, +0, −0) on the all-logical basis gives (−1, −0, −0) against (−1, +0, −0) |
| a NaN or ∞ in the right-hand side | no trap; stays in the entries the stored factors tie to it ((1, 2, NaN) on a mixed 3 × 3: (0.5, NaN, 0.5)) | no trap; the whole vector is NaN, also for one ∞ |
| a NaN in B | throws `.singular([], [])` | factors, and every solve returns NaN, silently |
| an ∞ in B; 1e308·[[1, 1], [1, −1]] | throws `.singular([], [])` | throws `.singular` with both positions |
| before a factorization exists | there is no such state; `SparseLU(m:)` returns zeros from both solves | `ftran` and `btran` return at once, the vector untouched, whatever its length; `needsRefactor` is false |
| wrong length | precondition (trap) | precondition after `refactor`, nothing before |
| `basic.count ≠ m` | precondition, the same words | precondition |
| what is singular | a pivot below 1e-11 · (largest entry of B), or lost to the 1e-14 drop | a pivot below 1e-11 · (largest |U_kk|), or exactly 0 |
| what the error carries | `.singular(positions: [], rows: [])` | the deficient positions and the rows to cover; `SimplexEngine.refactorize` (line 588) repairs with them up to 4 times, and goes to the all-logical basis on empty lists |
| updates | none (LU-07 adds the eta file) | product form |
| a unit-vector solve | the cost of a dense one: O(L + U + m) | about 4 times cheaper than its dense one (3.7 to 8.7; the trailing block only), still 80 to 170 times the sparse solve at m = 5,000 |

Pinned by `whereTheConventionsOfTheTwoFactorizationsPart` and
`aBasisThatIsNotFiniteIsThrownAsSingular`; the dense side of the zero and NaN rows is observed,
not pinned (it is Accelerate's).

### 3. The false "singular": one picture, one recommendation (ran, `harness p3`)

200 healthy cores (order 10, 20, 40, 80, 120, 40 seeds each; entries of order 1; each
nonsingular exactly, by the rank over the field of 2^61 − 1 elements on the doubles themselves;
condition estimates: median 1.4e3, 90% below 3.1e4, worst 3.3e5), scaled by 10^k with k
uniform in [−s, s] per column, per row, or both (then s/2 on each side). Every scaled basis is
still nonsingular by the same exact test.

Thrown of 200, **columns scaled** (what the brief asks):

| s | sparse only | dense only | both | neither |
|---|---|---|---|---|
| 0 | 0 | 0 | 0 | 200 |
| 2 | 0 | 0 | 0 | 200 |
| 4 | 0 | 0 | 0 | 200 |
| 6 | 5 | 0 | 132 | 63 |
| 8 | 0 | 0 | 187 | 13 |

Rows scaled: s = 4: 0 / 12 / 0; s = 6: 17 / 14 / 124; s = 8: 2 / 2 / 188. Both scaled: s = 6:
25 / 4 / 11; s = 8: 38 / 2 / 125. Nothing at s ≤ 2 in any table. Over the six tables (the
three above and the same three with the nearest powers of two, 6,000 scaled bases): the sparse
path throws 1,719, the dense path 1,605; **181 by the sparse path only**, 67 by the dense path
only, 1,538 by both.

So the sparse rule is not an outlier against the dense one: both refuse most healthy bases
once the scales spread over 10^±6, and the engine lives with the dense one because it factors
the scaled problem (`Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift:15-19` says so in
words). What the sparse path adds is the 181, which are step 1's finding.

Which rule would have accepted them, and still refuse what is singular. Each rule ran inside
the sparse elimination (`harness/variant.py`) on the 6,000 healthy bases, on 3,000 that are
singular exactly (a column named twice, twice another, the sum of two others, an empty row, two
repeats; scaled by powers of two, rank checked) and on 3,000 that are nearly singular (a column
that is another with one entry times 1 + 1e-13, scaled):

| rule for the floor of a pivot | healthy thrown (of 6,000) | of the 181 accepted | singular accepted | nearly singular refused | worst backward error of what it accepts |
|---|---|---|---|---|---|
| as built: 1e-11 · largest entry of B | 1,719 | 0 | 0 | 3,000 | 5.5e-13 |
| `DenseLUBasis` itself | 1,605 | 181 | 0 | 3,000 | 1.85e-6 (74 above 1e-9) |
| the dense rule inside the sparse elimination (1e-11 · largest pivot taken) | 1,676 | 39 | 0 | 3,000 | 5.5e-13 |
| 1e-11 · largest of the pivot's position in B (the LU-04 group's proposal) | 372 (all with rows scaled) | 177 | 0 | 3,000 | 5.6e-12 |
| 1e-11 · largest of the pivot's row in B | 329 (all with columns scaled) | 178 | 0 | 2,993 | 5.8e-12 |
| **1e-11 · min(largest of its row in B, largest of its position in B)** | **0** | **181** | **0** | 2,991 | 5.8e-12 |
| the same with the LU-04 group's relative drop (below 1e-14 · min(1, what the entry was)) | 0 | 181 | 0 | 2,993 | 5.8e-12 |
| HiGHS's: no test on a singleton, 1e-10 absolute on a nucleus pivot, 1e-14 absolute drop | 0 | 181 | 0 | 2,962 | 5.8e-12 |

HiGHS as read (`highs/util`): `kDefaultPivotThreshold = 0.1` (`HFactorConst.h:26`),
`kDefaultPivotTolerance = 1e-10`, "min absolute pivot" (`HFactorConst.h:33`),
`kHighsTiny = 1e-14` (`lp_data/HConst.h:28`). The singleton pivots of `buildSimple` are taken
with no test at all (`HFactor.cpp:728`, `1 / b_value[pivot_k]`); a kernel candidate needs
`fabs(value) >= mc_min_pivot[j]` (the threshold times the column's largest, `HFactor.cpp:1079`
and `1117`); the chosen kernel pivot is refused when `fabs(pivot_multiplier) < pivot_tolerance`
(`HFactor.cpp:1175`, "Defer singular pivot"); an updated entry below `kHighsTiny` is zeroed
(`HFactor.cpp:1267`). HiGHS factors its own scaled LP, so its absolute 1e-10 is a number for
entries of order 1: on the nearly singular set it lets 38 of 3,000 through where the
recommendation lets 9.

The standing examples (ran; + accepted, − thrown):

| | as built | dense | position floor | row floor | **min floor** | min floor + relative drop | HiGHS's |
|---|---|---|---|---|---|---|---|
| G1: 1e-15·[[2, 1], [1, 2]] | − | + | − | − | − | + | − |
| G2: diag(1e12, −1) | − | − | + | + | + | + | + |
| step 1: [[−1, 1e12], [0, 1]] | − | + | − | − | + | + | + |
| LU-04 group: [[1, 2e6], [2e-6, 1]] | − | + | + | + | + | + | + |
| [[1, 1e12], [1, 1]] | − | − | + | + | + | + | + |
| [[1e-8, 1], [1e-16, 2e-8]] (healthy after scaling) | − | + | − | − | − | + | − |
| diag(1, 1e-13) | − | − | + | + | + | + | + |
| singular [[1, 1], [1, 1]] | − | − | − | − | − | − | − |
| nearly singular [[1, 1], [1, 1 + 1e-13]] | − | − | − | − | − | − | − |
| the 6 × 6 of `aNearlySingularBasisIsTreatedAsSingularByDenseLU` | − | − | − | − | − | − | − |

**The recommendation (not built):** the floor of a pivot candidate a_ip becomes
`singularityTolerance · min(largest |entry| of row i in B, largest |entry| of position p in B)`
in the three places that ask (`runSingletons`, the search with its usable positions,
`eliminate`'s guard), with 1e-11 unchanged. It is the only single floor of those asked for that
throws none of the 6,000, accepts all 181, accepts no singular basis, and passes step 1's
example, G2 and the LU-04 group's example at once; the LU-04 group's proposal alone leaves 372
healthy bases thrown (every one with rows scaled) and still throws step 1's own example.

- Its cost in code: two arrays of m doubles filled while the workspace is built (one pass over
  the nonzeros of B, 16·m bytes), a lookup per candidate; `Workspace.largest` goes.
- Its cost in what it lets through: 9 of 3,000 nearly singular bases (0.3%; as built 0), each
  a basis whose near-dependence hides behind a scale; the engine's residual check (v0.1 §6.3)
  is what stands behind it, as §5.5 says.
- What it does not repair: G1 and the scaled saddle above are refused by the absolute drop
  tolerance, not by the floor. They need the relative drop the LU-04 group proposed (seventh
  row of the table: with both, every healthy example passes and both singular ones are
  thrown). That is LU-04's finding, not a second recommendation.
- Its cost in tests (ran: the whole Numerics target with the rule switched in by an environment
  variable, the callers' tolerance kept, a direct call of a primitive with its own floor left
  as it is): **16 of the 259
  existing tests that are green today turn red, and 2 of the 17 failing ones turn green.** Red: 10
  of `SparseLUTests`, 2 each of `ReviewLU02Tests`, `ReviewLU03Tests` and
  `ReviewLU05Step1Tests`: the tests that state the old floor or carry it in a reference rule
  of their own (`theFloorIsRelativeToTheLargestEntryOfB`,
  `theFloorIsTheToleranceTimesTheLargestOfB`, `theDefaultsAreTheRowsNumbers`,
  `theAuthorsTwoRefusalsAgainstTheDenseFactorization`, `theChoiceIsTheRuleOnMatricesOfMyOwn`,
  `theChoiceOnEveryNucleusOfTheFamilyIsTheOneTheRulesDefine`, `anEntryThatIsNotFiniteIsNeverAPivot`
  and nine more; the names are `scratch/mutants/rule-1.red` less `baseline-red.txt`). Green:
  step 1's `aBasisTheDenseFactorizationSolvesIsNotThrownAsSingular` (the high finding) and
  G2's `theInitializerFactorsALogicalBesideAnEntryOf1e12`. With the relative drop on top
  (`rule-2`): 17 red (one more, `fillBelowTheDropToleranceIsNotAppended`) and 4 green (also
  G1's `theInitializerFactorsAWellConditionedBasisOfSmallEntries` and F2's
  `aWellConditionedMatrixOfSmallEntriesIsFactored`). The LU-04 group's position floor, for
  comparison (`rule-3`): the same 16 red and 1 green (G2's; step 1's test stays red). None of
  my 8 tests changes under any of the three.

Guards for whoever builds it, green now and measured green under the rule:
`noScalingMakesASingularBasisPassAndWhatPassesSolves`.

### 4. Cost (ran, `harness p4`: release, thread CPU time, best of 5; the machine was loaded)

Microseconds per call. "nnz U" counts the U rows as stored, the pivots' own entries among
them. "ns per entry" is the dense `ftran`, less the copy of its vector, over (nnz L + nnz U +
m). The last column is what a unit vector leaves: the mean number of nonzeros in x and in w.

| order | nucleus | nnz B | nnz L | nnz U | `ftran` dense rhs | `ftran` unit | `btran` dense rhs | `btran` unit | ns per entry | nonzeros of x, w for a unit vector | `DenseLUBasis` `ftran` dense / unit | `DenseLUBasis` `btran` dense / unit |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1,000 | 0 | 1,678 | 0 | 1,678 | 3.8 | 3.8 | 4.8 | 4.7 | 1.4 | 3, 8 | 411 / 97 | 451 / 173 |
| 1,000 | 100 | 1,964 | 529 | 1,798 | 4.6 | 4.7 | 5.1 | 5.8 | 1.4 | 63, 18 | 323 / 82 | 341 / 81 |
| 1,000 | 300 | 3,349 | 2,564 | 4,319 | 8.8 | 9.0 | 10.5 | 9.0 | 1.1 | 204, 213 | 492 / 128 | 493 / 151 |
| 2,000 | 100 | 3,651 | 737 | 3,349 | 8.6 | 8.9 | 12.1 | 10.3 | 1.4 | 45, 27 | 2,977 / 771 | 3,496 / 839 |
| 2,000 | 300 | 5,282 | 2,750 | 5,578 | 12.8 | 13.0 | 14.9 | 13.6 | 1.2 | 127, 247 | 2,853 / 749 | 3,259 / 710 |
| 2,000 | 600 | 6,710 | 6,892 | 10,379 | 19.5 | 21.2 | 20.8 | 20.4 | 1.0 | 601, 663 | 2,818 / 640 | 3,906 / 1,035 |
| 5,000 | 100 | 8,637 | 1,096 | 7,851 | 29.7 | 30.1 | 31.5 | 28.0 | 2.1 | 34, 2 | 14,439 / 3,925 | 21,211 / 4,796 |
| 5,000 | 300 | 11,148 | 3,500 | 10,728 | 26.6 | 26.8 | 30.5 | 30.2 | 1.3 | 180, 151 | 17,109 / 4,032 | 22,440 / 4,671 |
| 5,000 | 1,000 | 14,401 | 15,088 | 23,442 | 49.8 | 51.1 | 48.5 | 51.8 | 1.1 | 632, 974 | 25,677 / 5,264 | 37,110 / 4,276 |
| 10,000 | 300 | 21,088 | 5,556 | 19,225 | 53.6 | 68.2 | 73.1 | 68.3 | 1.5 | 185, 2 | not run | not run |
| 10,000 | 1,000 | 24,016 | 17,200 | 33,006 | 113 | 103 | 152 | 107 | 1.9 | 972, 524 | | |
| 20,000 | 0 | 33,390 | 0 | 33,390 | 181 | 200 | 202 | 199 | 3.3 | 3, 5 | | |
| 20,000 | 100 | 33,879 | 3,002 | 31,231 | 201 | 105 | 134 | 120 | 3.6 | 2, 147 | | |
| 20,000 | 300 | 40,639 | 7,383 | 36,115 | 148 | 158 | 130 | 189 | 2.3 | 190, 2 | | |
| 20,000 | 1,000 | 44,024 | 20,927 | 50,330 | 322 | 188 | 243 | 172 | 3.5 | 746, 550 | | |
| 20,000 | 3,000 | 52,901 | 107,082 | 143,104 | 305 | 290 | 265 | 314 | 1.1 | 1,997, 2,481 | | |

- The cost follows the stored entries: 1.0 to 3.6 ns per entry over a range of 100 in the
  entries (2,678 to 270,186). The higher figures are the sparse factors of order 10,000 and
  20,000, where the per-pivot work (two or three small arrays per pivot, each its own heap
  block: 60,000 of them at 20,000) outweighs the entries and misses the cache; the figures at
  20,000 moved by a factor of 2 between runs on the loaded machine. LU-10 (flat arrays) is the
  row for it. No finding.
- Against the dense path, where it could be held (order ≤ 5,000 here; 20,000 would be 3.2 GB
  for one matrix and was not run): 56 to 770 times for a dense right-hand side, 14 to 170
  times for a unit vector, growing with the order.
- A unit vector costs what a dense right-hand side costs, though its result has 2 to 2,500
  nonzeros of up to 20,000: at order 20,000 with a nucleus of 100, x has 2 nonzeros on average
  and the solve is 105 to 200 µs. That is the whole room of LU-17 and LU-18.
- **Will the hypersparse solves have what they need?** Half. Two of the four loops are
  already in the form a sparse right-hand side wants, a value pushed along what is stored: the
  L part of `ftran` (`solveL`: an eta's column, by row) and the Uᵀ part of `btran`
  (`solveUTranspose`: a U row, by position). The other two gather: the back substitution of
  `ftran` reads a whole U row for one x, and the second loop of `btran` a whole eta for one w.
  For a sparse right-hand side those need U by position (column-wise) and L by row, which the
  type does not store, and the map from a row and from a position to its pivot's index t,
  which it does not store either (`pivots[t]` gives the other direction). So LU-17 and LU-18
  must add the transposed copies (§5.7 already counts them: "24 with the transposed copies of
  §5.8") and replace those two loops; they can keep the other two. One thing they must not
  copy from HiGHS without a decision: its solves zero what falls below `kHighsTiny`
  (`HFactor.cpp:54`, `1986`, `2023`); the solves here hold no absolute number (point 1).
- The allocation of one vector of m per call is step 3's measurement and is not repeated.

### 5. The open choices (1 to 14) and G1 to G6

1. Factors copied out of the `Workspace`: **judged anew, sound.** Nothing is held twice: the
   arrays are shared, not copied (step 1's `theFactorsShareTheWorkspacesArrays`), and the
   workspace is released when the initializer returns. At order 20,000 (ran, by the capacities
   of the arrays): the factors hold 2.9 MB with a nucleus of 300 (68 bytes per nonzero of L and
   U) and 9.1 MB with a nucleus of 3,000 (36 per nonzero); the rest of the workspace (the
   active matrix's emptied rows, the lists of the positions, the counts, the scatter, the
   queues) is 2.1 MB and 3.3 MB and lives from `factorize`'s return to the initializer's, a
   few instructions. §5.7's "12 bytes per nonzero" (0.84 MB and 3.3 MB for the same factors)
   is LU-10's flat storage, not this group's.
2. `init(factors:)`: as step 1's review. **`init(m:)`, judged anew:** it is what its comment
   says, the factors of no matrix, and it cannot be told from a real factorization by its
   type. Both solves return zeros from it, silently: not −b (the all-logical basis) and not
   the untouched vector (`DenseLUBasis` before `refactor`). Can LU-07 or LU-08 mistake it?
   Only by using it as "nothing factored yet" or as "the slack basis"; row LU-07.1 asks for a
   `SparseLU?`, and `aFactorizationIsUnusableBeforeItsFirstRefactor` (run over `strategies()`,
   where LU-07.4 adds `SparseLUBasis`) asks for the untouched vector, so that mistake goes red
   there. Pinned in `whereTheConventionsOfTheTwoFactorizationsPart`. No finding; the smallest
   removal of the risk is to let LU-01.1's test read `SparseLU(factors: Workspace(m:))` and
   drop `init(m:)` (G5).
3. What is thrown: as step 1's review. **The empty lists, judged anew:** one place in the
   tree reads the lists, `SimplexEngine.refactorize` (`SimplexEngine.swift:588`): non-empty and
   at most 4 attempts → `repairBasis`; empty → `installSlackBasis()`. The empty form is a
   documented value of the type (`Dense.swift:11-13`: "Both lists are empty when the
   factorization can only tell that the matrix is singular, not where") and `SparseQR` already
   throws it (`Sparse.swift:349`, `364`). Nothing misreads it; until LU-06.2 a singular
   sparse factorization costs the engine its whole basis instead of one column.
4. `solveL` and `solveUTranspose` internal: as step 2's review (its finding) and step 4's.
5. The scratch vector per solve: as step 3's and step 5's reviews (one allocation each).
6. The zero pivot skipped, u_t from `pivots[t].value`: as step 3's, 4's and 5's reviews; the
   `ftran` side of "u_t from the pivot, not from the U row" is killed by the group's own
   `aZeroPivotIsSkippedByFtran` (mutant 15).
7. No eta passed over for a zero: as step 2's review.
8. "1e-8 relative": as step 3's review.
9. Sums in storage order: as step 5's review for `btran`; for the back substitution of
   `ftran` nothing pinned it (5 mutants passed): pinned now.
10. Wrong length a precondition: as the step reviews.
11. `solveUTranspose` returns v and leaves c reduced: as step 4's review.
12. A right-hand side that is not finite: as step 3's and 5's reviews; against the dense path
    it differs (point 2).
13. `Constants.swift` untouched: as step 1's review (no kit of the group ships one).
14. The tests continue in `SparseLUTests.swift`: additions only (point 6).

G1: as step 1's review (confirmed there); in point 3 it is the drop, not the floor. G2: as
step 1's review; the recommended floor accepts it. G3: as step 2's review. G4: as step 2's
and 3's reviews. G5: choice 2 above. G6: as step 3's review.

### 6. Nothing older changed (ran)

- `diff kits/base/SparseLU.swift` against the tree's: two lines removed, both comments (the
  header's "The solves are group LU-05's. No engine uses the type yet." and the type's doc
  "… For now it only knows its order."), the rest additions (the stored factors with
  `init(factors:)`, the extension of LU-05). No hunk touches `factorize`, `eliminate`, the
  search, the singletons or the workspace.
- `diff kits/base/SparseLUTests.swift` against the tree's: additions only.
- The tree's `SparseLU.swift` is `cmp`-equal to kit LU-05.5's. No kit of the group ships a
  `Constants.swift` or any other source file.
- Baseline, the untouched tree, `swift test --filter ZTronLPNumericsTests`
  (`scratch/baseline.log`): 276 tests, 17 red, exactly the 17 expected. Of
  `ReviewLU01`/`02`/`03`: 1 + 3 + 3 = 7 (`rowLU012SaysEveryEntry…`;
  `rowSingletonsCostTheSquareOfALongRow`, `rowLU025SaysLowerIndexFirst…`,
  `aRunThatWasNotSeededTakesNothing…`; `theSearchCostsTheCube…`, `theScanWalksEveryPosition…`,
  `theCommentSaysAUsablePositionAlwaysHasACandidate`). The other 10: `SparseLUFindingTests` 5
  (F1, F2, F3, G1, G2), step 1's 2, step 2's 2, step 3's 1. With my file: the restored tree, the
  whole Numerics target (`scratch/final.log`): 284 tests in 27 suites, the same 17 red, name
  for name; my 8 green.

### 7. Step 6's tests, and the mutants of the group

`theAllLogicalBasisSolvesExactly` and `anEmptyBasisSolvesNothing` **meet row LU-05.6 as
worded** (read, and they killed a mutant no other test did): the all-logical basis through
`init(basic:lp:)` for m = 1, 2, 3, 5, 17, 40 and six orders of the positions each, one of
them not its own inverse, so "permuted" is told from its inverse for both solves; 17
right-hand sides each (zeros of both signs, subnormals, the largest finite numbers), bit for
bit, 1,224 solves; the factors themselves checked; m = 0 through all three initializers, both
solves and both parts. Nothing to add to them.

The mutants are in their own section below.

## What LU-06, LU-07 and LU-08 inherit

**LU-06** (the lists of a singular basis):
- Row LU-06.4 names the rule in its test's words ("1e-11 times the largest entry of B"). The
  6 × 6 basis of that test is thrown by every rule of point 3 (ran), so the test outlives a
  repair of the floor; only its words name the old rule.
- Row LU-06.5 ("no false alarm" on the 40 matrices of LU-04 and 20 diagonally dominant ones)
  cannot see point 3: those matrices are scaled, and nothing is thrown below a spread of
  10^±4. The family of point 3 is the test that would.
- Once the lists are filled, a false "singular" changes its cost: today the engine drops to
  the all-logical basis; with lists it will swap healthy columns for logicals, up to 4 times.
- The 3,000 singular scaled bases of point 3 are thrown under every rule: they can carry
  LU-06.3's "the repaired basis factors".

**LU-07** (`SparseLUBasis`):
- Never `SparseLU(m:)` for "not factored yet": zeros, silently (choice 2).
- `ftran` and `btran` replace the caller's buffer at every call; a zero keeps the sign the
  arithmetic gives it and a NaN stays where the factors carry it: a parameterized test that
  compares the strategies entry by entry on such vectors will see a difference (point 2).
- `factorNonzeros` (LU-07.2, "etas plus U rows plus m pivots"): the stored U rows hold the
  pivot's own entry (so do `fillRatio` and point 4's "nnz U"); counted as they are stored and
  then plus m, every pivot is counted twice.
- `conditionEstimate()` is `nil`: the engine's Hager estimate costs a few solves, each
  O(L + U + m) whatever the vector (point 4).
- The solves hold no tolerance (pinned): an eta file applied around them adds its own.

**LU-08** (the switch in the engine):
- The two factorizations do not call the same bases singular. On scaled problems (a spread up
  to 10^±2 a side) neither throws (0 of 2,400). Beyond: of 6,000, 181 only sparse, 67 only
  dense. `badlyScaledInstances` (LU-08.4) is where that would show if the engine's scaling
  leaves a spread of 10^±4 or more in a basis.
- `SparseLUBasis(dropTolerance: tolerances.dropZero)` (LU-08.1) hands the user's `dropZero`
  to the elimination as an absolute drop. At its default 1e-14 the drop already costs 3 to 4
  orders of backward error on an unscaled basis of order 2,000 over 8 decades (point 1); a
  user who raises `dropZero` raises that in proportion (reasoned, not run).
- Until LU-06.2, every `.singular` of the sparse path sends the engine to the all-logical
  basis (`SimplexEngine.swift:588-592`).
- Speed, for the crossover of LU-11: 27 to 50 µs against 14 to 37 ms per solve at order 5,000.

## The mutants

One instrumented build (`scratch/mutants/mutants.py` writes the switched `SparseLU.swift`; the
mutant is chosen by `LU05_MUTANT`, the rule of point 3 by `LU05_RULE`; with neither set the
whole Numerics target is red in the same 17 tests as the untouched tree). Each mutant ran
against the **whole** Numerics target, every step reviewer's suite included
(`scratch/mutants/mut-N.log`).

| # | Mutant | The existing suites | Mine |
|---|---|---|---|
| 1 | `init(factors:)`: fill ratio not copied (1) | killed (3 tests of the group) | — |
| 2 | `init(factors:)`: every U row copied in reverse | killed (4) | killed |
| 3 | `init(factors:)`: m from the number of pivots | killed (a precondition stops the run) | — |
| 4 | `init(factors:)`: every eta copied in reverse | killed (4) | killed |
| 5 | `init(basic:lp:)`: drop and singularity tolerances exchanged | killed (5) | — |
| 6 | `init(basic:lp:)`: the pivot threshold not passed on | killed (2) | — |
| 8 | `init(m:)` gives the factors of the all-logical basis | killed (3) | killed |
| 9 | `ftran`: the sum over a U row in reverse storage order | **survives** | killed |
| 10 | `ftran`: the sum collected, subtracted once | **survives** | killed |
| 11 | `ftran`: remainder · (1/u) for remainder / u | **survives** | killed |
| 12 | `ftran`: a result below 1e-11 set to 0 | killed, by step 6's `theAllLogicalBasisSolvesExactly` alone | killed (2 tests) |
| 13 | `ftran`: fused multiply-add in the sum | **survives** | killed |
| 14 | `ftran`: a term whose x is 0 passed over | **survives** | killed |
| 15 | `ftran`: u_t from the U row's own entry | killed (`aZeroPivotIsSkippedByFtran`) | — |
| 16 | `ftran`: x written into the vector y is read from | killed (12) | killed (6) |
| 17 | `ftran`: x written by row | killed (11) | killed (5) |
| 18 | `btran`: the first eta left out | killed (8) | — |
| 19 | `btran`: the last eta left out | equivalent (read): the last pivot's eta names only rows without a pivot, whose w is 0; not run | |
| 20 | `btran`: fused multiply-add in the second loop | killed (step 5's test) | killed |
| 21 | `btran`: the etas in descending order of their rows, not of the pivots | killed (10) | killed (4) |
| 23 | `solveL`: the etas in ascending order of their rows, not of the pivots | killed (15) | killed (4) |
| 22 | `ftran`: y read at the pivot's position in the back substitution | killed (11) | killed (5) |
| 24 | `btran`: a term whose w is 0 passed over in the second loop | **survives** | killed |

(7 is not used. In the run of mutant 4 `theYieldIntervalIsConfigurable` of `WorkGateTests` also
went red once: a timing test on the loaded machine, not the mutant; it is green in every
other run of the folder.)

So: the initializer's copying, the permutation at both ends of both solves and the order of
the etas are all pinned by the suite as it stands. What it let pass is arithmetic: five
mutants of the back substitution of `ftran` (the one loop of the four whose step review ran
two mutants) and one of the second loop of `btran`, each a change of the last bits or of the
sign of a zero. **Six survivors, all killed by
`theSolvesAreTheLoopsOfTheDesignInStorageOrderBitForBit`**, which also holds LU-10.3 and
LU-10.4 ("no behaviour change") to the same bits.

The sources are put back: `tree/Sources/ZTronLPNumerics/SparseLU.swift`, the one file
that was edited, is `cmp`-equal to `scratch/SparseLU.swift` and to kit LU-05.5's;
`Constants.swift` (never edited) to `scratch/Constants.swift`. The package was rebuilt from the
restored source (`scratch/build3.log`) before the final runs: `review.log` and
`scratch/final.log` are from that build.

## The test file

`tree/Tests/ZTronLPNumericsTests/ReviewLU05GroupTests.swift`: one suite,
`ReviewLU05GroupConfirmationTests`, 8 tests, all green; no finding suite (no new finding).
Alone, on the restored tree (`review.log`): 8 tests in 1 suite passed after 0.8 s in debug (8 s
for the whole command). In the whole Numerics target (`scratch/final.log`): 284 tests, 17
red, the 17 of before.

| Test | What it pins |
|---|---|
| `thePairSolvesLPLikeBasesAgainstTheMatrixItself` | point 1: both solves against B itself on 26 LP-like bases, backward error below 1e-12, 99% of the pivots off the diagonal |
| `sparseAndDenseAgreeToTheConditioningsAllowance` | point 2: within κ₁·ε of the dense path, κ₁ computed |
| `whereTheConventionsOfTheTwoFactorizationsPart` | points 2 and 5: `init(m:)` solves to zeros; the empty lists against the dense path's |
| `aBasisThatIsNotFiniteIsThrownAsSingular` | point 2: a NaN, an ∞, an overflow in B throw (the author's "not run") |
| `scaledFactorsGiveExactlyScaledSolves` | point 1: no absolute number in the four loops |
| `theSolvesAreTheLoopsOfTheDesignInStorageOrderBitForBit` | point 7: the five survivors |
| `noScalingMakesASingularBasisPassAndWhatPassesSolves` | point 3: what a repair of the floor has to keep |
| `theCostOfFtranGrowsWithTheFactorsAndNotWithTheSquareOfTheOrder` | point 4: `ftran` as step 5's review did for `btran` |

## Not checked

- No basis of the corpus (netlib, MIPLIB): every number is on my generated family. The
  thresholds of point 3 (nothing below 10^±4, most above 10^±6) are that family's.
- The engine: no simplex ran on `SparseLU`; what `refactorize` does with an empty list is
  read, not run. Whether a scaled LP of the corpus ever reaches a basis with a spread of 10^±4
  is not measured.
- `DenseLUBasis` at order 10,000 and 20,000 (memory on the shared machine).
- The cost in tests of the recommendation counts the Numerics target only; the hand-built
  workspaces of the tests have no maxima of B, and the switch let the largest active entries
  stand in for them.
- The relative drop was run only as the LU-04 group wrote it; no other drop rule's cost in
  tests.
- The figures of point 4 at order 20,000 moved by a factor of 2 between runs; no release
  build of the package itself (the harness compiles the tree's text `-O`).
- No Lean, no git command that writes, no sub-agent, nothing downloaded, nothing in `/tmp`
  outside the review's scratchpad, no background job left.

## Where things are

- The test file: `group/tree/Tests/ZTronLPNumericsTests/ReviewLU05GroupTests.swift`; its run:
  `group/review.log`.
- The harness (release, standalone): `group/scratch/harness` (`make.sh`, `Gen.swift`,
  `variant.py`, `P2.swift`, `P3.swift`, `P4.swift`, `main.swift`); its logs there: `p1.log`
  (points 1 and 2), `scale2.log` (scaling), `conv.log` (conventions), `p3.log` (point 3),
  `p4.log` (point 4 and the memory).
- The mutants and the rules: `group/scratch/mutants` (`mutants.py`, `run.sh`, one log and one
  list of red tests per run, `baseline-red.txt`).
- Builds and whole-target runs: `group/scratch/baseline.log`, `build1.log` to `build3.log`,
  `final.log`.

