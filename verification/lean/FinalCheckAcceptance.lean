/-
  FinalCheckAcceptance.lean — exact-arithmetic mathematics behind `FinalCheck`
  (SPECIFICATION-v0.2.md §13.4, row DEF-04.9; the repair of findings 1 to 3 of its review: the
  final check must not refuse a healthy answer).

  The judge is the independent checker, `Scripts/miplib/check_solution.py`, which computes in
  fractions: a value `v` (a column, or the activity of a row) passes the lower side `b` when
  `b - v ≤ 1e-6·max(1, |b|)`, the upper side `b` when `v - b ≤ 1e-6·max(1, |b|)`.  The package
  computes in doubles.  Here is what its measure has to leave as a margin so that a point it
  accepts is one the checker accepts, whatever the rounding did, and what that margin costs.

  Everything is over `Rat`; there is no floating point.  What is assumed of doubles stands in
  the hypotheses of each theorem, with `u = 2⁻⁵³`:
  * (M) the standard model: one operation, rounded to nearest, returns its exact result times
    `1 + δ`, `|δ| ≤ u` (Higham, Accuracy and Stability of Numerical Algorithms, §2.2);
  * (S) the standard theorem on sums, with `γ_k = k·u/(1 - k·u)`: `k` numbers summed in any
    order are off by at most `γ_(k-1)` times the sum of their sizes, an inner product of `k`
    terms by at most `γ_k` times the sum of its terms' sizes (Higham, §3.1 and §4.2);
  * (E) what one addition and one product round away is itself a double, so that the compensated
    accumulation is exact before its own last additions
    (`CompensatedRowActivity.lean`, `row_value_is_exact`).
  Underflow breaks (M) and (E) by less than `2⁻¹⁰⁷³` an operation: `tiny` in P2 stands for all of
  it, and may be as large as `1e-13`.

  Map: theorem → what it backs.
  * P1 `margin_covers_the_sum`: the error of a row's compensated sum is of second order.  For a row of
    `t ≤ 2²⁵` entries, `(2·(t + 1)·u)²` times the computed size of its terms is at least four thirds
    of it.  That is the margin of `FinalCheck.isAcceptedByTheChecker`.
  * P2 `accepted_lower`, `accepted_upper`: a side that the package's test accepts (the computed
    miss plus the margin at most `0.999999e-6·max(1, |b|)`, everything rounded) is one that the
    checker accepts.  `accepted_column_lower`, `accepted_column_upper`: the same for a column, whose
    value is a double and needs no margin.
  * P3 `room_is_enough_lower`, `room_is_enough_upper`: the price.  A side that the checker accepts
    with two margins and two millionths of its limit to spare is accepted.  The margin is a millionth
    of the limit where the terms of a row of 10 entries have the size `1.7e17·max(1, |b|)`, of a row
    of 1,000 entries `2e13·max(1, |b|)`.
  * P4 `plain_sum_is_never_refused`: the objective.  A reported plain sum of `n` products and a
    constant and the compensated sum of the same are at most `(n + 4)·u` times the computed size
    of their terms apart, `n < 2²⁵`.  Backs the limit of `FinalCheck.refusal`.
  * Refuted claims, each a test that accepts what the checker refuses:
    R1 `without_a_factor_a_bound_is_weaker` (the limit `1e-6` itself, in doubles: a column a hair
    outside it), R2 `the_plain_sum_is_no_measure` (a row whose terms cancel, measured by its plain
    sum), R3 `the_compensated_sum_needs_its_margin` (the same with terms of 2¹²⁰, by its compensated sum).

  Core Lean only (no Mathlib).  Check with:  lean FinalCheckAcceptance.lean
-/

namespace FinalCheckAcceptance

/-- `qabs q` is `|q|` (as in RayCheck.lean). -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_bounds {q r : Rat} (h : qabs q ≤ r) : -r ≤ q ∧ q ≤ r := by
  unfold qabs at h; grind

theorem le_qabs (q : Rat) : q ≤ qabs q ∧ -q ≤ qabs q ∧ 0 ≤ qabs q := by
  unfold qabs; grind

theorem qabs_le {q r : Rat} (h1 : -r ≤ q) (h2 : q ≤ r) : qabs q ≤ r := by
  unfold qabs; grind

/-- The unit of rounding of a double, `u = 2⁻⁵³`. -/
def u : Rat := 1 / 9007199254740992

/-! ## P1: the margin covers the error of the sum -/

/-- `γ = x/(1 - x)` is at most `2·x` where `x` is at most one half. -/
theorem gamma_le (x g : Rat) (hx : 0 ≤ x) (hx' : x ≤ 1 / 2) (hg : g * (1 - x) = x) :
    0 ≤ g ∧ g ≤ 2 * x := by
  have hg0 : 0 ≤ g := by
    by_cases h : 0 ≤ g
    · exact h
    · have h1 : 0 ≤ (-g) * ((1 - x) - 1 / 2) := Rat.mul_nonneg (by grind) (by grind)
      grind
  have h2 : 0 ≤ g * (1 / 2 - x) := Rat.mul_nonneg hg0 (by grind)
  grind

/-- **P1.** A row of `t` entries, `x = t·u ≤ 2⁻²⁸` (`t ≤ 2²⁵`).  `v` is the exact activity, `size`
the exact sum of the sizes of its terms, `high + low = v` the exact accumulation (E), `kept` the sum
of the sizes of the `2·t` numbers that `low` adds up (what each product and each addition rounded
away), `low'` that sum as computed, `size'` the size as computed.  The margin, `(2·(t + 1)·u)²·size'`
with its own rounding, is at least four thirds of the error that `high + low'` still has. -/
theorem margin_covers_the_sum
    (x g1 g2 v size size' high low low' kept margin : Rat)
    (hx : 0 ≤ x) (hx' : x ≤ 1 / 268435456)
    (hg1 : g1 * (1 - x) = x) (hg2 : g2 * (1 - 2 * x) = 2 * x)
    (hsize0 : 0 ≤ size) (hexact : high + low = v)
    -- each product rounds away at most `u` of it, each addition at most `u` of a computed partial sum
    (hkept0 : 0 ≤ kept) (hkept : kept ≤ (x + u) * ((1 + g1) * size))
    (hlow : qabs (low' - low) ≤ g2 * kept)      -- (S) on the `2·t` kept numbers
    (hsize' : (1 - g1) * size ≤ size')          -- (S) on the sizes
    (hmargin : (2 * (x + u)) * (2 * (x + u)) * size' * (1 - 3 * u) ≤ margin) :
    4 / 3 * qabs ((high + low') - v) ≤ margin := by
  have ⟨g10, g1x⟩ := gamma_le x g1 hx (by grind) hg1
  have ⟨g20, g2x⟩ := gamma_le (2 * x) g2 (by grind) (by grind) hg2
  have u0 : 0 < u ∧ u ≤ 1 / 1000 := by unfold u; grind
  have y0 : 0 ≤ x + u := by grind
  -- `γ_(2t) ≤ 2.001·x`
  have g2' : g2 ≤ 2001 / 1000 * x := by
    have a : 0 ≤ g2 * (1 / 268435456 - x) := Rat.mul_nonneg g20 (by grind)
    grind
  have ys : 0 ≤ (x + u) * size := Rat.mul_nonneg y0 hsize0
  have k1 : kept ≤ 1001 / 1000 * ((x + u) * size) := by
    have a : 0 ≤ (1 / 1000 - g1) * ((x + u) * size) := Rat.mul_nonneg (by grind) ys
    grind
  have q0 : 0 ≤ (x + u) * ((x + u) * size) := Rat.mul_nonneg y0 ys
  have k2 : g2 * kept ≤ 21 / 10 * ((x + u) * ((x + u) * size)) := by
    have a : 0 ≤ (2001 / 1000 * x - g2) * kept := Rat.mul_nonneg (by grind) hkept0
    have b : 0 ≤ x * (1001 / 1000 * ((x + u) * size) - kept) := Rat.mul_nonneg hx (by grind)
    have c : 0 ≤ u * ((x + u) * size) := Rat.mul_nonneg (by grind) ys
    grind
  have s1 : 999 / 1000 * size ≤ size' := by
    have a : 0 ≤ (1 / 1000 - g1) * size := Rat.mul_nonneg (by grind) hsize0
    grind
  have yy : 0 ≤ (x + u) * (x + u) := Rat.mul_nonneg y0 y0
  have m1 : 39 / 10 * ((x + u) * ((x + u) * size)) ≤ margin := by
    have a : 0 ≤ ((x + u) * (x + u)) * (size' - 999 / 1000 * size) := Rat.mul_nonneg yy (by grind)
    have b : 0 ≤ (1 / 100 - 3 * u) * (((x + u) * (x + u)) * size') :=
      Rat.mul_nonneg (by unfold u; grind) (Rat.mul_nonneg yy (by grind))
    grind
  have ⟨l1, l2⟩ := qabs_bounds hlow
  have e : qabs ((high + low') - v) ≤ g2 * kept := qabs_le (by grind) (by grind)
  grind

/-! ## P2: what the package's test accepts, the checker accepts -/

/-- **P2, a lower side.** `b` the side, `big = max(1, |b|)` (all that is used of it: `1 ≤ big`,
`|b| ≤ big`), `v` the exact activity, `z` the exact sum of the two doubles of the compensated sum, `v'`
that sum rounded once, `margin` the margin of P1.  `miss` is `b - v'` as computed, `total` is
`miss + margin` as computed, `limit` is `τ·big` as computed, `τ` the double next to `0.999999e-6` (it is
below it).  If `total ≤ limit`, the exact miss is at most the checker's limit. -/
theorem accepted_lower
    (b v z v' big margin tiny miss total limit : Rat)
    (hbig : 1 ≤ big) (hb : qabs b ≤ big) (hmargin0 : 0 ≤ margin)
    (hz : 4 / 3 * qabs (z - v) ≤ margin + tiny)
    (htiny : tiny ≤ 1 / 10000000000000 * big)
    (hv : qabs (v' - z) ≤ u * qabs z)
    (hmiss : qabs (miss - (b - v')) ≤ u * qabs (b - v'))
    (htotal : qabs (total - (miss + margin)) ≤ u * qabs (miss + margin))
    (hlimit : limit ≤ 999999 / 1000000000000 * (1 + 3 * u) * big)
    (haccepted : total ≤ limit) :
    b - v ≤ 1 / 1000000 * big := by
  have ⟨m1, m2⟩ := qabs_bounds hmiss
  have ⟨t1, t2⟩ := qabs_bounds htotal
  have ⟨w1, w2⟩ := qabs_bounds hv
  have ⟨e1, e2, _⟩ := le_qabs (z - v)
  have hbn := le_qabs b
  have hzz : qabs z ≤ (1 + 2 * u) * (qabs b + qabs (b - v')) := by
    have : qabs z ≤ qabs b + qabs (b - v') + u * qabs z := by
      have h := le_qabs (b - v')
      exact qabs_le (by grind) (by grind)
    have h0 := le_qabs (b - v')
    unfold u at *; grind
  -- `miss + margin` is at most `limit·(1 + 2u)` where it is positive, and at most 0 otherwise
  have c1 : miss + margin ≤ 999999 / 1000000000000 * (1 + 3 * u) * big * (1 + 2 * u) := by
    by_cases h : 0 ≤ miss + margin
    · have : qabs (miss + margin) = miss + margin := by unfold qabs; grind
      unfold u at *; grind
    · unfold u at *; grind
  by_cases h : 0 ≤ b - v'
  · have : qabs (b - v') = b - v' := by unfold qabs; grind
    unfold u at *; grind
  · have : qabs (b - v') = -(b - v') := by unfold qabs; grind
    unfold u at *; grind

/-- **P2, an upper side**, by the same argument. -/
theorem accepted_upper
    (b v z v' big margin tiny miss total limit : Rat)
    (hbig : 1 ≤ big) (hb : qabs b ≤ big) (hmargin0 : 0 ≤ margin)
    (hz : 4 / 3 * qabs (z - v) ≤ margin + tiny)
    (htiny : tiny ≤ 1 / 10000000000000 * big)
    (hv : qabs (v' - z) ≤ u * qabs z)
    (hmiss : qabs (miss - (v' - b)) ≤ u * qabs (v' - b))
    (htotal : qabs (total - (miss + margin)) ≤ u * qabs (miss + margin))
    (hlimit : limit ≤ 999999 / 1000000000000 * (1 + 3 * u) * big)
    (haccepted : total ≤ limit) :
    v - b ≤ 1 / 1000000 * big := by
  have h := accepted_lower (-b) (-v) (-z) (-v') big margin tiny miss total limit hbig
    (by unfold qabs at *; grind) hmargin0 (by unfold qabs at *; grind) htiny
    (by unfold qabs at *; grind) (by unfold qabs at *; grind) htotal hlimit haccepted
  grind

/-- **P2 for a column.** Its value is a double: no error of a sum, no margin, and the test is
`miss ≤ limit`. -/
theorem accepted_column_lower (b v big miss limit : Rat)
    (hbig : 1 ≤ big) (hmiss : qabs (miss - (b - v)) ≤ u * qabs (b - v))
    (hlimit : limit ≤ 999999 / 1000000000000 * (1 + 3 * u) * big) (haccepted : miss ≤ limit) :
    b - v ≤ 1 / 1000000 * big := by
  have ⟨m1, m2⟩ := qabs_bounds hmiss
  by_cases h : 0 ≤ b - v
  · have : qabs (b - v) = b - v := by unfold qabs; grind
    unfold u at *; grind
  · grind

theorem accepted_column_upper (b v big miss limit : Rat)
    (hbig : 1 ≤ big) (hmiss : qabs (miss - (v - b)) ≤ u * qabs (v - b))
    (hlimit : limit ≤ 999999 / 1000000000000 * (1 + 3 * u) * big) (haccepted : miss ≤ limit) :
    v - b ≤ 1 / 1000000 * big := by
  have h := accepted_column_lower (-b) (-v) big miss limit hbig
    (by unfold qabs at *; grind) hlimit haccepted
  grind

/-! ## P3: what the margin costs -/

/-- **P3, a lower side.** A side that the checker accepts with two margins and two millionths of
its limit to spare is accepted by the package's test. -/
theorem room_is_enough_lower
    (b v z v' big margin miss total limit : Rat)
    (hbig : 1 ≤ big) (hb : qabs b ≤ big)
    (hz : 4 / 3 * qabs (z - v) ≤ margin)
    (hv : qabs (v' - z) ≤ u * qabs z)
    (hmiss : qabs (miss - (b - v')) ≤ u * qabs (b - v'))
    (htotal : qabs (total - (miss + margin)) ≤ u * qabs (miss + margin))
    (hlimit : 999999 / 1000000000000 * (1 - 3 * u) * big ≤ limit)
    (hroom : b - v + 2 * margin ≤ (1 - 2 / 1000000) * (1 / 1000000 * big)) :
    total ≤ limit := by
  have ⟨m1, m2⟩ := qabs_bounds hmiss
  have ⟨t1, t2⟩ := qabs_bounds htotal
  have ⟨w1, w2⟩ := qabs_bounds hv
  have ⟨e1, e2, _⟩ := le_qabs (z - v)
  have hbn := le_qabs b
  have hd := le_qabs (b - v')
  have hzz : qabs z ≤ (1 + 2 * u) * (qabs b + qabs (b - v')) := by
    have : qabs z ≤ qabs b + qabs (b - v') + u * qabs z := qabs_le (by grind) (by grind)
    unfold u at *; grind
  by_cases h : 0 ≤ miss + margin
  · have : qabs (miss + margin) = miss + margin := by unfold qabs; grind
    by_cases k : 0 ≤ b - v'
    · have : qabs (b - v') = b - v' := by unfold qabs; grind
      unfold u at *; grind
    · have : qabs (b - v') = -(b - v') := by unfold qabs; grind
      unfold u at *; grind
  · have : qabs (miss + margin) = -(miss + margin) := by unfold qabs; grind
    unfold u at *; grind

/-- **P3, an upper side.** -/
theorem room_is_enough_upper
    (b v z v' big margin miss total limit : Rat)
    (hbig : 1 ≤ big) (hb : qabs b ≤ big)
    (hz : 4 / 3 * qabs (z - v) ≤ margin)
    (hv : qabs (v' - z) ≤ u * qabs z)
    (hmiss : qabs (miss - (v' - b)) ≤ u * qabs (v' - b))
    (htotal : qabs (total - (miss + margin)) ≤ u * qabs (miss + margin))
    (hlimit : 999999 / 1000000000000 * (1 - 3 * u) * big ≤ limit)
    (hroom : v - b + 2 * margin ≤ (1 - 2 / 1000000) * (1 / 1000000 * big)) :
    total ≤ limit :=
  room_is_enough_lower (-b) (-v) (-z) (-v') big margin miss total limit hbig
    (by unfold qabs at *; grind) (by unfold qabs at *; grind) (by unfold qabs at *; grind)
    (by unfold qabs at *; grind) htotal hlimit (by grind)

/-! ## P4: the objective -/

/-- **P4.** `n` products and a constant, `x = (n + 1)·u ≤ 2⁻²⁸` (`n < 2²⁵`).  `s` is the exact
objective, `size` the exact sum of the sizes of its `n + 1` terms, `plain` the objective an answer
reports, summed in doubles in any order (S), `comp` the compensated sum: its products are rounded
(`u·size`), its last addition too (`u·(1 + u)·size`), and what its own correction loses is of second
order, `γ_n²·size` with `γ_n ≤ g` (Ogita, Rump and Oishi, Accurate sum and dot product, 2005;
Neumaier's sum is that one).  Then the two are at most `(n + 4)·u` times the *computed* size apart,
that product rounded as well: a plain sum is never refused for its rounding. -/
theorem plain_sum_is_never_refused
    (x g s size size' plain comp limit : Rat)
    (hx : u ≤ x) (hx' : x ≤ 1 / 268435456) (hg : g * (1 - x) = x)
    (hsize0 : 0 ≤ size)
    (hplain : qabs (plain - s) ≤ g * size)
    (hcomp : qabs (comp - s) ≤ (2 * u + 2 * u * u + (1 + u) * (g * g)) * size)
    (hsize' : (1 - g) * size ≤ size')
    (hlimit : (x + 3 * u) * size' * (1 - 2 * u) ≤ limit) :
    qabs (comp - plain) ≤ limit := by
  have x0 : 0 ≤ x := by unfold u at hx; grind
  have ⟨g0, g1⟩ := gamma_le x g x0 (by grind) hg
  have ⟨p1, p2⟩ := qabs_bounds hplain
  have ⟨c1, c2⟩ := qabs_bounds hcomp
  -- `x·g ≤ 2·x² ≤ 2⁻⁵⁵`, and `g² ≤ 4·x² ≤ 2⁻⁵⁴`
  have xx : x * x ≤ 1 / 72057594037927936 := by
    have a : 0 ≤ x * (1 / 268435456 - x) := Rat.mul_nonneg x0 (by grind)
    grind
  have xg : x * g ≤ 2 / 72057594037927936 := by
    have a : 0 ≤ x * (2 * x - g) := Rat.mul_nonneg x0 (by grind)
    grind
  -- `g = x + x·g`: the first-order part and what is of second order
  have gx : g = x + x * g := by grind
  have gg : g * g ≤ 1 / 72057594037927936 * (1 + 1 / 1000) := by
    have a : g * g = x * x + 2 * (x * (x * g)) + (x * g) * (x * g) := by
      have : g * g = (x + x * g) * (x + x * g) := by rw [← gx]
      grind
    have xg0 : 0 ≤ x * g := Rat.mul_nonneg x0 g0
    have b : 0 ≤ (1 / 268435456 - x) * (x * g) := Rat.mul_nonneg (by grind) xg0
    have c : 0 ≤ (2 / 72057594037927936 - x * g) * (x * g) := Rat.mul_nonneg (by grind) xg0
    grind
  -- the two distances add up to less than the limit
  have dist : qabs (comp - plain) ≤
      (g + 2 * u + 2 * u * u + (1 + u) * (g * g)) * size := qabs_le (by grind) (by grind)
  have low : (x + 3 * u) * ((1 - g) * size) * (1 - 2 * u) ≤ limit := by
    have a : 0 ≤ (x + 3 * u) * (1 - 2 * u) * (size' - (1 - g) * size) :=
      Rat.mul_nonneg (Rat.mul_nonneg (by unfold u; grind) (by unfold u; grind)) (by grind)
    grind
  have coef : g + 2 * u + 2 * u * u + (1 + u) * (g * g)
      ≤ (x + 3 * u) * (1 - g) * (1 - 2 * u) := by
    unfold u at *
    grind
  have fin : 0 ≤ ((x + 3 * u) * (1 - g) * (1 - 2 * u)
      - (g + 2 * u + 2 * u * u + (1 + u) * (g * g))) * size := Rat.mul_nonneg (by grind) hsize0
  grind

/-! ## The refuted claims -/

/-- `q` rounded to nearest where the last place of a double is `place`. -/
def nearest (place q : Rat) : Rat := ((q / place + 1 / 2).floor : Rat) * place

/-- **R1 (refuted: with the limit `1e-6` itself the test is as strict as the checker's).**  The bound
`b = 1e-22` and the value `v = -1e-6`, both as doubles.  Their difference rounds to the double
next to `1e-6` (`miss`; the rounding is one of (M)), which is the limit as computed: accepted.  The exact
miss is above `1e-6` (by 5.5e-23).  With the factor `0.999999` it is refused. -/
theorem without_a_factor_a_bound_is_weaker :
    let b : Rat := 4253529586511731 / 42535295865117307932921825928971026432
    let v : Rat := -(4722366482869645 / 4722366482869645213696)
    let miss : Rat := 4722366482869645 / 4722366482869645213696
    let limit : Rat := 4722366482869645 / 4722366482869645213696
    qabs (miss - (b - v)) ≤ u * qabs (b - v) ∧ limit ≤ 1 / 1000000 ∧
    miss ≤ limit ∧ ¬ (b - v ≤ 1 / 1000000) ∧ ¬ (miss ≤ 999999 / 1000000000000) := by
  decide +kernel

/-- **R2 (refuted: the plain sum measures a row well enough).**  The row
`1e12·x₀ + 0.1·x₁ - 1e12·x₂ ≤ 819/8192` at `(1, 1, 1)`, `0.1` as a double.  The plain sum (one addition is
rounded, where the last place is `2⁻¹³`) gives `819/8192`, no miss at all; the exact activity is `0.1` and
misses the side by 24 times the checker's limit of `1e-6`.  The compensated sum keeps what the addition
rounded away and gives `0.1`. -/
theorem the_plain_sum_is_no_measure :
    let tenth : Rat := 3602879701896397 / 36028797018963968
    let side : Rat := 819 / 8192
    let high : Rat := nearest (1 / 8192) (1000000000000 + tenth)
    let low : Rat := (1000000000000 + tenth) - high
    let plain : Rat := high - 1000000000000
    let exact : Rat := 1000000000000 * 1 + tenth * 1 - 1000000000000 * 1
    plain - side = 0 ∧ 24 * (1 / 1000000) < exact - side ∧ plain + low = exact := by
  decide +kernel

/-- **R3 (refuted: the compensated sum needs no margin).**  The row
`2¹²⁰·x₀ + 2⁶⁰·x₁ + x₂/4 - 2¹²⁰·x₃ - 2⁶⁰·x₄ ≤ 0` at ones.  The sum keeps the `2⁶⁰` that the first addition
rounds away; the quarter that the second rounds away is lost beside it (the last place at `2⁶⁰` is `2⁸`).
The compensated sum is `0`, the exact activity `1/4`.  With the margin `(2·6·u)²·size` the row is
refused. -/
theorem the_compensated_sum_needs_its_margin :
    let a : Rat := 2 ^ 120
    let b : Rat := 2 ^ 60
    let c : Rat := 1 / 4
    let high₂ : Rat := nearest (2 ^ 68) (a + b)
    let low₂ : Rat := (a + b) - high₂
    let high₃ : Rat := nearest (2 ^ 68) (high₂ + c)
    let low₃ : Rat := nearest (2 ^ 8) (low₂ + ((high₂ + c) - high₃))
    let value : Rat := (high₃ - a - b) + low₃
    let exact : Rat := a + b + c - a - b
    let margin : Rat := (2 * 6 * u) * (2 * 6 * u) * (a + b + c + a + b)
    value = 0 ∧ exact = 1 / 4 ∧ ¬ (value + margin ≤ 999999 / 1000000000000) := by
  decide +kernel

end FinalCheckAcceptance

#print axioms FinalCheckAcceptance.margin_covers_the_sum
#print axioms FinalCheckAcceptance.accepted_lower
#print axioms FinalCheckAcceptance.accepted_upper
#print axioms FinalCheckAcceptance.accepted_column_lower
#print axioms FinalCheckAcceptance.accepted_column_upper
#print axioms FinalCheckAcceptance.room_is_enough_lower
#print axioms FinalCheckAcceptance.room_is_enough_upper
#print axioms FinalCheckAcceptance.plain_sum_is_never_refused
#print axioms FinalCheckAcceptance.without_a_factor_a_bound_is_weaker
#print axioms FinalCheckAcceptance.the_plain_sum_is_no_measure
#print axioms FinalCheckAcceptance.the_compensated_sum_needs_its_margin
