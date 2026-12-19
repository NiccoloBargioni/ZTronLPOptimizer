# From SPECIFICATION-v0.2.md as it stands (2026-12-14, after group PRE-15 was built)

## §7.2: rule P7's merge test (the model for P8's residual test) and rule P8

**When a pair is merged, and when it is infeasible (revised Dec 13, 2026, before group
PRE-14 is built; the author's word: "PRE-14", with the merge check of the closing review
of PRE-13 written into the rows first).** A pair of the detection is a multiple only to
1e-10, and the merged row then says something else than the removed one: by
`Σ_j r_j·x_j` with the residual `r_j = λ·a_ij − a_kj` (one rounding, by a fused product).
The review's check, `1e-10·(1 + 1e-5)·Σ|a_kj|·max(|xl_j|, |xu_j|) ≤ τ` and no merge when a
bound is infinite, was measured before anything was built: it refuses 587 of the 600
planted duplicates, since nearly every row has a column without a finite bound. It is
therefore weakened by what is measured (the standing rule: a defense does not refuse a
healthy case). A pair is merged when

1. every entry has `|r_j| ≤ 4·u·|a_kj|`, u = 2⁻⁵³ (**a rounded multiple**: what the
   rounding of `λ·a` entry by entry and of the quotient of the first entries can leave;
   proved at most 4u, measured at most 2.77u), whatever the bounds; or
2. `E = Σ_j |r_j|·max(|xl_j|, |xu_j|) ≤` the removal tolerance of row k, a term with
   `r_j = 0` counting 0 whatever the bound (**a near multiple inside its box**).

Any other pair is left as it is: both rows stay. Under 2 every point of the box that
satisfies the merged row within τ satisfies the removed row within `|λ|·τ + E`; under 1
within `|λ|·τ + 4u·Σ|a_kj|·|x_j|`, which is four rounding units of the removed row's own
terms and has no bound when a column has none (§13.17 item 33). A row with an entry
below 2⁻⁹⁶⁹ in magnitude is left alone (the fused product could underflow).
**Infeasibility:** "empty beyond τ" alone is wrong for a pair that is not exact (exact
arithmetic: of 4,000 near pairs with a gap beyond τ, 402 have a point of the box that
satisfies both rows). The verdict is given only when the gap between the ends exceeds the
row's verdict tolerance plus `E/|λ|`, with E finite; a pair with a gap beyond the
tolerance and no finite E is neither merged nor called infeasible. **Ends that cross
inside the tolerance** (one from each row, as when two equalities differ by the rounding
of `ru_k/λ`): the removed row's end is moved onto the kept row's, which makes the merged
row an equality at the kept row's end. Proofs: `verification/lean/DuplicateRowsMerge.lean`;
exact arithmetic and the measurement: `handoff/redgreen-pre14/`.

*As built, Dec 13, 2026 (PRE-14.1 to PRE-14.5; the rule is behind `.duplicateRows` and is
not among the default rules: PRE-14.6 is not applied):* `mergedRange`, `duplicateRows()`,
the step `.duplicateRow`, the dual and the basis postsolve. All 600 planted duplicates
are merged (329 exact, 271 rounded multiples); the duals and bases come back on them.
**Two defects found by the reviews of the steps, neither repaired, each a failing test:**
(1) *critical*: the sentence above on ends that cross is wrong as written. The crossing
is judged with the wide verdict tolerance (τ times the largest bound of the kept row),
and `−1e6 ≤ x + y ≤ 0` with `x + y ≥ 0.09` is merged into `x + y = 0`: an infeasible pair
comes back reduced, the removed row broken by 0.09. The move has to be judged with the
removal tolerance, in the removed row's units as well
(`PRE142ReviewFindingTests`). (2) *high*: in a chain, the verdict of a later merge does
not count the deviation of an end an earlier near multiple supplied, and a feasible
problem is called infeasible (`PRE145ChainVerdictFindingTests`). Until both are settled
the rule must not join the default rules.

**P8 — Duplicate columns** (continuous columns only). Columns j and k with a_k = λ·a_j:
- costs proportional (c_k = λ·c_j): merge into z = x_j + λ·x_k with the bounds that sum
  implies, kept as column j. *Postsolve:* split z, putting x_k at a bound that leaves x_j in
  range, x_j basic if z was; d_k = λ·d_j.
- otherwise one of the two is always the cheaper way to make z; if the cheaper one is
  unbounded in the useful direction, fix the other at the bound it would be pushed to.
  *Postsolve:* as P4.

**Which column is fixed, and when (revised Dec 14, 2026, before group PRE-15 is built).**
With j the kept column (the lower index), k the removed one and λ the pair's ratio
(`a_k = λ·a_j`), `z = x_j + λ·x_k`. The costs are compared without a quotient: with
`p = fl(λ·c_j)` the pair is proportional when `|c_k − p| ≤ 1e-10·max(|c_k|, |p|)`;
otherwise k is the cheaper column when λ > 0 and `c_k < p`, or λ < 0 and `c_k > p`, and j
in the other two cases (in doubles the comparison by `c_k/λ` names the wrong column
inside the band and never outside it: exact arithmetic, part 5). The four cases:

| cheaper | λ | the cheaper column has | the other is fixed at |
|---|---|---|---|
| k | > 0 | no upper bound | the lower bound of j, if finite |
| k | < 0 | no lower bound | the lower bound of j, if finite |
| j | > 0 | no upper bound | the lower bound of k, if finite |
| j | < 0 | no upper bound | the upper bound of k, if finite |

Where that bound is infinite the pair improves forever (when the problem is feasible):
both columns stay and the engine finds the ray. For λ < 0 the improving direction moves
both columns the same way and which is called the cheaper depends on which is called j;
either fixing is sound. **A pair that is a multiple only to 1e-10** is not fixed as it
stands: of the pair (1, 1), (1, 1 + 9e-11) with the rows `x_j + x_k = 1` and
`x_j + (1 + 9e-11)·x_k ≥ 1 + 5e-5`, x_j free, x_k in [0, 1e6], costs 0 and 1, the rule as
it was written fixes x_k at 0 and the problem, which has the point x_k = 555,555.5…, is
infeasible by 5e-5. So the test of the duplicate-row merge is carried over (the standing
rule: a claim measured false is bounded, and the bound is listed as an open question,
§13.17 item 35): with the residual `r_i = a_ik − λ·a_ij` of every row (one rounding, by
a fused product) the column is fixed when

1. every `|r_i| ≤ 4·u·|a_ik|`, u = 2⁻⁵³ (**a rounded multiple**), whatever the bounds; or
2. the fixed column's range `w = xu − xl` is finite and every row has `|r_i|·w` (over
   `|λ|` when the fixed column is j) at most its removal tolerance (**a near multiple
   inside its range**: every point of the problem moves onto one with the fixed column at
   its bound that misses row i by at most that, and costs no more).

Any other pair is left: both columns stay. A pair with an entry below 2⁻⁹⁶⁹ in magnitude
is left alone. Proofs: `verification/lean/DuplicateColumns.lean`; exact arithmetic:
`handoff/redgreen-pre15/`.


## §7.4 and §7.5

### 7.4 Order and limits

One pass: integer rounding and fixed columns; P1; P2 and P3; singleton rows; P4; P5 and P6;
empty rows and columns; P7; P8. In `.reduceMILP`, doubleton equations (§7.8) run after P6.
Passes repeat while something changed, at most
`Options.maxPasses` times. P7 and P8 hash every row or column and run at most twice per
solve. Each pass is O(z + m + n) expected.

### 7.5 Certificates

A reduced problem that turns out infeasible or unbounded has a ray in the reduced space.
The v0.1 rules map such rays back; for the rules of this specification that is not required.
When any of P2–P8 fired and the reduced problem is infeasible, unbounded, or neither can be
told, the engine solves the original problem without presolve and returns that answer and
its certificate — what `Simplex` already does when presolve itself proves infeasibility.

**A point that cannot be written (revised 2026-12-13, on the author's word "Yes, repair the
overflow case, then PRE-12"; finding F1 of the step review of PRE-11.3).** The postsolve of
P5 and of P6 gives a removed column its value by a division by the column's entry,
`x_j = (b − Σ_{k≠j} a_ik·x_k) / a_ij`. Beside a tiny entry the quotient is no double: in
`x + 1e-300·t = 1e9` the value of t at x = 0 is 1e309, +∞ in doubles. Measured on
2026-12-13 with the default presolve: both engines answered "optimal" with the point
(0, +∞), and with the objective +∞ where t has a cost (P6 takes it) and NaN where it has
none (P5 takes it, as a slack, bounded below by 0 or free). Presolve cannot tell when it
removes the column: the value depends on the point the engine ends on (x = 1e9 gives
t = 0). **So the engine reads the postsolved point. Where the point of the reduced problem
is finite and the postsolved point has a coordinate that is not, presolve's map says
nothing about the problem as given: the engine solves the problem as given without
presolve, as in the paragraph above, and that run's answer is the answer, with one
warning.** A postsolved point with only finite coordinates is never refused, so no answer
that had such a point changes. `Simplex.postsolved`, for a caller that did not ask, gives
a numerical failure that says so, without a point. The second solve is the one of §4.1's
ray check in both engines, with what is open about it (§13.17 item 28). Not built: a rule
of presolve that leaves such a column in the problem. Where every other column of the row
is bounded, the implied bounds of the column say whether any value of it is a double; the
choice is §13.17 item 29.

*As built, 2026-12-13.* The question is `Simplex.presolvePointIsUnwritten`, asked by both
engines; the warning and the failure's reason are one text, `Simplex.unwrittenPresolvePoint`.
The simplex asks where presolve solved the model alone and after the run of the reduced
problem, beside the ray check, and solves again under the same deadline. The interior
point asks at four places: where presolve solved the model alone, for the converged
interior point before it is judged (with or without crossover), and for the vertex of each
crossover run; where the interior point can be written and the vertex cannot, or the other
way round, the answer is still the second solve. One thing the rule above does not say:
without crossover the interior point's worker asks, before it stops, whether its iterate
holds on the problem as given, and an iterate that presolve cannot write back is not
refused there, so that the worker stops and the solve answers through the second solve
(otherwise the run ended on a failure of its own, without the warning). The interior
point's second solve starts a new time limit at all four places (§13.17 item 28, the
closing review's finding, open). What it costs: one more postsolve of the point in every
solve (one more for each iterate the worker asks about without crossover); one more solve
on a model whose point cannot be written. On the 100 planted problems of PRE-11 no solve
of either engine is repeated for its point (test `noPlantedProblemIsSolvedAgainForItsPoint`).


## The rows of PRE-15 and PRE-16

##### PRE-15 — Duplicate columns: detection and domination (P8)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift` (new), `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-09, PRE-13

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-15.1 | `columnKey(column:)` and `columnsAreProportional(_:_:)`: the hashing and the comparison of PRE-13 on the active entries of a column; continuous columns only. **Amended 2026-12-14, before the build.** An entry of a column is active when its row is active and its stored value is not 0. The functions are PRE-13's own, given a column's entries (`normalized`, `key(of:)`, `ratio(from:to:)`): the tolerance, the 30 bits and the charged rounding of a small normalized value are the rows'. `columnKey` returns no key for an integer column; `columnsAreProportional(j, k)` returns λ with `a_k = λ·a_j`. Known before the build, as for rows (§13.17 item 31): a column and its multiple do not always share a key (the pinned pair of PRE-13.2 and its multiple by −7); the row's reading is built as written. | `proportionalColumnsShareAKey`: a column and its multiples by 2 and −7 share a key and return the factor to 1e-10; an integer column has no key. **Built and applied 2026-12-14; green.** `normalizedColumn(column:)`, `columnKey(column:)`, `columnsAreProportional(_:_:)` in the new file; the ratios 2, −7, −3.5 and 1 come back at distance 0.0 from the factor; an integer column has no key and is proportional to nothing, itself included. The key's gap for columns: `PRE15FindingTests.aColumnAndItsMultipleAtAMidpointOfTheKeyAreFound`, red. | Fable 5.2 · high | no |
| PRE-15.2 | `duplicateColumnPairs()`: buckets in ascending column order, `(kept, removed, ratio)` with the lower index kept. | `everyPlantedDuplicateColumnIsFound`: on 100 planted instances both duplicate kinds are paired with their source. **Built and applied 2026-12-14; green.** `duplicateColumnPairs()`, as `duplicateRowPairs()` word for word, no cap. 600 of 600 planted duplicates paired with their source (323 proportional, 277 dominated), ratio within 1.48e-16 of the planted factor; 247 pairs among columns that were not planted. | Fable 5.2 · high | no |
| PRE-15.3 | `classify(pair:)`: `.proportional` when `c_k = λ·c_j` to 1e-10 relative; otherwise `.dominated(cheaper:)`, the column with the lower cost per unit of `z = x_j + λ·x_k` (`c_j` against `c_k/λ`). **Amended 2026-12-14, before the build.** j is the kept column, k the removed one, λ the pair's ratio; the working costs are read. In doubles, with `p = fl(λ·c_j)`: `.proportional` when the difference of `c_k` and p is at most 1e-10 times the larger of their magnitudes; otherwise k is the cheaper column when λ > 0 and `c_k < p`, or λ < 0 and `c_k > p`, else j. No quotient is formed: exact arithmetic (`handoff/redgreen-pre15/exact-duplicate-columns.py`, part 5) has the comparison by `c_k/λ` in doubles name the wrong column for 31,689 of 200,000 costs within three units in the last place of `λ·c_j`, and for none of 79,878 outside the band. A cost that is not finite: no class, the pair is left. For λ < 0 which column is called the cheaper depends on which is called j; either fixing is sound. Proof: `verification/lean/DuplicateColumns.lean`, statements 7 and 8. | `duplicatePairsAreClassified` on four hand-built pairs: proportional, j cheaper, k cheaper, and a negative λ. **Built and applied 2026-12-14; green.** `DuplicateColumnClass`, `classify(pair:)`, `CoreConstants.duplicateColumnCostTolerance`. Eleven hand-built pairs; three tests beyond the row's (the band held from both sides at 5e-11 and 2e-10; the working costs and costs that are not finite; for a negative ratio the cheaper column depends on which is kept). | Fable 5.2 · high | no |
| PRE-15.4 | Domination: if the cheaper column is unbounded in the direction that grows its share of z, the other is fixed at the bound it is pushed to, if finite; step `.dominatedColumn` (PRE-09's). `.proportional` pairs wait for PRE-16. **Amended 2026-12-14, before the build (the residual test of the duplicate-row merge, §7.2 P7 "When a pair is merged", carried over to columns; written by the session and not asked for by the owner: §13.17 item 35).** The four cases, j the kept column and k the removed one: k cheaper and λ > 0, k without an upper bound, j fixed at its lower bound; k cheaper and λ < 0, k without a lower bound, j at its lower bound; j cheaper and λ > 0, j without an upper bound, k at its lower bound; j cheaper and λ < 0, j without an upper bound, k at its upper bound. Where the bound the other column is pushed to is infinite the pair is left to the engine and nothing is recorded. The detection accepts a pair that is a multiple only to 1e-10, and the row as it was written then loses a feasible problem (exact arithmetic, part 3: columns (1, 1) and (1, 1 + 9e-11), rows `x_j + x_k = 1` and `x_j + (1 + 9e-11)·x_k ≥ 1 + 5e-5`, x_j free, x_k in [0, 1e6], costs 0 and 1: infeasible by 5e-5 once x_k is fixed at 0). So, with the residual `r_i = a_ik − λ·a_ij` of every row (a fused product, one rounding), the column is fixed when every residual is at most 4·2⁻⁵³ of `a_ik` in magnitude (a rounded multiple, whatever the bounds), or when the fixed column's range w is finite and every row has its residual's magnitude times w (over the magnitude of λ when the fixed column is j) at most `removalTolerance(row: i)`. Any other pair is left: both columns stay. A pair with an entry below 2⁻⁹⁶⁹ in magnitude is left. Both columns' bounds go through `normalizeBounds` before they are read. The call sits at the end of a pass until PRE-17.1 sets the order of §7.4. Proof: `DuplicateColumns.lean`, statements 1 to 6 (exact multiples), 9 and 10 (the residual test and the counterexample), 11 (the infinite bound). | `plantedDominatedDuplicatesAreFixed`: on 100 planted instances, explicit `rules`, every `.duplicateDominated` column is removed at 0. **Built and applied 2026-12-14; green.** `duplicateColumns()`, `dominationResiduals(kept:removed:ratio:)`, the call after `emptyColumns()` in `runPasses()`. All 277 planted dominated copies are fixed at 0 under P8 alone and under v0.1 with P8: 209 exact multiples, 68 rounded multiples (worst residual 2.14 rounding units), none through the range test. Tests beyond the row's: the four cases by hand, a pair that improves forever is left alone, the near multiple of the exact arithmetic is fixed only inside its range and its problem is not answered infeasible. Measured by the session (`PRE15NoteTests`, green): on the 100 instances 847 pairs, 123 with a negative ratio; 332 fixings in a first pass, 55 of columns that are not planted copies, 27 of a kept column, 6 at an upper bound; every fixed column is, at the known optimum, on the bound it is fixed at. What the residual test leaves open far out: `PRE15FindingTests.aRoundedMultipleColumnFarOutDoesNotLoseTheProblemsOnlyPoint`, red (§13.17 item 35). | Fable 5.2 · high | no |
| PRE-15.5 | Test only: the postsolve is PRE-09's. | `dominatedDuplicatesPostsolve`: on the 100 instances the reduced cost of each fixed column has the right sign to 1e-9, duals are feasible and complementary, and the basis has m basic columns. **Built and applied 2026-12-14; green; a test only.** 668 fixed columns over the 100 instances and two rule sets: a reduced cost of the wrong sign by 0.0 at worst, dual infeasibility 0.0, complementarity 7.1e-15, m basic columns. | Sonnet 5.5 · high | no |
| PRE-15.6 | Test only: what must be left alone. | `aCheaperColumnWithABoundDoesNotDominate` (both columns stay) and `integerDuplicatesAreLeftAlone`. **Built and applied 2026-12-14; green; tests only.** The four cases of the table with the cheaper column bounded on its growing side: both columns stay; without that bound the table's column is fixed. Integer columns in either place or in both: no pair, no step. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### PRE-16 — Duplicate columns: merge and postsolve
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift`, `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-15

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-16.1 | `mergedBounds(_:_:ratio:)`: the range of `z = x_j + λ·x_k`, `[xl_j + λ·xl_k, xu_j + λ·xu_k]` for λ > 0 and with x_k's ends swapped for λ < 0; an infinite end stays infinite. | `mergedBoundsMatchHandComputation` on four pairs: λ > 0, λ < 0, one infinite bound, both columns free. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.2 | The reduction for `.proportional` pairs: column j stays as z with the merged bounds (through `setBounds`), column k is removed; step `.mergedColumn(kept:removed:ratio:…)` with both columns' old bounds. | `plantedProportionalDuplicatesAreMerged`: 100 planted instances, explicit `rules`; every `.duplicateProportional` column is removed. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.3 | `expandPrimal`: x_k at its finite bound nearest zero (0 when free), `x_j = z − λ·x_k`; if x_j leaves its bounds, x_j takes the violated bound and `x_k = (z − x_j)/λ`. | `aMergedColumnSplitsInsideBothBounds`: on the 100 instances both values are within bounds to 1e-9 and `x_j + λ·x_k = z` to 1e-12. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.4 | `reducePrimal`: the merged column's value is `x_j + λ·x_k` (§7.6). | `aPointOfTheOriginalMapsToTheMergedColumn`: reduce then expand the known point on the 100 instances; objective and `maxViolation` unchanged to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.5 | Statuses and reduced costs: `d_k = λ·d_j`; x_j is basic if z was and x_k is nonbasic at the bound it was put at; if z was nonbasic both are nonbasic at the bounds that compose it. | `mergedColumnsPostsolveTheBasis`: duals feasible and complementary and m basic columns on the 100 instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.6 | `.duplicateColumns` joins `.all`. | The two invariant suites pass with the rule on; filter `PresolveTests`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |


## §13.17, open questions 31 to 35

31. **Proportional rows that do not share a key (§7.2, P7; row PRE-13.2; known from exact
    arithmetic before the build, Dec 13, 2026).** The row says proportional rows share a
    key. In doubles the normalized values of a row and of its multiple by 3 or −7 differ in
    the last place in about one entry in seven, and a value at a midpoint of the 30-bit
    grid then rounds two ways: the row (0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1) and its
    multiple by −7 get different keys and are never compared, though the rule's own test
    calls them proportional. No number of bits removes this
    (`DuplicateRows.lean`, `rounding_separates`). How often: 0 of 320,000 pairs on random
    data; 72,176 of 400,000 when the value is aimed at a midpoint. An estimate from those
    numbers, not a measurement: one entry in seven differs in the last place and one such
    difference in 2²³ straddles a midpoint, so about one pair in 60 million for each entry
    of the row beside the first. What it costs: a duplicate row that stays in
    the problem. No answer becomes wrong. Built as the row says; the failing test is
    `PRE13FindingTests.aRowAndItsMultipleAtAMidpointOfTheKeyAreFound`. The other readings,
    not built: buckets by pattern alone (finds every pair the test accepts; a bucket of r
    rows of one pattern costs up to r·(r−1)/2 comparisons, which §7.4's "O(z + m + n)
    expected" does not allow without a cap), or a second key on a grid shifted by half a
    step (two lookups per row; the two keys can both differ only for rows with two such
    entries). Beside it, lower: a row whose entries are more than about 1e308 apart in
    ratio normalizes to a 0 or an infinity and is paired with nothing
    (`aRowWhoseNormalizedValueUnderflowsIsFoundWithItsMultiple`).
32. **Exact multiples the detection gives up on (§7.2, P7; the repair of the critical
    finding of the closing review of group PRE-13, Dec 13, 2026).** Repaired on the
    author's word ("Yes"): where a normalized value is below the normal range, the
    rounding of the quotients is charged to the tolerance, and rows out of ratio no
    longer pair there. What it costs: a row and its exact multiple are not paired when a
    normalized value is below about 7.4e-314, that is when two entries of one row are
    more than 313 orders of magnitude apart; before the repair such a pair was found, by
    the same rounding that paired rows 0.01 % out of ratio. In doubles the two cannot be
    told apart from the normalized values: the exact double of (1e300, 1e-20) and a row
    0.01 % off have one and the same normalized row
    (`DuplicateRowQuotientErrorTests.rowsWithOneNormalizedRowGetOneAnswerAndItIsNoPair`,
    the test of the bound; `PRE13FindingTests.anExactMultipleWithAVerySmallNormalizedValueIsFound`,
    the test of what should hold, red). It is the same loss as the row whose normalized
    value underflows to 0 (item 31, last sentence), which the detection gave up on from
    the start. Measured on exact multiples by factor 2, 0.5, 3 and −7, 4,000 per decade
    of the normalized value: none found below 1e-314, 577 between 1e-314 and 1e-313,
    3,960 between 1e-313 and 1e-312, all above. How often a model has such a row is not
    measured on any collection; the planted family has none (its tests print the same
    numbers before and after the repair). The other reading, not built: the
    comparison reads the entries themselves, `|b_j − λ·a_j| ≤ 1e-10·|b_j|` with a fused
    product and the same test the other way round, and forms no quotient below the
    normal range; it would refuse no row with normal entries and would also find the row
    of item 31's last sentence. It changes what PRE-13.3 compares (the row says "a ratio
    constant to 1e-10 relative across the entries", which it is) and moves the edge of
    the tolerance by the rounding of one product: a choice, with a switch if both are to
    be measured.
33. **Which pairs of duplicate rows are merged (§7.2, P7; row PRE-14.2; decided before
    the build, Dec 13, 2026).** Three readings were on the table, and a fourth is built.
    (a) The specification as it was: every pair of the detection is merged; a removed row
    can then be broken by more than τ inside the box (the review's pair `x1 + x2 ≤ 2000`,
    `x1 + (1 + 9e-11)·x2 ≤ 2000` on [0, 2000]²: 1.8e-7). (b) The review's check, with no
    merge when a bound is infinite: sound, and it refuses 587 of the 600 planted
    duplicates. (c) Only what can be bounded: exact pairs and pairs with E ≤ τ; sound,
    and it refuses 254 of the 600 (the multiples by 3 and −7 with a column without a
    bound). (d) Built: (c), and a rounded multiple is merged whatever the bounds; all 600
    are merged. What (d) leaves open: far out, a rounded multiple's removed row moves by
    up to four rounding units of its terms; `0.1·x1 + x2 = 0` and its triple, at
    x1 = 1e10, differ by 2.8e-7, where one unit in the last place of the largest term is
    4.8e-7. Tests both ways: `PRE14NoteTests` (the bound holds; the planted family at its
    known points) and `PRE14FindingTests` (the removed row within τ at that point: red).
    A switch between (c) and (d), with (d) as the default, is the way to measure it on
    real models; not built.
34. **Two wrong answers of the duplicate-row merge, found by the reviews of its steps
    (§7.2, P7; rows PRE-14.2 and PRE-14.5; Dec 13, 2026; neither repaired; the rule is
    not among the default rules and step PRE-14.6 is held back).** (a) *The move of
    crossing ends.* §7.2 as written moves the removed row's end onto the kept row's end
    wherever the ends cross inside the verdict tolerance, which is τ times the largest
    bound of the kept row. `−1e6 ≤ x + y ≤ 0` with `x + y ≥ 0.09` becomes `x + y = 0`
    and the removed row is broken by 0.09: an infeasible problem comes back reduced
    (`PRE142ReviewFindingTests`, two tests, red). What should replace it, not written
    into §7.2 yet and not proved: move only where the gap is within the removal
    tolerance of the kept row and |λ| times the gap within that of the removed row;
    between that and the verdict's limit leave both rows. (b) *The verdict in a chain.*
    A kept row that took an end from a near multiple (deviation E1) is compared with a
    later row with that row's deviation alone, and a feasible problem is called
    infeasible (`PRE145ChainVerdictFindingTests`, red). Two readings, neither built:
    each end the kept row takes carries E/|λ| of its supplier into later verdicts (none
    where it is infinite); or no verdict where the crossed end came from a merge that
    was not exact. Also open from the same group, as failing tests in
    `PRE14FindingTests`: what substituted columns moved into the removed row's end does
    not follow the end into the kept row; the reason text of the activity test on a
    merged row; the rounding number of a merged end below the normal range.
35. **Which pairs of duplicate columns are fixed (§7.2, P8; row PRE-15.4; decided by the
    session before the build, Dec 14, 2026; the owner has not been asked).** (a) The
    specification as it was: every pair of the detection whose costs are not
    proportional is fixed. A pair that is a multiple only to 1e-10 then loses a feasible
    problem: columns (1, 1) and (1, 1 + 9e-11), rows `x_j + x_k = 1` and
    `x_j + (1 + 9e-11)·x_k ≥ 1 + 5e-5`, x_j free, x_k in [0, 1e6], costs 0 and 1; with x_k
    fixed at 0 the rows are 5e-5 apart, 500 times the feasibility tolerance (exact
    arithmetic part 3; of 1,000 near pairs with a range of 1e4, 936 move a row by more
    than the tolerance at a point of the box). (b) Built: the test of the duplicate-row
    merge (item 33, reading (d)) carried over: a rounded multiple (residuals within four
    rounding units) is fixed whatever the bounds; any other pair only when its residuals
    times the fixed column's range stay within the rows' removal tolerances. What (b)
    leaves open: a near multiple that is not a rounded one and whose fixed column has no
    finite range is left alone (a reduction missed, not a wrong answer); far out, a
    rounded multiple moves a row by up to four rounding units of the fixed column's term,
    as item 33 says for rows; the comparisons are made in doubles and are not rounded
    outward. A switch between (a) and (b), with (b) as the default, is the way to measure
    it on real models; offered, not built.

