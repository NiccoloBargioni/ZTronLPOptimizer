# Rows of group PRP-02, copied from SPECIFICATION-v0.2.md

##### PRP-02 — Trail and undo
*Files:* `Sources/ZTronLPCore/Model/Propagation.swift`, `Tests/ZTronLPCoreTests/PropagationTests.swift`. · *Design:* §8.2 · *Needs:* PRP-01
*Note:* two points of the review of PRP-01 (2026-12-17), to be settled before PRP-02.1 is built. `undo` empties the queue, so a `mark()` taken while rows are queued (a new propagator, after `setBounds` alone, after `.limit`) loses them, and the next `propagate` says `.consistent` about rows nobody looked at: ask for an empty queue at `mark()`, or save it. And a trail entry holds both old bounds of a column, so the height grows by the number of changes set, not of changed bounds, when one change moves both sides.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRP-02.1 | `trail: [(column: Int32, lower: Double, upper: Double)]`: every bound change in `tighten`, `setBounds` and `fix` pushes the old bounds first; `func mark() -> Int` returns the trail height. | `everyBoundChangeIsTrailed` (filter `PropagationTests`): the height grows by exactly the number of changed bounds in a propagation. | Fable 5.2 · high | no |
| PRP-02.2 | `mutating undo(to mark: Int)`: pop entries back to `mark`, restoring the bounds through the one place that keeps the count of crossed columns (PRP-01.5); empty the queue and clear its flags; forget the crossing row when no column is crossed after the undo. | `undoRestoresTheBounds`: after `fix`, `propagate`, `undo`, `lower` and `upper` equal their saved copies with `==`; `anUndoneCrossingIsForgotten`: on `2x − y = 0` with x an integer in [0, 1] and y an integer in [0, 2], `fix(y, 1)` and `propagate` give `.infeasible(row: 0)` with x in [1, 0], and after `undo` a `propagate` is `.consistent` at the saved bounds. | Fable 5.2 · high | no |
| PRP-02.3 | Exact activities: beside each trailed change, save the `RowActivity` entries of the column's rows (finite parts with their low parts, infinite counts, and the error allowances of PRP-01.2) on a second stack; `undo` writes them back instead of re-deriving them. | `undoRestoresActivitiesBitForBit`: after 1,000 random `fix` / `propagate` / `undo` sequences the activity arrays equal their saved copies with `==`, and the error allowances (`minFiniteError`, `maxFiniteError`), which `==` leaves out, equal their saved copies bit for bit in a comparison of their own. | Fable 5.2 · high | no |
| PRP-02.4 | Test only: nested marks five deep, undone in reverse order, including one level that ended `.infeasible`. | `nestedMarksUnwindInOrder`: after each `undo` the bounds equal those recorded at that mark, and a new `propagate` gives the bounds of a fresh propagator given the same bounds. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

# §8.2, copied whole

### 8.2 The propagator

**Row activities** (`ZTronLPCore/Model/RowActivity.swift`, shared with presolve rule P1): for
each row the finite part of the minimum and of the maximum activity over the current column
bounds, and the number of infinite contributions to each; `update(column:from:to:)` adjusts
the rows of one column in O(column length).

**`LinearPropagator`** (`ZTronLPCore/Model/Propagation.swift`) owns working column bounds, a
`RowActivity`, a FIFO queue of rows with a flag per row, and a trail.

- `tighten(row:)`: the bound rule M1 of §7.3 for every column of the row, integer columns
  rounded inward with `Tolerances.integrality` (no integer bound is taken when that tolerance
  is negative, not finite, or 0.5 or more), a bound replaced when it improves by more
  than 1e-6·max(1, |bound|) for an integer column and 1e-3·max(1, range) for a continuous one
  (1e-3·max(1, |bound|) when the range is infinite). A bound that reaches or crosses the
  column's other bound is taken whatever the threshold.
  A changed bound queues the other rows of its column.
  One call is not always all a row has to give, and `tighten` closes both gaps itself: a
  side refused by a threshold is offered once more when the other side of the same column
  then moves (the threshold depends on the range), and the row is queued again when an
  integer bound was taken strictly inside its unrounded implied value (the rounding moved
  the activities the row's other columns are measured against). That value carries the
  allowance (below), so most integer bounds taken lie strictly inside it and queue the row
  once more, often for a second `tighten` that finds nothing; a bound rounded outward, to
  the integer it is within the tolerance of, does not. Comparing with the value without
  the allowance would keep the old queues, but can miss a fixed point when E is large.
  **What the propagator promises.** It never excludes a point that the incumbent rule
  admits (§4.1), the rule as `IncumbentRule.admits` computes it in doubles: every column
  within τ + r·|bound| of its bounds, every integer column integral, every row within
  τ·u_i + r·Σ_j |a_ij·x_j| of its sides, a row's sums added term by term in column order.
  Here r = 1e4 units in the last place (`LinearPropagator.roundoff`), and u_i = min(1, the
  largest |a_ij| over the row's stored entries) when that is above 0, else 1. A bound it
  sets holds at every such point, and `.infeasible` says there is none. So every implied
  bound and every test carries the **allowance** of its row: over the stored entries the
  activity in question sums (a column held twice is two entries), with b_j the bound it
  uses for the entry's column, n_i the number of the row's stored entries,
  γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up, and
  S = u_i + Σ |a_ij| over the entries of continuous columns for τ ≥ 0, S = u_i for τ < 0,
  E = τ·S + (3r + γ_i)·|τ|·S + (3r + γ_i)·Σ |a_ij·b_j| + (n_i + 3)·2⁻¹⁰⁷⁴,
  summed upward with the absolute term added last, infinite when a b_j is: the row's own
  tolerance, what the continuous columns may be outside their bounds (for τ ≥ 0), the
  rounding the rule allows on the row and on the columns, the rounding of the rule's own
  sums (γ_i, below r up to about 2·10⁴ entries), and the underflow of its products (the
  absolute term). The τ part is (1 + 3r + γ_i)·τ·S for τ ≥ 0 and (1 − 3r − γ_i)·τ·S for
  τ < 0, computed in that factor form (at τ = −∞ it is −∞, where τ·S + (3r + γ_i)·|τ|·S
  would be NaN): a negative τ admits less, and the factor 1 + 3r + γ_i would make it more
  negative still. At τ = ±0 the τ part is 0, whatever S: the exact τ·S is 0, S being a sum
  of finite coefficients, and only the double S, overflowing (coefficients near 10³⁰⁸),
  would make it 0·∞ = NaN. For τ < 0 the continuous columns have no part in it: their room
  is max(0, τ + r·|b|), as in `propagate`'s crossing test, never the rule's negative
  τ + r·|b|, which narrows a bound as given, while a bound that `tighten` or `setBounds` set
  holds at every admitted point the promise covers, which may lie on it, and the propagator
  does not tell the two apart (with τ·|a_ij| for each continuous entry, the rows `x ≤ 3` and
  `x ≥ 3 − 2e-7` at τ = −1e-7 were `.infeasible` in both orders although x = 2.9999999 is
  admitted: each row's test narrowed by 1e-7 once more the bound the other's `tighten` set);
  where τ + r·|b| is above 0 (a bound as given, |τ| below r·|b|), computed in doubles it is
  at most r·|b| rounded to the nearest double, and the rule's own b − room rounds by up to
  half an ulp of b more: about (r + 2⁻⁵³)·|b| in all, inside two of the three r of the
  magnitude term (one r is the rule's r·Σ, a second the room's r·|b|, and the third takes
  the 2⁻⁵³·|b| of the rounding with room to spare). The rule's products a_ij·x_j
  and its r·Σ can fall below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each, which no relative term
  covers; the absolute term covers the row's n_i products, the slack's two and the entry's
  own. Where E is finite and above about 2⁻¹⁰⁰⁰ in magnitude the term, added last, is less
  than one ulp of it, and the upward rounding moves E to the next double up: at every τ,
  such an E or E′ is the next double above its value without the term. E is +∞, which
  gives no bound and fails no row, when a term is counted infinite (an infinite b_j, a
  coefficient that is not finite, an upward product that overflows), at τ = +∞, when a
  sum of finite terms overflows at a τ above −∞ (S at τ > 0, the magnitude sum at any such
  τ), or when at a finite τ > 0 a product of the τ part overflows (its factor times τ, or
  that times S) or the τ part plus the magnitude part does; at
  τ = −∞ the τ part is −∞, and so is E unless a term is counted (+∞) or the
  magnitude sum overflows too (NaN; at τ = −∞ the rule admits no point of a problem with a
  row); a NaN τ is outside the promise (E is NaN, or +∞ when a term is counted). An E that
  is NaN gives no bound and fails no row. An implied upper bound of column
  k with a finite a_ik > 0 is (ru + E′ − L′)/a_ik, L′ and E′ taken without that one entry
  (a second entry of k stays in both, at the bound the activity uses; γ_i and the absolute
  term still count all n_i entries), the numerator N widened by (2r + γ_i)·|N| for k's own
  term, everything rounded outward; the other three cases are its mirrors, and an entry
  whose coefficient is 0, NaN or infinite offers no bound (PRP-01.2; a row with an
  infinite one is outside the promise already, its Σ |a_ij·x_j| overflowing wherever
  x_j ≠ 0). E′ is taken in constant time per entry, so that one `tighten` stays O(row
  length): E's sums over the row, kept those of the bounds the activities use as bounds
  are set, less the entry's own terms, each subtraction rounded upward (PRP-01.4 bounds
  what that may cost: E′ keeps up to a last place of the sums for each upward step after a
  dominant term, counted by n_i and by the bounds the call changed, and is +∞ where a
  running sum overflows at a τ above −∞, S at τ > 0 or a magnitude sum at any such τ (at
  τ = −∞ such a magnitude sum makes it NaN; at τ ≤ 0 the overflow of S costs nothing); a
  weakening, never a refusal).
  Nothing is clamped and nothing is fixed for a crossing: a bound that passes the column's
  other bound is set as it is, and `propagate` judges the column.
  The initializer reads a finite bound of an integer column as the rule reads it: lower
  ceil(min(l − (τ + r·|l|), l − t)), upper floor(max(u + (τ + r·|u|), u + t)), each
  evaluated in doubles as written (the first in the order of the rule's own column test),
  with t = `Tolerances.integrality` when it is finite and 0 ≤ t < 0.5, the second term left
  out otherwise. A result of 0 is +0; a lower result of −∞ and an upper result of +∞ are
  taken (at τ = +∞ the rule admits every value, and where the reading overflows near the top
  of the range the rule's own test does too); any other result that is not finite (NaN, or
  infinite the other way) keeps the bound as given.
  With t ≥ 1e-6 and |b| below 4·10⁵ this is rule 6 of v0.1 §5.3; the rule's τ + r·|b| is
  the wider from |b| = (t − τ)/r on (about 4.05·10⁵ at t = 1e-6), and from 4.5·10¹¹ it
  passes a whole unit, even for an integral bound. The working bounds the initializer gives
  an integer column are integers or infinite, unless τ is NaN, the given bound is NaN (a
  bound that is not finite is kept as given), or, with t left out, a reading is infinite
  the other way (at τ = −∞, or at a τ so negative that the reading overflows), which keeps
  the bound as given.
  Outside the promise: a point that meets a row's two sides only through terms larger
  than the sides (the sides test of `propagate` protects a point only while
  Σ_j |a_ij·x_j| ≤ |rl| + |ru|); a point at which a row's Σ_j |a_ij·x_j| overflows (the
  rule refuses it since 2026-12-17 where the row has a finite side; before that its slack
  was infinite and the rule admitted it); a column whose lower bound is +∞ or upper bound −∞
  (it has no value, `CompiledLP.boundsCross`; the rule computes ∞ − ∞ there and admits
  every value); a NaN τ (the rule then admits every value of a column and, through a row,
  no point at all, and the measure of a kept continuous point, within the room ρ(bound) of
  `propagate`'s crossing test, has no meaning). A kept continuous point is measured within
  ρ(bound) of each finite bound only: a missing bound (−∞ below, +∞ above) keeps every value, and one
  infinite the wrong way is a crossing and keeps none (at τ = −∞,
  ρ(±∞) = −∞ + ∞ is NaN, and the rule admits a point only in a problem without rows whose
  columns are free).
  (The first rule set had exact implied bounds, an absolute τ in the row test, and two
  clamps for crossings by rounding, one in the column's units and one in the row's. Its
  verdict depended on the order of the rows: with `1e-3·x ≤ 3e-3 − 5e-8` and `x ≥ 3` it was
  `.infeasible` with the first row first and `.consistent` with the second first. It was
  `.infeasible` on `0.50000015 ≤ x ≤ 0.5`, where x = 0.500000075 is admitted, and on a
  column given as [0.3 + 5e-8, 0.3] with the row `1000·x ≤ 300`, where x = 0.3 is.)
- `propagate(workLimit:) -> .consistent | .infeasible(row:) | .limit`: processes the queue.
  Infeasibility is: a row whose minimum activity, rounded outward, is above ru + E rounded
  up, or whose maximum is below rl − E rounded down (E over all its stored entries; that
  rounding keeps `.infeasible` sound; an infinite activity decides nothing); a row whose
  sides contradict each other (a side infinite the wrong way, or
  `rl − ru > 2·τ·u_i + 2r·(|rl| + |ru|) + 2·ulp(max(|rl|, |ru|))`, the last term for the
  rounding of the rule's own `rl − slack` and `ru + slack`; a point is protected from this
  test only while Σ_j |a_ij·x_j| ≤ |rl| + |ru|); a column that is crossed: for a continuous
  column `lower − ρ(lower) > upper + ρ(upper)`, with the room ρ(b) = τ + r·|b| taken as 0
  when it is below 0 (a NaN kept), evaluated in doubles in that order (the rule's two bound
  tests, their room never below 0), for an integer one `lower > upper`, for either
  `lower == +∞` or `upper == −∞`. A continuous column crossed by less is no finding and is
  used as it stands: the incumbent rule admits a value up to ρ(b) outside a bound as given,
  and a bound that `tighten` or `setBounds` set holds at every admitted point the promise
  covers. The room is never negative because a negative τ only narrows the bounds as given
  (for the same reason E's τ part gives the continuous columns no part for τ < 0): with the
  rule's own room, `x ≤ 1` on [0, 10] at τ = −0.5 was reported crossed once `tighten` set
  x ≤ 0.5000000000055518, although x = 0.5 is admitted. So at τ < 0 the test can pass bounds
  that admit no point (given [0, 0.8] at τ = −0.5, where the rule asks 0.5 ≤ x ≤ 0.3), which
  `.consistent` does not claim. This room and E's τ part at τ < 0 weaken each evaluation
  only: at the same working bounds no E, E′, implied bound, row test or crossing test is
  tighter for them; the end state of `propagate` can still differ either way, through the
  thresholds of `tighten` (a bound refused on one path may be taken on the other), which no
  admitted point notices. A row's
  own sides are judged first, before any bound moves: a row with `rl > ru` passes the
  activity test while its columns have room. A row taken from the queue is tested before it
  is tightened. Work is counted in nonzeros visited: the row's
  length for a `tighten`, and the column's length once for each entry of the row whose
  column's bounds changed (a column the row holds twice can count twice). The limit is per
  call. The row named by `.infeasible` is the row that fails or whose `tighten` crossed a
  column, and a later call names the same row; for a column crossed before any row was
  processed it is the first row of the lowest crossed column, `nil` when that column enters
  no row. Rows over half-infinite integer columns can creep by one unit a pass
  (`2x + 2y = −9` with x ≤ 4 and y ≥ −2 has no integer point and no finite fixed point): the
  work limit ends it, or, a million units out, the improvement threshold does (one unit is
  then no longer more than 1e-6·|bound|) and the call ends `.consistent`. Neither is a
  conclusion about the row.
- `setBounds(column:lower:upper:)` and `fix(column:value:)` intersect with the working
  bounds and queue the column's rows. The caller's bounds are a region, not data the rule
  measures: the promise covers the admitted points inside it. Bounds given to an integer
  column are rounded inward with `Tolerances.integrality` (rule 6 of v0.1 §5.3), and kept as
  given when that tolerance is negative, not finite, or 0.5 or more; a continuous column
  whose bounds pass each other is left as given, for `propagate` to judge.
- **Trail.** Every bound change pushes (column, old lower, old upper). `mark()` returns the
  trail height; `undo(to:)` pops back to it, restoring bounds and activities.

**Locks.** `CompiledLP.lockCounts()` gives, for each column, the number of its entries that move
their row's activity toward a finite side when the column is raised (a_ij > 0 with ru finite,
a_ij < 0 with rl finite), and the number that do when it is lowered. That is the number of rows
that raising or lowering it can violate, unless a row holds the column twice. A column with
no lock in a direction can be moved that way without violating a row that holds
(`verification/lean/LockCounts.lean`). Fix-propagate-repair (§8.4) and the dives (§8.6) choose
by them.

It is a value type and deterministic: the same calls give the same bounds. It handles
continuous and integer columns alike; CP-SAT's propagation is separate and unchanged.


# Rows that will call the trail (for the reviewer's question 6)

4762:| PRB-01.2 | `probe(column:value:on:workLimit:) -> ProbeOutcome` on a `LinearPropagator`: `mark`, `fix`, `propagate`; the outcome is `.infeasible`, `.limit`, or the columns changed since the mark with their bounds (from the trail); then `undo(to:)`. | `aProbeLeavesThePropagatorAsItWas`: bounds and activities equal their saved copies with `==`; on `x + y ≤ 1` over binaries the probe x = 1 reports y in [0, 0]. | Fable 5.2 · high | no |
5147:| FPR-01.5 | On `.infeasible`: `undo(to:)`, fix the same column at its other bound and propagate once; if that fails too, `undo`, set `repairMode`, and from then on write values into `assignment` without propagating (§8.4, step 2). | `aDoubleFailureEntersRepairMode`: a model built so that both bounds of one column fail returns `repairMode == true` and a complete assignment inside the original bounds. | Fable 5.2 · high | no |
5180:| HEU-02.1 | `WorkerScratch` gains a `LinearPropagator` built once per worker and a dive counter; `dive` takes a `mark()`, loads the node's `changes` with `setBounds`, and ends with `undo(to:)`. | `aDiveLeavesThePropagatorClean` (filter `DiveTests`): after a dive the propagator's bounds equal the LP's with `==`. | Fable 5.2 · high | no |
