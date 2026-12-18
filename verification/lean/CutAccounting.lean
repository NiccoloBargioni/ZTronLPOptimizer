/-
  CutAccounting.lean — exact-arithmetic mathematics behind the accounting of a Gomory row and
  the cleaning of cuts (SPECIFICATION-v0.2.md §6.5 steps 1–3 and §6.7; rows CUT-05.7, 05.9,
  05.11 to 05.14 and 05.16).

  Everything is over `Rat` (and `Int`/`Nat` where integrality is meant).  Core Lean only (no
  Mathlib).  Check with:  lean verification/lean/CutAccounting.lean
  Concrete numbers are checked by `decide +kernel` (the kernel evaluates the rational
  arithmetic; no `native_decide`, no extra axiom).

  What is modelled.
  * A1: the Swift loop that sums Σ x_i·y_i as `(high, low, error)`.  Rounding is NEVER a
    tolerance: every rounded result (`p = fl(x·y)`, `sum`, `g`, `tail`, the new `error`) is an
    arbitrary rational given per step (`Step`), so `fl` is any function and may differ at each
    use.  The remainders `e`, `lost1`, `lost2` are DEFINED as the exact differences.
  * A2: a row's activity bounds over column bounds that may be infinite (`Option Rat`).
  * A3: a Gomory cut Σ γ_j·t_j ≥ r with terms dropped (against a range) or raised.
  * A4: a stored cut Σ a_j·x_j ≥ L whose small coefficients are dropped or raised.
  * A5: the three scenarios of the prototype (`handoff/cut-redesign/proto2.py`), exactly.

  What is ASSUMED about doubles (hypotheses, not proved here).
  * Two-sum is exact: `e = (high + p) − fl(high + p)`, `lost1`, `lost2` and the final
    `lowFinal = (high + low) − fl(high + low)` are the exact differences (no overflow).
  * The FMA remainder: |x·y − p − r| ≤ u, with u = 0 for a certified product and u = 2^-1074
    otherwise (taken as a per-term datum; nothing about it is used except this bound).
  * Every addition into `error` rounds upward (only `error' ≥ error + |lost1| + |lost2| + u`
    is used; `upward_chain` shows three upward-rounded additions give it).
  * Negation is exact (β's products are fed as entry·(−bound) and low·(−bound)).

  Map: theorem → what it says.
  A1
  * `step_invariant` — one step keeps |S − (high + low)| ≤ error (S the exact sum so far).
  * `run_invariant` — the same over any list, from any state where it holds.
  * `A1b_every_prefix` — A1b: from (0, 0, 0), at every prefix, |Σ_{so far} x·y − (high + low)| ≤ error.
  * `A1_entry` — A1: for any `value` (= fl(high + low)) and `lowFinal = (high + low) − value`,
    Σ x·y = value + lowFinal + θ with |θ| ≤ error.
  * `upward_chain`, `stepOf_ok` — the per-step data model covers rounding FUNCTIONS and any upward
    rounding of the three error additions.
  * `A1c_beta` — A1c (corollary of A1 on the list of 2N products entry·(−bound), low·(−bound)):
    |−Σ (entry_j + low_j)·bound_j − (high + low)| ≤ error.
  * `A1d_beta_exact_entries` — ADDED (the δ of §6.5 step 2): if the exact entry α_j has
    |α_j − (entry_j + low_j)| ≤ err_j, then |−Σ α_j·bound_j − (high + low)| ≤ error + Σ err_j·|bound_j|.
  A2
  * `A2_minAct_le`, `A2_le_maxAct` — A2: when defined, minAct ≤ Σ a_j·x_j ≤ maxAct in the box.
  * `A2b_lower`, `A2b_upper` — A2b: max(rl, B) ≤ s ≤ min(ru, T) for B ≤ minAct, T ≥ maxAct, each
    side read when present (`lowerSide`, `upperSide`).
  A3 (the term j is the list `pre ++ (γ_j, t_j) :: post`; Σ_{i≠j} is the sum over `pre ++ post`)
  * `A3a_drop`, `A3a_drop_any` — A3a (needs only γ_j ≥ 0 and t_j ≤ R_j).
  * `A3b_raise` — A3b (needs only φ ≥ γ_j and t_j ≥ 0).
  * `A3c_drop_cost`, `A3c_raise_cost` — A3c: the exact violations v − γ_j·(R_j − t*_j) and
    v − (φ − γ_j)·t*_j.
  * `A3d_many`, `A3d_many_any` — A3d: any mix of keep / drop / raise.
  * `A3e_spread`, `A3e_spread_2e6` — A3e: G/γ ≤ 1/c; with c = 2e-6 (as the exact 2/10^6), 5e5.
  * `A3e_largest_unchanged` — A3e: raising (or dropping) terms below the floor c·G leaves G the
    largest γ.  Proved for c ≤ 1 (the task said c < 1: a weaker hypothesis, so a stronger theorem).
  * `A3f_trivial` — A3f: γ ≥ 0, t ≥ 0, r ≤ 0 ⇒ Σ γ·t ≥ r.
  A4 (same list convention, pairs (a_j, x_j))
  * `A4a_drop_pos`, `A4a_drop_neg` — A4a.
  * `A4b_raise_pos`, `A4b_raise_neg` — A4b.
  * `A4c_drop_pos`, `A4c_drop_neg`, `A4c_raise_pos`, `A4c_raise_neg` — A4c: the four exact costs.
  * `A4d_cleaned` — A4d: any number of coefficients moved (`Move.up a' l`: a' ≥ a about a lower
    bound; `Move.down a' u`: a' ≤ a about an upper bound; drops are a' = 0) — the cleaned cut
    holds with right-hand side L + Σ shift, and with any L' below it, at every point where the
    cut before cleaning and the named bounds hold.
  * `A4d_covers_A4ab` — the four cleanings of A4a/A4b are such moves, with their right-hand sides.
  A5 (γ by `gammaInt`, `gammaCont`; entries α_j = ρᵀ·a_j and β computed by `dotL`, `betaOf`)
  * S1: `S1_entries`, `S1_beta`, `S1_gammas`, `S1_gammas_close` — α, β, f0 and the γ's, exactly
    and within the stated distances.  `S1_feasible_iff`, `S1_points`, `S1_count` — the feasible
    integer points are exactly 13, listed.  `S1_cut_valid` — the whole row's cut holds at each.
    `S1_plain_violated` — the plain formula without x1 is violated by exactly 1/10^6 at a
    feasible point.  `S1_small_term`, `S1_after_drop(_valid)`, `S1_least_slack`, `S1_lp_point` —
    the small term, its costs, the drop, the cut after it, its least slack and the LP point.
  * S2: `S2_entries`, `S2_W1e9`, `S2_W1e15`, `S2_W1e12` — as stated.
  * S3: `S3_entries`, `S3_beta`, `S3_gammas`; `S3_gap_K32` — as stated (exactly 1/12582913).
    **REFUTED: `S3_gap_K40_refuted`** — at K = 2^40 the violation is exactly 1/49153 =
    2.0345e-5, which is NOT within 1e-2 relative of 2.0e-5 (it is 1.72 % above).  Nearest true
    statement `S3_gap_K40_corrected`: within 1e-2 relative of 2.03e-5, and within 2e-2 relative
    of 2.0e-5.  `S3_whole_row_K32`, `S3_whole_row_K40` — the whole row's cut, and the cut with
    x1's coefficient raised to 4e-6, hold at every point of the grid (proved by enumeration of
    the 121 grid points; `S3_grid_count`: 21 of them are feasible, so it is not vacuous).
-/

namespace CutAccounting

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by unfold qabs; split <;> grind
theorem le_qabs (q : Rat) : q ≤ qabs q := by unfold qabs; split <;> grind
theorem neg_le_qabs (q : Rat) : -q ≤ qabs q := by unfold qabs; split <;> grind
theorem qabs_le {q e : Rat} (h1 : q ≤ e) (h2 : -q ≤ e) : qabs q ≤ e := by
  unfold qabs; split <;> grind
theorem qabs_le_iff (q e : Rat) : qabs q ≤ e ↔ (q ≤ e ∧ -q ≤ e) := by
  unfold qabs; split <;> grind
theorem qabs_add_le (a b : Rat) : qabs (a + b) ≤ qabs a + qabs b := by
  unfold qabs; split <;> split <;> split <;> grind
theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by unfold qabs; split <;> grind
theorem qabs_of_neg {q : Rat} (h : q < 0) : qabs q = -q := by unfold qabs; split <;> grind

/-- `|d| ≤ E` gives `|d·b| ≤ E·|b|`. -/
theorem qabs_mul_le {d E : Rat} (b : Rat) (h : qabs d ≤ E) : qabs (d * b) ≤ E * qabs b := by
  rw [qabs_le_iff] at h
  by_cases hb : 0 ≤ b
  · rw [qabs_of_nonneg hb]
    have h1 := Rat.mul_le_mul_of_nonneg_right h.1 hb
    have h2 := Rat.mul_le_mul_of_nonneg_right h.2 hb
    apply qabs_le <;> grind
  · have hb' : 0 ≤ -b := by grind
    rw [qabs_of_neg (q := b) (by grind)]
    have h1 := Rat.mul_le_mul_of_nonneg_right h.1 hb'
    have h2 := Rat.mul_le_mul_of_nonneg_right h.2 hb'
    apply qabs_le <;> grind

/-! ## A1: second-order accounting of a dot product -/

/-- The loop's state `(high, low, error)`. -/
structure Acc where
  high : Rat
  low : Rat
  error : Rat

def Acc.zero : Acc := ⟨0, 0, 0⟩

/-- One product of the sum, with every rounded result of its step as a DATUM (so each `fl` is
an arbitrary function, possibly different at each use; `stepOf` below builds a step from
functions and shows it is an instance).
* `x`, `y` the factors; `p` = fl(x·y); `r` the computed remainder (one FMA); `u` the bound on
  its error (0 when certified, 2^-1074 otherwise; any rational);
* `s` = fl(high + p); `g` = fl(e + r); `t` = fl(low + g) (the `tail`);
* `err` the new error as computed (rounded upward: only `≥` is asked of it, in `StepOK`). -/
structure Step where
  x : Rat
  y : Rat
  p : Rat
  r : Rat
  u : Rat
  s : Rat
  g : Rat
  t : Rat
  err : Rat

/-- `e = (high + p) − sum`: the two-sum remainder, exact (hypothesis of doubles). -/
def eSum (a : Acc) (k : Step) : Rat := a.high + k.p - k.s
/-- `lost1 = (e + r) − g`, measured exactly by a two-sum. -/
def lost1 (a : Acc) (k : Step) : Rat := eSum a k + k.r - k.g
/-- `lost2 = (low + g) − tail`, measured exactly by a two-sum. -/
def lost2 (a : Acc) (k : Step) : Rat := a.low + k.g - k.t
/-- `high' = sum`, `low' = tail`, `error' = err`. -/
def next (_a : Acc) (k : Step) : Acc := ⟨k.s, k.t, k.err⟩

/-- The two hypotheses of a step: the computed remainder is within `u` of the exact one, and the
new error is at least `error + |lost1| + |lost2| + u`. -/
def StepOK (a : Acc) (k : Step) : Prop :=
  qabs (k.x * k.y - k.p - k.r) ≤ k.u ∧
  a.error + qabs (lost1 a k) + qabs (lost2 a k) + k.u ≤ k.err

/-- The loop over a list of products. -/
def run : Acc → List Step → Acc
  | a, [] => a
  | a, k :: ks => run (next a k) ks

/-- Every step of the list satisfies `StepOK` in the state it is applied to. -/
def Trace : Acc → List Step → Prop
  | _, [] => True
  | a, k :: ks => StepOK a k ∧ Trace (next a k) ks

/-- The exact `Σ x_i·y_i`. -/
def exactSum : List Step → Rat
  | [] => 0
  | k :: ks => k.x * k.y + exactSum ks

theorem step_identity (S : Rat) (a : Acc) (k : Step) :
    S + k.x * k.y - ((next a k).high + (next a k).low)
      = (S - (a.high + a.low)) + (k.x * k.y - k.p - k.r) + lost1 a k + lost2 a k := by
  simp only [next, lost1, lost2, eSum]
  grind

theorem step_invariant (S : Rat) (a : Acc) (k : Step)
    (hinv : qabs (S - (a.high + a.low)) ≤ a.error) (hk : StepOK a k) :
    qabs (S + k.x * k.y - ((next a k).high + (next a k).low)) ≤ (next a k).error := by
  rw [step_identity]
  have t1 := qabs_add_le ((S - (a.high + a.low)) + (k.x * k.y - k.p - k.r) + lost1 a k) (lost2 a k)
  have t2 := qabs_add_le ((S - (a.high + a.low)) + (k.x * k.y - k.p - k.r)) (lost1 a k)
  have t3 := qabs_add_le (S - (a.high + a.low)) (k.x * k.y - k.p - k.r)
  have hn : (next a k).error = k.err := rfl
  rw [hn]
  unfold StepOK at hk
  grind

theorem run_invariant : ∀ (ks : List Step) (a : Acc) (S : Rat),
    qabs (S - (a.high + a.low)) ≤ a.error → Trace a ks →
    qabs (S + exactSum ks - ((run a ks).high + (run a ks).low)) ≤ (run a ks).error
  | [], a, S, h, _ => by simp only [exactSum, run]; grind
  | k :: ks, a, S, h, ht => by
    simp only [exactSum, run]
    have h1 := step_invariant S a k h ht.1
    have h2 := run_invariant ks (next a k) (S + k.x * k.y) h1 ht.2
    grind

theorem qabs_zero : qabs 0 = 0 := by unfold qabs; grind

theorem start_ok (S : Rat) (hS : S = 0) : qabs (S - (Acc.zero.high + Acc.zero.low)) ≤ Acc.zero.error := by
  subst hS
  simp only [Acc.zero]
  unfold qabs; grind

theorem trace_take : ∀ (ks : List Step) (a : Acc) (n : Nat), Trace a ks → Trace a (ks.take n)
  | [], _, n, _ => by simp [Trace]
  | _ :: _, _, 0, _ => by simp [Trace]
  | k :: ks, a, n + 1, h => by
    simp only [List.take_succ_cons, Trace]
    exact ⟨h.1, trace_take ks (next a k) n h.2⟩

/-- A1b. -/
theorem A1b_every_prefix (ks : List Step) (h : Trace Acc.zero ks) (n : Nat) :
    qabs (exactSum (ks.take n) - ((run Acc.zero (ks.take n)).high + (run Acc.zero (ks.take n)).low))
      ≤ (run Acc.zero (ks.take n)).error := by
  have := run_invariant (ks.take n) Acc.zero 0 (start_ok 0 rfl) (trace_take ks Acc.zero n h)
  grind

/-- A1. -/
theorem A1_entry (ks : List Step) (h : Trace Acc.zero ks) (value : Rat) :
    let fin := run Acc.zero ks
    let lowFinal := (fin.high + fin.low) - value
    ∃ θ, exactSum ks = value + lowFinal + θ ∧ qabs θ ≤ fin.error := by
  intro fin lowFinal
  have := run_invariant ks Acc.zero 0 (start_ok 0 rfl) h
  refine ⟨exactSum ks - (value + lowFinal), by grind, ?_⟩
  have e : exactSum ks - (value + lowFinal) = 0 + exactSum ks - ((run Acc.zero ks).high + (run Acc.zero ks).low) := by
    simp only [lowFinal, fin]; grind
  rw [e]; exact this

/-- The error additions rounded upward, one rounding per addition (each `up_i q ≥ q`), give the
bound that `StepOK` asks for. -/
theorem upward_chain (up1 up2 up3 : Rat → Rat) (h1 : ∀ q, q ≤ up1 q) (h2 : ∀ q, q ≤ up2 q)
    (h3 : ∀ q, q ≤ up3 q) (err l1 l2 u : Rat) :
    err + qabs l1 + qabs l2 + u ≤ up3 (up2 (up1 (err + qabs l1) + qabs l2) + u) := by
  have a1 := h1 (err + qabs l1)
  have a2 := h2 (up1 (err + qabs l1) + qabs l2)
  have a3 := h3 (up2 (up1 (err + qabs l1) + qabs l2) + u)
  grind

/-- One step of the Swift loop written with rounding FUNCTIONS (any functions, possibly
different at each step): `flP` the product, `rem` the computed remainder, `flS`, `flG`, `flT`
the three rounded additions, `up1 up2 up3` the three upward-rounded additions into `error`. -/
def stepOf (flP flS flG flT up1 up2 up3 : Rat → Rat) (rem : Rat → Rat → Rat → Rat)
    (a : Acc) (x y u : Rat) : Step :=
  let p := flP (x * y)
  let r := rem x y p
  let s := flS (a.high + p)
  let e := a.high + p - s
  let g := flG (e + r)
  let t := flT (a.low + g)
  let l1 := e + r - g
  let l2 := a.low + g - t
  ⟨x, y, p, r, u, s, g, t, up3 (up2 (up1 (a.error + qabs l1) + qabs l2) + u)⟩

/-- The function form is an instance of the data form: its step is `StepOK` as soon as the
remainder is within `u` and the three error roundings go up. -/
theorem stepOf_ok (flP flS flG flT up1 up2 up3 : Rat → Rat) (rem : Rat → Rat → Rat → Rat)
    (h1 : ∀ q, q ≤ up1 q) (h2 : ∀ q, q ≤ up2 q) (h3 : ∀ q, q ≤ up3 q)
    (a : Acc) (x y u : Rat) (hr : qabs (x * y - flP (x * y) - rem x y (flP (x * y))) ≤ u) :
    StepOK a (stepOf flP flS flG flT up1 up2 up3 rem a x y u) := by
  refine ⟨hr, ?_⟩
  exact upward_chain up1 up2 up3 h1 h2 h3 _ _ _ _

/-! ### A1c: β to second order -/

/-- One term of β: the entry `(entry, low)` of a column, its exact entry `alpha` (known only
through `|alpha − (entry + low)| ≤ err`) and the bound it is measured from. -/
structure BetaTerm where
  entry : Rat
  low : Rat
  err : Rat
  alpha : Rat
  bound : Rat

/-- The 2N products the loop is fed: `entry·(−bound)` and `low·(−bound)` (negation is exact). -/
def betaPairs : List BetaTerm → List (Rat × Rat)
  | [] => []
  | b :: bs => (b.entry, -b.bound) :: (b.low, -b.bound) :: betaPairs bs

/-- `−Σ (entry_j + low_j)·bound_j`. -/
def betaOfEntries : List BetaTerm → Rat
  | [] => 0
  | b :: bs => -((b.entry + b.low) * b.bound) + betaOfEntries bs

/-- `−Σ alpha_j·bound_j`, with the exact entries. -/
def betaExact : List BetaTerm → Rat
  | [] => 0
  | b :: bs => -(b.alpha * b.bound) + betaExact bs

/-- `Σ err_j·|bound_j|`. -/
def entryErr : List BetaTerm → Rat
  | [] => 0
  | b :: bs => b.err * qabs b.bound + entryErr bs

theorem exactSum_betaPairs : ∀ (bs : List BetaTerm) (ks : List Step),
    ks.map (fun k => (k.x, k.y)) = betaPairs bs → exactSum ks = betaOfEntries bs
  | [], ks, h => by
    cases ks with
    | nil => rfl
    | cons k ks => simp [betaPairs] at h
  | b :: bs, ks, h => by
    match ks, h with
    | k1 :: k2 :: ks, h =>
      simp only [betaPairs, List.map_cons, List.cons.injEq, Prod.mk.injEq] at h
      obtain ⟨⟨hx1, hy1⟩, ⟨hx2, hy2⟩, hrest⟩ := h
      simp only [exactSum, betaOfEntries]
      rw [exactSum_betaPairs bs ks hrest, hx1, hy1, hx2, hy2]
      grind
    | [], h => simp [betaPairs] at h
    | [_], h => simp [betaPairs] at h

/-- A1c: fed the 2N products of β, the loop ends within its error of `−Σ (entry_j + low_j)·bound_j`. -/
theorem A1c_beta (bs : List BetaTerm) (ks : List Step) (h : Trace Acc.zero ks)
    (hp : ks.map (fun k => (k.x, k.y)) = betaPairs bs) :
    qabs (betaOfEntries bs - ((run Acc.zero ks).high + (run Acc.zero ks).low))
      ≤ (run Acc.zero ks).error := by
  have := run_invariant ks Acc.zero 0 (start_ok 0 rfl) h
  rw [exactSum_betaPairs bs ks hp] at this
  grind

theorem qabs_neg (q : Rat) : qabs (-q) = qabs q := by unfold qabs; split <;> split <;> grind

theorem betaExact_close : ∀ (bs : List BetaTerm),
    (∀ b ∈ bs, qabs (b.alpha - (b.entry + b.low)) ≤ b.err) →
    qabs (betaExact bs - betaOfEntries bs) ≤ entryErr bs
  | [], _ => by simp only [betaExact, betaOfEntries, entryErr]; unfold qabs; grind
  | b :: bs, h => by
    simp only [betaExact, betaOfEntries, entryErr]
    have hb := qabs_mul_le b.bound (h b (by simp))
    have ih := betaExact_close bs (fun c hc => h c (by simp [hc]))
    have e : -(b.alpha * b.bound) + betaExact bs - (-((b.entry + b.low) * b.bound) + betaOfEntries bs)
        = -((b.alpha - (b.entry + b.low)) * b.bound) + (betaExact bs - betaOfEntries bs) := by grind
    rw [e]
    have t := qabs_add_le (-((b.alpha - (b.entry + b.low)) * b.bound)) (betaExact bs - betaOfEntries bs)
    rw [qabs_neg] at t
    grind

/-- A1d (added: the δ of §6.5 step 2): with the exact entries, β is within the loop's error plus
`Σ err_j·|bound_j|` of `high + low`. -/
theorem A1d_beta_exact_entries (bs : List BetaTerm) (ks : List Step) (h : Trace Acc.zero ks)
    (hp : ks.map (fun k => (k.x, k.y)) = betaPairs bs)
    (he : ∀ b ∈ bs, qabs (b.alpha - (b.entry + b.low)) ≤ b.err) :
    qabs (betaExact bs - ((run Acc.zero ks).high + (run Acc.zero ks).low))
      ≤ (run Acc.zero ks).error + entryErr bs := by
  have h1 := A1c_beta bs ks h hp
  have h2 := betaExact_close bs he
  have t := qabs_add_le (betaExact bs - betaOfEntries bs)
    (betaOfEntries bs - ((run Acc.zero ks).high + (run Acc.zero ks).low))
  have e : betaExact bs - betaOfEntries bs + (betaOfEntries bs - ((run Acc.zero ks).high + (run Acc.zero ks).low))
      = betaExact bs - ((run Acc.zero ks).high + (run Acc.zero ks).low) := by grind
  rw [e] at t
  grind

/-! ## A2: bounds of a logical column -/

/-- One column of a row: its coefficient `a`, its bounds (`none` = infinite) and the value `x`
of the point.  `minAct` and `maxAct` read `a`, `lo`, `hi` only. -/
structure Col where
  a : Rat
  lo : Option Rat
  hi : Option Rat
  x : Rat

/-- The column's value lies within its (present) bounds. -/
def InBox (c : Col) : Prop := (∀ l, c.lo = some l → l ≤ c.x) ∧ (∀ u, c.hi = some u → c.x ≤ u)

def minTerm (c : Col) : Option Rat :=
  if 0 < c.a then c.lo.map (fun l => c.a * l)
  else if c.a < 0 then c.hi.map (fun u => c.a * u) else some 0

def maxTerm (c : Col) : Option Rat :=
  if 0 < c.a then c.hi.map (fun u => c.a * u)
  else if c.a < 0 then c.lo.map (fun l => c.a * l) else some 0

/-- The sum of a list of optional numbers: `none` as soon as one is `none`. -/
def optSum : List (Option Rat) → Option Rat
  | [] => some 0
  | o :: os => match o, optSum os with
    | some p, some q => some (p + q)
    | _, _ => none

def minAct (cs : List Col) : Option Rat := optSum (cs.map minTerm)
def maxAct (cs : List Col) : Option Rat := optSum (cs.map maxTerm)

/-- The activity `Σ a_j·x_j`. -/
def act : List Col → Rat
  | [] => 0
  | c :: cs => c.a * c.x + act cs

theorem minTerm_le (c : Col) (h : InBox c) (m : Rat) (hm : minTerm c = some m) : m ≤ c.a * c.x := by
  unfold minTerm at hm
  split at hm
  · cases hl : c.lo with
    | none => rw [hl] at hm; simp at hm
    | some l =>
      rw [hl] at hm; simp at hm
      have := Rat.mul_le_mul_of_nonneg_left (h.1 l hl) (Rat.le_of_lt (by assumption))
      grind
  · split at hm
    · cases hu : c.hi with
      | none => rw [hu] at hm; simp at hm
      | some u =>
        rw [hu] at hm; simp at hm
        have := Rat.mul_le_mul_of_nonneg_left (h.2 u hu) (show 0 ≤ -c.a by grind)
        grind
    · simp at hm
      have : c.a = 0 := by grind
      rw [this]; grind

theorem le_maxTerm (c : Col) (h : InBox c) (m : Rat) (hm : maxTerm c = some m) : c.a * c.x ≤ m := by
  unfold maxTerm at hm
  split at hm
  · cases hu : c.hi with
    | none => rw [hu] at hm; simp at hm
    | some u =>
      rw [hu] at hm; simp at hm
      have := Rat.mul_le_mul_of_nonneg_left (h.2 u hu) (Rat.le_of_lt (by assumption))
      grind
  · split at hm
    · cases hl : c.lo with
      | none => rw [hl] at hm; simp at hm
      | some l =>
        rw [hl] at hm; simp at hm
        have := Rat.mul_le_mul_of_nonneg_left (h.1 l hl) (show 0 ≤ -c.a by grind)
        grind
    · simp at hm
      have : c.a = 0 := by grind
      rw [this]; grind

theorem optSum_cons_some {o : Option Rat} {os : List (Option Rat)} {m : Rat}
    (h : optSum (o :: os) = some m) : ∃ p q, o = some p ∧ optSum os = some q ∧ m = p + q := by
  cases o with
  | none => simp [optSum] at h
  | some p =>
    cases hq : optSum os with
    | none => simp [optSum, hq] at h
    | some q =>
      simp [optSum, hq] at h
      exact ⟨p, q, rfl, rfl, h.symm⟩

/-- A2 (lower half): when defined, `minAct ≤ Σ a_j·x_j`. -/
theorem A2_minAct_le : ∀ (cs : List Col), (∀ c ∈ cs, InBox c) →
    ∀ m, minAct cs = some m → m ≤ act cs
  | [], _, m, hm => by simp [minAct, optSum] at hm; simp [act]; grind
  | c :: cs, h, m, hm => by
    unfold minAct at hm
    rw [List.map_cons] at hm
    obtain ⟨p, q, hp, hq, rfl⟩ := optSum_cons_some hm
    have h1 := minTerm_le c (h c (by simp)) p hp
    have h2 := A2_minAct_le cs (fun d hd => h d (by simp [hd])) q hq
    simp only [act]; grind

/-- A2 (upper half): when defined, `Σ a_j·x_j ≤ maxAct`. -/
theorem A2_le_maxAct : ∀ (cs : List Col), (∀ c ∈ cs, InBox c) →
    ∀ m, maxAct cs = some m → act cs ≤ m
  | [], _, m, hm => by simp [maxAct, optSum] at hm; simp [act]; grind
  | c :: cs, h, m, hm => by
    unfold maxAct at hm
    rw [List.map_cons] at hm
    obtain ⟨p, q, hp, hq, rfl⟩ := optSum_cons_some hm
    have h1 := le_maxTerm c (h c (by simp)) p hp
    have h2 := A2_le_maxAct cs (fun d hd => h d (by simp [hd])) q hq
    simp only [act]; grind

/-- The lower side of a logical: the row's side `rl` and an activity bound `B`, the larger of
those present. -/
def lowerSide (rl B : Option Rat) : Option Rat :=
  match rl, B with
  | some a, some b => some (max a b)
  | some a, none => some a
  | none, some b => some b
  | none, none => none

/-- The upper side of a logical: the smaller of `ru` and `T`, of those present. -/
def upperSide (ru T : Option Rat) : Option Rat :=
  match ru, T with
  | some a, some b => some (min a b)
  | some a, none => some a
  | none, some b => some b
  | none, none => none

/-- A2b (lower): with `rl ≤ s` (if present) and `B` at most `minAct` (when `B` is present,
`minAct` is defined and `B ≤ minAct`: rounding outward), every present `max(rl, B)` is `≤ s`. -/
theorem A2b_lower (cs : List Col) (h : ∀ c ∈ cs, InBox c) (rl B : Option Rat)
    (hrl : ∀ l, rl = some l → l ≤ act cs)
    (hB : ∀ b, B = some b → ∃ m, minAct cs = some m ∧ b ≤ m) :
    ∀ v, lowerSide rl B = some v → v ≤ act cs := by
  intro v hv
  have hb : ∀ b, B = some b → b ≤ act cs := by
    intro b hb
    obtain ⟨m, hm, hbm⟩ := hB b hb
    have := A2_minAct_le cs h m hm
    grind
  cases rl with
  | none =>
    cases B with
    | none => simp [lowerSide] at hv
    | some b => simp [lowerSide] at hv; rw [← hv]; exact hb b rfl
  | some a =>
    cases B with
    | none => simp [lowerSide] at hv; rw [← hv]; exact hrl a rfl
    | some b =>
      simp [lowerSide] at hv
      have := hrl a rfl; have := hb b rfl
      rw [← hv]; simp only [Rat.max_def]; split <;> grind

/-- A2b (upper): with `s ≤ ru` (if present) and `T` at least `maxAct`, every present
`min(ru, T)` is `≥ s`. -/
theorem A2b_upper (cs : List Col) (h : ∀ c ∈ cs, InBox c) (ru T : Option Rat)
    (hru : ∀ u, ru = some u → act cs ≤ u)
    (hT : ∀ t, T = some t → ∃ m, maxAct cs = some m ∧ m ≤ t) :
    ∀ v, upperSide ru T = some v → act cs ≤ v := by
  intro v hv
  have ht : ∀ t, T = some t → act cs ≤ t := by
    intro t ht
    obtain ⟨m, hm, hmt⟩ := hT t ht
    have := A2_le_maxAct cs h m hm
    grind
  cases ru with
  | none =>
    cases T with
    | none => simp [upperSide] at hv
    | some b => simp [upperSide] at hv; rw [← hv]; exact ht b rfl
  | some a =>
    cases T with
    | none => simp [upperSide] at hv; rw [← hv]; exact hru a rfl
    | some b =>
      simp [upperSide] at hv
      have := hru a rfl; have := ht b rfl
      rw [← hv]; simp only [Rat.min_def]; split <;> grind

/-! ## A3: small terms of a Gomory row -/

/-- `Σ c_j·v_j` over a list of pairs `(c_j, v_j)`: the cut's left side (`(γ_j, t_j)` in A3,
`(a_j, x_j)` in A4). -/
def lhs : List (Rat × Rat) → Rat
  | [] => 0
  | (c, v) :: rest => c * v + lhs rest

theorem lhs_append : ∀ (l1 l2 : List (Rat × Rat)), lhs (l1 ++ l2) = lhs l1 + lhs l2
  | [], l2 => by simp [lhs]; grind
  | (c, v) :: rest, l2 => by
    simp only [List.cons_append, lhs]
    rw [lhs_append rest l2]; grind

/-- Term `j` taken out of the list: the list is `pre ++ (γ_j, t_j) :: post` and
`Σ_{i ≠ j}` is the sum over `pre ++ post`. -/
theorem lhs_split (pre post : List (Rat × Rat)) (c v : Rat) :
    lhs (pre ++ (c, v) :: post) = lhs (pre ++ post) + c * v := by
  rw [lhs_append, lhs_append]; simp only [lhs]; grind

/-- A3a (drop): `γ_j ≥ 0` and `t_j ≤ R_j` give `Σ_{i≠j} γ_i·t_i ≥ r − γ_j·R_j`. -/
theorem A3a_drop (pre post : List (Rat × Rat)) (g t R r : Rat) (hg : 0 ≤ g) (htR : t ≤ R)
    (hcut : r ≤ lhs (pre ++ (g, t) :: post)) : r - g * R ≤ lhs (pre ++ post) := by
  rw [lhs_split] at hcut
  have := Rat.mul_le_mul_of_nonneg_left htR hg
  grind

/-- A3a with any `D ≥ γ_j·R_j` in place of `γ_j·R_j`. -/
theorem A3a_drop_any (pre post : List (Rat × Rat)) (g t R r D : Rat) (hg : 0 ≤ g) (htR : t ≤ R)
    (hD : g * R ≤ D) (hcut : r ≤ lhs (pre ++ (g, t) :: post)) : r - D ≤ lhs (pre ++ post) := by
  have := A3a_drop pre post g t R r hg htR hcut
  grind

/-- A3b (raise): `φ ≥ γ_j` and `t_j ≥ 0` give `Σ_{i≠j} γ_i·t_i + φ·t_j ≥ r`. -/
theorem A3b_raise (pre post : List (Rat × Rat)) (g t φ r : Rat) (hφ : g ≤ φ) (ht : 0 ≤ t)
    (hcut : r ≤ lhs (pre ++ (g, t) :: post)) : r ≤ lhs (pre ++ (φ, t) :: post) := by
  rw [lhs_split] at hcut ⊢
  have := Rat.mul_le_mul_of_nonneg_right hφ ht
  grind

/-- A3c (drop): at a point `t*` with violation `v = r − Σ γ_i·t*_i`, the cut after the drop is
violated by exactly `v − γ_j·(R_j − t*_j)`. -/
theorem A3c_drop_cost (pre post : List (Rat × Rat)) (g ts R r : Rat) :
    (r - g * R) - lhs (pre ++ post) = (r - lhs (pre ++ (g, ts) :: post)) - g * (R - ts) := by
  rw [lhs_split]; grind

/-- A3c (raise): after the raise to `φ` the violation at `t*` is exactly `v − (φ − γ_j)·t*_j`. -/
theorem A3c_raise_cost (pre post : List (Rat × Rat)) (g ts φ r : Rat) :
    r - lhs (pre ++ (φ, ts) :: post) = (r - lhs (pre ++ (g, ts) :: post)) - (φ - g) * ts := by
  rw [lhs_split, lhs_split]; grind

/-- What is done with a term of a Gomory cut. -/
inductive Treat where
  | keep
  | drop (R : Rat)
  | raise (φ : Rat)

structure Term where
  γ : Rat
  t : Rat
  how : Treat

/-- The term's contribution to the cut's left side before the treatment. -/
def Term.before (x : Term) : Rat := x.γ * x.t

/-- Its contribution after: kept as is, dropped (nothing) or raised to `φ`. -/
def Term.after (x : Term) : Rat :=
  match x.how with
  | .keep => x.γ * x.t
  | .drop _ => 0
  | .raise φ => φ * x.t

/-- What it takes off the right-hand side: `γ_j·R_j` for a drop, nothing otherwise. -/
def Term.taken (x : Term) : Rat :=
  match x.how with
  | .drop R => x.γ * R
  | _ => 0

/-- The conditions of the treatment: a drop needs `γ ≥ 0` and `t ≤ R`; a raise needs `t ≥ 0`
and `φ ≥ γ`. -/
def Term.OK (x : Term) : Prop :=
  match x.how with
  | .keep => True
  | .drop R => 0 ≤ x.γ ∧ x.t ≤ R
  | .raise φ => 0 ≤ x.t ∧ x.γ ≤ φ

def sumBefore : List Term → Rat
  | [] => 0
  | x :: xs => x.before + sumBefore xs

def sumAfter : List Term → Rat
  | [] => 0
  | x :: xs => x.after + sumAfter xs

def sumTaken : List Term → Rat
  | [] => 0
  | x :: xs => x.taken + sumTaken xs

theorem term_ok (x : Term) (h : x.OK) : x.before ≤ x.after + x.taken := by
  unfold Term.OK at h
  unfold Term.before Term.after Term.taken
  cases hx : x.how with
  | keep => simp; grind
  | drop R =>
    rw [hx] at h; simp
    have := Rat.mul_le_mul_of_nonneg_left h.2 h.1
    grind
  | raise φ =>
    rw [hx] at h; simp
    have := Rat.mul_le_mul_of_nonneg_right h.2 h.1
    grind

theorem sums_ok : ∀ (xs : List Term), (∀ x ∈ xs, x.OK) →
    sumBefore xs ≤ sumAfter xs + sumTaken xs
  | [], _ => by simp [sumBefore, sumAfter, sumTaken]; grind
  | x :: xs, h => by
    simp only [sumBefore, sumAfter, sumTaken]
    have := term_ok x (h x (by simp))
    have := sums_ok xs (fun y hy => h y (by simp [hy]))
    grind

/-- A3d: any number of terms kept, dropped or raised: `Σ_kept γ·t + Σ_raised φ·t ≥
r − Σ_dropped γ·R`. -/
theorem A3d_many (xs : List Term) (r : Rat) (h : ∀ x ∈ xs, x.OK) (hcut : r ≤ sumBefore xs) :
    r - sumTaken xs ≤ sumAfter xs := by
  have := sums_ok xs h
  grind

/-- A3d with any `D ≥ Σ_dropped γ·R`. -/
theorem A3d_many_any (xs : List Term) (r D : Rat) (h : ∀ x ∈ xs, x.OK) (hD : sumTaken xs ≤ D)
    (hcut : r ≤ sumBefore xs) : r - D ≤ sumAfter xs := by
  have := A3d_many xs r h hcut
  grind

/-- A3e (spread): `c > 0`, `G > 0`, `c·G ≤ γ ≤ G` give `G / γ ≤ 1 / c`. -/
theorem A3e_spread (c G g : Rat) (hc : 0 < c) (hG : 0 < G) (hlo : c * G ≤ g) (_hhi : g ≤ G) :
    G / g ≤ 1 / c := by
  have hcg : 0 < c * G := Rat.mul_pos hc hG
  have hg : 0 < g := by grind
  have hgi : 0 < g⁻¹ := Rat.inv_pos.mpr hg
  have hci : 0 < c⁻¹ := Rat.inv_pos.mpr hc
  have hk : 0 ≤ g⁻¹ * c⁻¹ := Rat.le_of_lt (Rat.mul_pos hgi hci)
  have m := Rat.mul_le_mul_of_nonneg_right hlo hk
  have e1 : c * G * (g⁻¹ * c⁻¹) = G * g⁻¹ * (c * c⁻¹) := by grind
  have e2 : g * (g⁻¹ * c⁻¹) = (g * g⁻¹) * c⁻¹ := by grind
  rw [e1, e2, Rat.mul_inv_cancel c (by grind), Rat.mul_inv_cancel g (by grind)] at m
  rw [Rat.div_def, Rat.div_def]
  grind

/-- A3e with c = 2e-6: the spread is at most 5e5. -/
theorem A3e_spread_2e6 (G g : Rat) (hG : 0 < G) (hlo : 2 / 10 ^ 6 * G ≤ g) (hhi : g ≤ G) :
    G / g ≤ 500000 := by
  have := A3e_spread (2 / 10 ^ 6) G g (by decide +kernel) hG hlo hhi
  have e : (1 : Rat) / (2 / 10 ^ 6) = 500000 := by decide +kernel
  grind

/-- What is done with a γ in the second half of A3e. -/
inductive Fate where
  | keep
  | drop
  | raise

/-- The γ's left after the treatment, with `floor` for a raised one. -/
def leftAfter (floor : Rat) : List (Rat × Fate) → List Rat
  | [] => []
  | (g, .keep) :: rest => g :: leftAfter floor rest
  | (_, .drop) :: rest => leftAfter floor rest
  | (_, .raise) :: rest => floor :: leftAfter floor rest

theorem mem_leftAfter (floor : Rat) : ∀ (xs : List (Rat × Fate)) (v : Rat),
    v ∈ leftAfter floor xs → (v = floor ∨ ∃ f, (v, f) ∈ xs)
  | [], v, h => by simp [leftAfter] at h
  | (g, .keep) :: rest, v, h => by
    simp only [leftAfter, List.mem_cons] at h
    rcases h with h | h
    · exact Or.inr ⟨.keep, by simp [h]⟩
    · rcases mem_leftAfter floor rest v h with h' | ⟨f, hf⟩
      · exact Or.inl h'
      · exact Or.inr ⟨f, by simp [hf]⟩
  | (g, .drop) :: rest, v, h => by
    simp only [leftAfter] at h
    rcases mem_leftAfter floor rest v h with h' | ⟨f, hf⟩
    · exact Or.inl h'
    · exact Or.inr ⟨f, by simp [hf]⟩
  | (g, .raise) :: rest, v, h => by
    simp only [leftAfter, List.mem_cons] at h
    rcases h with h | h
    · exact Or.inl h
    · rcases mem_leftAfter floor rest v h with h' | ⟨f, hf⟩
      · exact Or.inl h'
      · exact Or.inr ⟨f, by simp [hf]⟩

theorem kept_in_leftAfter (floor : Rat) : ∀ (xs : List (Rat × Fate)) (g : Rat),
    (g, Fate.keep) ∈ xs → g ∈ leftAfter floor xs
  | [], g, h => by simp at h
  | (g', f) :: rest, g, h => by
    simp only [List.mem_cons] at h
    cases f with
    | keep =>
      simp only [leftAfter, List.mem_cons]
      rcases h with h | h
      · simp at h; exact Or.inl h
      · exact Or.inr (kept_in_leftAfter floor rest g h)
    | drop =>
      simp only [leftAfter]
      rcases h with h | h
      · simp at h
      · exact kept_in_leftAfter floor rest g h
    | raise =>
      simp only [leftAfter, List.mem_cons]
      rcases h with h | h
      · simp at h
      · exact Or.inr (kept_in_leftAfter floor rest g h)

/-- A3e, second half: with `c ≤ 1` (so in particular `c < 1`) and `G > 0` the largest γ, when
only terms below the floor `c·G` are dropped or raised to the floor, `G` is still among the
γ's left and is still the largest. -/
theorem A3e_largest_unchanged (c G : Rat) (xs : List (Rat × Fate)) (hc : c ≤ 1) (hG : 0 < G)
    (hmem : ∃ f, (G, f) ∈ xs) (hmax : ∀ g f, (g, f) ∈ xs → g ≤ G)
    (hfate : ∀ g f, (g, f) ∈ xs → f ≠ Fate.keep → g < c * G) :
    G ∈ leftAfter (c * G) xs ∧ ∀ v ∈ leftAfter (c * G) xs, v ≤ G := by
  have hfl : c * G ≤ G := by
    have := Rat.mul_le_mul_of_nonneg_right hc (Rat.le_of_lt hG); grind
  constructor
  · obtain ⟨f, hf⟩ := hmem
    cases f with
    | keep => exact kept_in_leftAfter _ xs G hf
    | drop => have := hfate G .drop hf (by simp); grind
    | raise => have := hfate G .raise hf (by simp); grind
  · intro v hv
    rcases mem_leftAfter _ xs v hv with h | ⟨f, hf⟩
    · grind
    · exact hmax v f hf

/-- A3f: a cut whose right-hand side is 0 or less holds at every `t ≥ 0` (with `γ ≥ 0`). -/
theorem A3f_trivial : ∀ (xs : List (Rat × Rat)) (r : Rat),
    (∀ p ∈ xs, 0 ≤ p.1 ∧ 0 ≤ p.2) → r ≤ 0 → r ≤ lhs xs
  | [], r, _, hr => by simp [lhs]; grind
  | (g, t) :: rest, r, h, hr => by
    simp only [lhs]
    have h1 := h (g, t) (by simp)
    have := Rat.mul_nonneg h1.1 h1.2
    have := A3f_trivial rest 0 (fun p hp => h p (by simp [hp])) (by grind)
    grind

/-! ## A4: cleaning a stored cut  Σ a_j·x_j ≥ L -/

/-- A4a (drop, positive): `a_j > 0`, `x_j ≤ u_j` give `Σ_{i≠j} a_i·x_i ≥ L − a_j·u_j`. -/
theorem A4a_drop_pos (pre post : List (Rat × Rat)) (a x u L : Rat) (ha : 0 < a) (hx : x ≤ u)
    (hcut : L ≤ lhs (pre ++ (a, x) :: post)) : L - a * u ≤ lhs (pre ++ post) := by
  rw [lhs_split] at hcut
  have := Rat.mul_le_mul_of_nonneg_left hx (Rat.le_of_lt ha)
  grind

/-- A4a (drop, negative): `a_j < 0`, `x_j ≥ l_j` give `Σ_{i≠j} a_i·x_i ≥ L − a_j·l_j`. -/
theorem A4a_drop_neg (pre post : List (Rat × Rat)) (a x l L : Rat) (ha : a < 0) (hx : l ≤ x)
    (hcut : L ≤ lhs (pre ++ (a, x) :: post)) : L - a * l ≤ lhs (pre ++ post) := by
  rw [lhs_split] at hcut
  have := Rat.mul_le_mul_of_nonneg_left hx (show 0 ≤ -a by grind)
  grind

/-- A4b (raise, positive): `a_j > 0`, `φ ≥ |a_j|`, `x_j ≥ l_j` give
`Σ_{i≠j} a_i·x_i + φ·x_j ≥ L + (φ − a_j)·l_j`. -/
theorem A4b_raise_pos (pre post : List (Rat × Rat)) (a x l φ L : Rat) (ha : 0 < a)
    (hφ : qabs a ≤ φ) (hx : l ≤ x) (hcut : L ≤ lhs (pre ++ (a, x) :: post)) :
    L + (φ - a) * l ≤ lhs (pre ++ (φ, x) :: post) := by
  rw [qabs_of_nonneg (Rat.le_of_lt ha)] at hφ
  rw [lhs_split] at hcut ⊢
  have := Rat.mul_le_mul_of_nonneg_left hx (show 0 ≤ φ - a by grind)
  grind

/-- A4b (raise, negative): `a_j < 0`, `φ ≥ |a_j|`, `x_j ≤ u_j` give
`Σ_{i≠j} a_i·x_i − φ·x_j ≥ L − (φ − |a_j|)·u_j`. -/
theorem A4b_raise_neg (pre post : List (Rat × Rat)) (a x u φ L : Rat) (ha : a < 0)
    (hφ : qabs a ≤ φ) (hx : x ≤ u) (hcut : L ≤ lhs (pre ++ (a, x) :: post)) :
    L - (φ - qabs a) * u ≤ lhs (pre ++ (-φ, x) :: post) := by
  rw [qabs_of_neg ha] at hφ ⊢
  rw [lhs_split] at hcut ⊢
  have := Rat.mul_le_mul_of_nonneg_left hx (show 0 ≤ φ + a by grind)
  grind

/-- A4c, the four costs at a point `x*` with `v = L − Σ a_i·x*_i`: drop of a positive
coefficient at `u`. -/
theorem A4c_drop_pos (pre post : List (Rat × Rat)) (a xs u L : Rat) :
    (L - a * u) - lhs (pre ++ post) = (L - lhs (pre ++ (a, xs) :: post)) - a * (u - xs) := by
  rw [lhs_split]; grind

/-- A4c: drop of a negative coefficient at `l`: `v − |a_j|·(x*_j − l_j)`. -/
theorem A4c_drop_neg (pre post : List (Rat × Rat)) (a xs l L : Rat) (ha : a < 0) :
    (L - a * l) - lhs (pre ++ post) = (L - lhs (pre ++ (a, xs) :: post)) - qabs a * (xs - l) := by
  rw [lhs_split, qabs_of_neg ha]; grind

/-- A4c: raise of a positive coefficient to `φ` about `l`: `v − (φ − a_j)·(x*_j − l_j)`. -/
theorem A4c_raise_pos (pre post : List (Rat × Rat)) (a xs l φ L : Rat) :
    (L + (φ - a) * l) - lhs (pre ++ (φ, xs) :: post)
      = (L - lhs (pre ++ (a, xs) :: post)) - (φ - a) * (xs - l) := by
  rw [lhs_split, lhs_split]; grind

/-- A4c: raise of a negative coefficient to `−φ` about `u`: `v − (φ − |a_j|)·(u_j − x*_j)`. -/
theorem A4c_raise_neg (pre post : List (Rat × Rat)) (a xs u φ L : Rat) (ha : a < 0) :
    (L - (φ - qabs a) * u) - lhs (pre ++ (-φ, xs) :: post)
      = (L - lhs (pre ++ (a, xs) :: post)) - (φ - qabs a) * (u - xs) := by
  rw [lhs_split, lhs_split, qabs_of_neg ha]; grind

/-- A4d: the general move of one coefficient `a → a'`.  `up a' l`: `a' ≥ a` about a lower
bound `l`; `down a' u`: `a' ≤ a` about an upper bound `u`.  A drop of a positive coefficient is
`down 0 u`, of a negative one `up 0 l`; a raise of a positive one to `φ` is `up φ l`, of a
negative one to `−φ` is `down (−φ) u`. -/
inductive Move where
  | keep
  | up (a' l : Rat)
  | down (a' u : Rat)

structure CTerm where
  a : Rat
  x : Rat
  move : Move

def CTerm.newCoef (c : CTerm) : Rat :=
  match c.move with
  | .keep => c.a
  | .up a' _ => a'
  | .down a' _ => a'

/-- What the move adds to the right-hand side: `(a' − a)·l` or `(a' − a)·u`. -/
def CTerm.shift (c : CTerm) : Rat :=
  match c.move with
  | .keep => 0
  | .up a' l => (a' - c.a) * l
  | .down a' u => (a' - c.a) * u

/-- The bound the move names holds at the point, and the move goes the right way. -/
def CTerm.OK (c : CTerm) : Prop :=
  match c.move with
  | .keep => True
  | .up a' l => c.a ≤ a' ∧ l ≤ c.x
  | .down a' u => a' ≤ c.a ∧ c.x ≤ u

def oldLhs : List CTerm → Rat
  | [] => 0
  | c :: cs => c.a * c.x + oldLhs cs

def newLhs : List CTerm → Rat
  | [] => 0
  | c :: cs => c.newCoef * c.x + newLhs cs

def shiftSum : List CTerm → Rat
  | [] => 0
  | c :: cs => c.shift + shiftSum cs

theorem cterm_ok (c : CTerm) (h : c.OK) : c.a * c.x + c.shift ≤ c.newCoef * c.x := by
  unfold CTerm.OK at h
  unfold CTerm.shift CTerm.newCoef
  cases hm : c.move with
  | keep => simp; grind
  | up a' l =>
    rw [hm] at h; simp
    have := Rat.mul_le_mul_of_nonneg_left h.2 (show 0 ≤ a' - c.a by grind)
    grind
  | down a' u =>
    rw [hm] at h; simp
    have := Rat.mul_le_mul_of_nonneg_left h.2 (show 0 ≤ c.a - a' by grind)
    grind

theorem lhs_moves : ∀ (cs : List CTerm), (∀ c ∈ cs, c.OK) →
    oldLhs cs + shiftSum cs ≤ newLhs cs
  | [], _ => by simp [oldLhs, shiftSum, newLhs]; grind
  | c :: cs, h => by
    simp only [oldLhs, shiftSum, newLhs]
    have := cterm_ok c (h c (by simp))
    have := lhs_moves cs (fun d hd => h d (by simp [hd]))
    grind

/-- A4d: wherever the cut before cleaning holds and the named bounds hold, the cleaned cut holds
with the moved right-hand side `L + Σ shift`, and with any `L' ≤ L + Σ shift`. -/
theorem A4d_cleaned (cs : List CTerm) (L L' : Rat) (h : ∀ c ∈ cs, c.OK)
    (hcut : L ≤ oldLhs cs) (hL' : L' ≤ L + shiftSum cs) :
    L + shiftSum cs ≤ newLhs cs ∧ L' ≤ newLhs cs := by
  have := lhs_moves cs h
  constructor <;> grind

/-- The four single cleanings of A4a/A4b are moves of A4d with the right-hand sides they name. -/
theorem A4d_covers_A4ab (a x l u φ : Rat) (ha : a ≠ 0) :
    (CTerm.shift ⟨a, x, .down 0 u⟩ = -(a * u)) ∧
    (CTerm.shift ⟨a, x, .up 0 l⟩ = -(a * l)) ∧
    (CTerm.shift ⟨a, x, .up φ l⟩ = (φ - a) * l) ∧
    (a < 0 → CTerm.shift ⟨a, x, .down (-φ) u⟩ = -((φ - qabs a) * u)) := by
  have _ := ha
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp only [CTerm.shift]; grind
  · simp only [CTerm.shift]; grind
  · simp only [CTerm.shift]
  · intro hn; simp only [CTerm.shift]; rw [qabs_of_neg hn]; grind

/-! ## A5: the numbers of the three scenarios, in exact rationals -/

/-- The fraction `q − ⌊q⌋`. -/
def fract (q : Rat) : Rat := q - q.floor

/-- γ of an integer `t`. -/
def gammaInt (a f0 : Rat) : Rat :=
  let f := a - a.floor
  if f ≤ f0 then f / f0 else (1 - f) / (1 - f0)

/-- γ of a continuous `t`. -/
def gammaCont (a f0 : Rat) : Rat := if 0 ≤ a then a / f0 else (-a) / (1 - f0)

/-- The double nearest 1/3. -/
def third : Rat := 6004799503160661 / 2 ^ 54

theorem third_times_three : 1 - 3 * third = 1 / 2 ^ 54 := by decide +kernel

/-- `Σ a_i·b_i` over two lists (to the shorter). -/
def dotL : List Rat → List Rat → Rat
  | a :: as, b :: bs => a * b + dotL as bs
  | _, _ => 0

/-- β of §6.5 step 2: `−(Σ_structural α_j·bound_j + Σ_logical (−ρ_i)·side_i)`, with
`α_j = ρᵀ·a_j` (`cols` lists the columns `a_j`), every logical fixed at its side. -/
def betaOf (rho : List Rat) (cols : List (List Rat)) (bounds sides : List Rat) : Rat :=
  -(dotL (cols.map (dotL rho)) bounds + dotL (rho.map (fun r => -r)) sides)

/-- The 11 × 11 grid of `(x0, x2)`. -/
def grid : List (Nat × Nat) :=
  (List.range 11).flatMap (fun a => (List.range 11).map (fun b => (a, b)))

theorem mem_grid (a b : Nat) : (a, b) ∈ grid ↔ a < 11 ∧ b < 11 := by
  simp [grid]

/-- `v` is an integer in `[lo, hi]`. -/
def IsIntIn (v : Rat) (lo hi : Int) : Prop := ∃ k : Int, v = k ∧ lo ≤ k ∧ k ≤ hi

theorem isIntIn_nat (v : Rat) (h : IsIntIn v 0 10) : ∃ a : Nat, a < 11 ∧ v = (a : Rat) := by
  obtain ⟨k, hk, h0, h1⟩ := h
  refine ⟨k.toNat, by omega, ?_⟩
  rw [hk, ← Rat.intCast_natCast, Int.toNat_of_nonneg h0]

theorem nat_isIntIn (a : Nat) (h : a < 11) : IsIntIn (a : Rat) 0 10 :=
  ⟨(a : Int), (Rat.intCast_natCast a).symm, by omega, by omega⟩

/-! ### S1 "Defect" -/

def s1rho : List Rat := [1, -1 / 10 ^ 12]
def s1cols : List (List Rat) := [[1, 0], [0, 1], [1 / 4, 0], [1, 10 ^ 6]]
def s1bounds : List Rat := [0, -10 ^ 6, 0, 0]
def s1sides : List Rat := [5 / 2, 0]

theorem S1_entries : s1cols.map (dotL s1rho) = ([1, -1 / 10 ^ 12, 1 / 4, 1 - 1 / 10 ^ 6] : List Rat) := by
  decide +kernel

def s1beta : Rat := betaOf s1rho s1cols s1bounds s1sides
def s1f0 : Rat := fract s1beta

theorem S1_beta : s1beta = 5 / 2 - 1 / 10 ^ 6 ∧ s1f0 = 499999 / 10 ^ 6 := by decide +kernel

def s1g0 : Rat := gammaInt 1 s1f0
def s1g1 : Rat := gammaCont (-1 / 10 ^ 12) s1f0
def s1g2 : Rat := gammaInt (1 / 4) s1f0
def s1g3 : Rat := gammaCont (1 - 1 / 10 ^ 6) s1f0

theorem S1_gammas :
    s1g0 = 0 ∧
    s1g1 = (1 / 10 ^ 12) / (1 - s1f0) ∧ s1g1 = 1 / 500001000000 ∧
    s1g2 = (1 / 4) / s1f0 ∧ s1g2 = 250000 / 499999 ∧
    s1g3 = (1 - 1 / 10 ^ 6) / s1f0 ∧ s1g3 = 999999 / 499999 := by decide +kernel

theorem S1_gammas_close :
    qabs (s1g1 - 2 / 10 ^ 12) < 1 / 10 ^ 17 ∧
    qabs (s1g2 - 500001 / 10 ^ 6) < 1 / 10 ^ 11 ∧
    qabs (s1g3 - 2000002 / 10 ^ 6) < 1 / 10 ^ 10 := by decide +kernel

/-- The feasible integer points of S1: x0, x2 integers in [0, 10], x1 ∈ [−10⁶, 10⁶],
x3 ∈ [0, 10], both rows. -/
def S1Feasible (x0 x1 x2 x3 : Rat) : Prop :=
  IsIntIn x0 0 10 ∧ IsIntIn x2 0 10 ∧ -10 ^ 6 ≤ x1 ∧ x1 ≤ 10 ^ 6 ∧ 0 ≤ x3 ∧ x3 ≤ 10 ∧
  x0 + x2 / 4 + x3 = 5 / 2 ∧ x1 + 10 ^ 6 * x3 = 0

def s1x3 (a b : Nat) : Rat := 5 / 2 - (a : Rat) - (b : Rat) / 4

def s1Points : List (Nat × Nat) :=
  grid.filter (fun p => decide (0 ≤ s1x3 p.1 p.2 ∧ s1x3 p.1 p.2 ≤ 1))

theorem S1_points : s1Points = [(0, 6), (0, 7), (0, 8), (0, 9), (0, 10), (1, 2), (1, 3), (1, 4),
    (1, 5), (1, 6), (2, 0), (2, 1), (2, 2)] := by decide +kernel

theorem S1_count : s1Points.length = 13 := by decide +kernel

theorem mem_s1Points (a b : Nat) :
    (a, b) ∈ s1Points ↔ a < 11 ∧ b < 11 ∧ 0 ≤ s1x3 a b ∧ s1x3 a b ≤ 1 := by
  simp only [s1Points, List.mem_filter, mem_grid, decide_eq_true_eq]
  constructor
  · intro h; exact ⟨h.1.1, h.1.2, h.2.1, h.2.2⟩
  · intro h; exact ⟨⟨h.1, h.2.1⟩, h.2.2.1, h.2.2.2⟩

/-- S1: the feasible integer points are exactly the 13 of `s1Points`, with
x3 = 5/2 − x0 − x2/4 and x1 = −10⁶·x3. -/
theorem S1_feasible_iff (x0 x1 x2 x3 : Rat) :
    S1Feasible x0 x1 x2 x3 ↔
      ∃ p ∈ s1Points, x0 = p.1 ∧ x2 = p.2 ∧ x3 = s1x3 p.1 p.2 ∧ x1 = -10 ^ 6 * x3 := by
  constructor
  · rintro ⟨h0, h2, hl1, hu1, hl3, hu3, r1, r2⟩
    obtain ⟨a, ha, rfl⟩ := isIntIn_nat x0 h0
    obtain ⟨b, hb, rfl⟩ := isIntIn_nat x2 h2
    have e3 : x3 = s1x3 a b := by unfold s1x3; grind
    refine ⟨(a, b), (mem_s1Points a b).mpr ⟨ha, hb, by grind, by grind⟩, rfl, rfl, e3, by grind⟩
  · rintro ⟨⟨a, b⟩, hp, rfl, rfl, e3, e1⟩
    obtain ⟨ha, hb, h3l, h3u⟩ := (mem_s1Points a b).mp hp
    refine ⟨nat_isIntIn a ha, nat_isIntIn b hb, by grind, by grind, by grind, by grind, ?_, by grind⟩
    rw [e3]; unfold s1x3; grind

/-- The cut of S1 with every term: `Σ γ_j·t_j`, `t = (x0, x1 + 10⁶, x2, x3)`. -/
def s1cut (x0 x1 x2 x3 : Rat) : Rat := s1g0 * x0 + s1g1 * (x1 + 10 ^ 6) + s1g2 * x2 + s1g3 * x3

theorem S1_cut_on_points :
    ∀ p ∈ s1Points, 1 ≤ s1cut p.1 (-10 ^ 6 * s1x3 p.1 p.2) p.2 (s1x3 p.1 p.2) := by
  decide +kernel

/-- S1: the whole row's cut holds at every feasible integer point. -/
theorem S1_cut_valid (x0 x1 x2 x3 : Rat) (h : S1Feasible x0 x1 x2 x3) : 1 ≤ s1cut x0 x1 x2 x3 := by
  obtain ⟨p, hp, e0, e2, e3, e1⟩ := (S1_feasible_iff x0 x1 x2 x3).mp h
  rw [e1, e3, e0, e2]
  exact S1_cut_on_points p hp

/-- S1: the plain formula without x1's term is violated at a feasible integer point by exactly
1/10⁶. -/
theorem S1_plain_violated :
    S1Feasible 2 (-500000) 0 (1 / 2) ∧
    1 - ((1 / 2) * 0 + (1999998 / 10 ^ 6) * (1 / 2)) = (1 : Rat) / 10 ^ 6 := by
  refine ⟨(S1_feasible_iff _ _ _ _).mpr ⟨(2, 0), by decide +kernel, by decide +kernel,
    by decide +kernel, by decide +kernel, by decide +kernel⟩, by decide +kernel⟩

/-- The floor, the range and t* of x1, the two costs and what the drop takes off. -/
def s1floor : Rat := 2 / 10 ^ 6 * s1g3
def s1R : Rat := 10 ^ 6 - (-10 ^ 6)
def s1tstar : Rat := 0 - (-10 ^ 6)
def s1dropCost : Rat := s1g1 * (s1R - s1tstar)
def s1raiseCost : Rat := (s1floor - s1g1) * s1tstar
def s1dropped : Rat := s1g1 * s1R

theorem S1_small_term :
    s1g1 < s1floor ∧ s1R = 2 * 10 ^ 6 ∧ s1tstar = 10 ^ 6 ∧
    s1dropCost = s1g1 * 10 ^ 6 ∧ s1raiseCost = (s1floor - s1g1) * 10 ^ 6 ∧
    s1dropCost < s1raiseCost ∧
    s1dropped = 2 / 500001 ∧
    qabs (s1dropped - 3999992 / 10 ^ 12) ≤ 1 / 10 ^ 6 * (3999992 / 10 ^ 12) := by
  decide +kernel

/-- The cut after the drop, at a point of the grid: `γ(x2)·x2 + γ(x3)·x3`. -/
def s1after (a b : Nat) : Rat := s1g2 * b + s1g3 * s1x3 a b

theorem S1_after_drop : ∀ p ∈ s1Points, 1 - s1dropped ≤ s1after p.1 p.2 := by decide +kernel

/-- S1: the cut after the drop holds at every feasible integer point. -/
theorem S1_after_drop_valid (x0 x1 x2 x3 : Rat) (h : S1Feasible x0 x1 x2 x3) :
    1 - s1dropped ≤ s1g2 * x2 + s1g3 * x3 := by
  obtain ⟨p, hp, _, e2, e3, _⟩ := (S1_feasible_iff x0 x1 x2 x3).mp h
  rw [e3, e2]
  exact S1_after_drop p hp

def s1leastSlack : Rat := 2499997 / 499999999998

theorem S1_least_slack :
    (∀ p ∈ s1Points, s1leastSlack ≤ s1after p.1 p.2 - (1 - s1dropped)) ∧
    s1after 2 0 - (1 - s1dropped) = s1leastSlack ∧ (2, 0) ∈ s1Points ∧
    qabs (s1leastSlack - 5 / 10 ^ 6) ≤ 1 / 10 ^ 2 * (5 / 10 ^ 6) := by decide +kernel

/-- S1: at the LP point (5/2, 0, 0, 0), t2 = t3 = 0 and the cut after the drop is violated by
`1 − dropped`. -/
theorem S1_lp_point :
    (1 - s1dropped) - (s1g2 * 0 + s1g3 * 0) = 1 - s1dropped ∧
    qabs ((1 - s1dropped) - 999996 / 10 ^ 6) ≤ 1 / 10 ^ 6 := by decide +kernel

/-! ### S2 "Healthy" -/

def s2rho : List Rat := [1, -third]
def s2cols : List (List Rat) := [[1, 0], [1, 3], [1 / 4, 0], [0, -1], [1, 0]]
def s2bounds (W : Rat) : List Rat := [0, -W, 0, 0, 0]
def s2sides : List Rat := [5 / 2, 0]

theorem S2_entries : s2cols.map (dotL s2rho) = ([1, 1 / 2 ^ 54, 1 / 4, third, 1] : List Rat) := by
  decide +kernel

def s2beta (W : Rat) : Rat := betaOf s2rho s2cols (s2bounds W) s2sides
def s2f0 (W : Rat) : Rat := fract (s2beta W)
def s2g1 (W : Rat) : Rat := gammaCont (1 / 2 ^ 54) (s2f0 W)
def s2dropped (W : Rat) : Rat := s2g1 W * (W - (-W))

theorem S2_W1e9 :
    s2beta (10 ^ 9) = 5 / 2 + 10 ^ 9 / 2 ^ 54 ∧
    s2f0 (10 ^ 9) = 1 / 2 + 10 ^ 9 / 2 ^ 54 ∧
    qabs (s2f0 (10 ^ 9) - 5000000555111512 / 10 ^ 16) < 1 / 10 ^ 15 ∧
    s2g1 (10 ^ 9) = (1 / 2 ^ 54) / s2f0 (10 ^ 9) ∧
    s2dropped (10 ^ 9) = s2g1 (10 ^ 9) * (2 * 10 ^ 9) ∧
    qabs (s2dropped (10 ^ 9) - 22204 / 10 ^ 11) ≤ 1 / 10 ^ 4 * (22204 / 10 ^ 11) := by
  decide +kernel

theorem S2_W1e15 :
    qabs (s2f0 (10 ^ 15) - 5555111512312578 / 10 ^ 16) < 1 / 10 ^ 12 ∧
    s2dropped (10 ^ 15) = s2g1 (10 ^ 15) * (2 * 10 ^ 15) ∧
    qabs (s2dropped (10 ^ 15) - 199856 / 10 ^ 6) ≤ 1 / 10 ^ 5 * (199856 / 10 ^ 6) := by
  decide +kernel

theorem S2_W1e12 : 1 - 3 / 10 ^ 4 < 1 - s2dropped (10 ^ 12) := by decide +kernel

/-! ### S3 "The gap of the first design" -/

def s3c (K : Rat) : Rat := 1 - third * K
def s3cols (K : Rat) : List (List Rat) := [[1, 0], [1, 3], [1 / 4, 0], [s3c K, -K]]

/-- The entries, for every K: x3's is `c + third·K = 1` by algebra. -/
theorem S3_entries (K : Rat) : (s3cols K).map (dotL s2rho) = ([1, 1 / 2 ^ 54, 1 / 4, 1] : List Rat) := by
  simp only [s3cols, List.map_cons, List.map_nil, dotL, s2rho, s3c, List.cons.injEq, and_true]
  refine ⟨by grind, ?_, by grind, by grind⟩
  have := third_times_three
  grind

theorem S3_beta (K : Rat) :
    betaOf s2rho (s3cols K) [0, 0, 0, 0] [5 / 2, 0] = 5 / 2 ∧
    fract (betaOf s2rho (s3cols K) [0, 0, 0, 0] [5 / 2, 0]) = 1 / 2 := by
  have e : betaOf s2rho (s3cols K) [0, 0, 0, 0] [5 / 2, 0] = 5 / 2 := by
    simp only [betaOf, s3cols, List.map_cons, List.map_nil, dotL, s2rho]; grind
  rw [e]
  exact ⟨rfl, by decide +kernel⟩

theorem S3_gammas :
    gammaInt 1 (1 / 2) = 0 ∧ gammaCont (1 / 2 ^ 54) (1 / 2) = 1 / 2 ^ 53 ∧
    gammaInt (1 / 4) (1 / 2) = 1 / 2 ∧ gammaCont 1 (1 / 2) = 2 := by decide +kernel

/-- x3 and x1 at the grid point (x0, x2) = (a, b): from the two rows. -/
def s3x3 (K : Rat) (a b : Nat) : Rat := (5 / 2 - (a : Rat) - (b : Rat) / 4) / (K / 3 + s3c K)
def s3x1 (K : Rat) (a b : Nat) : Rat := K * s3x3 K a b / 3

/-- The point (x0, x2) = (a, b) of the grid is feasible: both rows hold and the bounds of x1,
x3 hold. -/
def S3Feasible (K : Rat) (a b : Nat) : Prop :=
  (a : Rat) + s3x1 K a b + (b : Rat) / 4 + s3c K * s3x3 K a b = 5 / 2 ∧
  3 * s3x1 K a b - K * s3x3 K a b = 0 ∧
  0 ≤ s3x1 K a b ∧ 0 ≤ s3x3 K a b ∧ s3x3 K a b ≤ 10

instance (K : Rat) (a b : Nat) : Decidable (S3Feasible K a b) := by
  unfold S3Feasible; exact inferInstance

/-- The first design's cut, violated at (2, x1, 0, x3). -/
def s3gap (K : Rat) : Rat := 1 - ((1 / 2) * (0 : Nat) + 2 * s3x3 K 2 0)

theorem S3_gap_K32 :
    S3Feasible (2 ^ 32) 2 0 ∧ s3gap (2 ^ 32) = 1 / 12582913 ∧
    qabs (s3gap (2 ^ 32) - 79 / 10 ^ 9) ≤ 1 / 10 ^ 2 * (79 / 10 ^ 9) := by decide +kernel

/-- REFUTED as worded: at K = 2⁴⁰ the violation is 1/49153 = 2.0345e-5, which is NOT within
1e-2 relative of 2.0e-5 (it is 1.72 % above it). -/
theorem S3_gap_K40_refuted :
    S3Feasible (2 ^ 40) 2 0 ∧ s3gap (2 ^ 40) = 1 / 49153 ∧
    ¬ (qabs (s3gap (2 ^ 40) - 2 / 10 ^ 5) ≤ 1 / 10 ^ 2 * (2 / 10 ^ 5)) := by decide +kernel

/-- The corrected statement: within 1e-2 relative of 2.03e-5, and within 2e-2 relative of
2.0e-5. -/
theorem S3_gap_K40_corrected :
    qabs (s3gap (2 ^ 40) - 203 / 10 ^ 7) ≤ 1 / 10 ^ 2 * (203 / 10 ^ 7) ∧
    qabs (s3gap (2 ^ 40) - 2 / 10 ^ 5) ≤ 2 / 10 ^ 2 * (2 / 10 ^ 5) := by decide +kernel

/-- The whole row's cut `(1/2⁵³)·x1 + (1/2)·x2 + 2·x3`, and the same with x1's coefficient
raised to the floor `2e-6 × 2`. -/
def s3cut (K : Rat) (a b : Nat) : Rat := (1 / 2 ^ 53) * s3x1 K a b + (1 / 2) * b + 2 * s3x3 K a b
def s3floor : Rat := 2 / 10 ^ 6 * 2
def s3cutRaised (K : Rat) (a b : Nat) : Rat := s3floor * s3x1 K a b + (1 / 2) * b + 2 * s3x3 K a b

theorem S3_whole_row_K32 :
    s3floor = 4 / 10 ^ 6 ∧
    ∀ p ∈ grid, 0 ≤ s3x3 (2 ^ 32) p.1 p.2 → s3x3 (2 ^ 32) p.1 p.2 ≤ 10 →
      S3Feasible (2 ^ 32) p.1 p.2 ∧ 1 ≤ s3cut (2 ^ 32) p.1 p.2 ∧ 1 ≤ s3cutRaised (2 ^ 32) p.1 p.2 := by
  decide +kernel

theorem S3_whole_row_K40 :
    ∀ p ∈ grid, 0 ≤ s3x3 (2 ^ 40) p.1 p.2 → s3x3 (2 ^ 40) p.1 p.2 ≤ 10 →
      S3Feasible (2 ^ 40) p.1 p.2 ∧ 1 ≤ s3cut (2 ^ 40) p.1 p.2 ∧ 1 ≤ s3cutRaised (2 ^ 40) p.1 p.2 := by
  decide +kernel

/-- The grid conditions of S3 are not vacuous: 21 of the 121 points have x3 ∈ [0, 10]. -/
theorem S3_grid_count :
    (grid.filter (fun p => decide (0 ≤ s3x3 (2 ^ 32) p.1 p.2 ∧ s3x3 (2 ^ 32) p.1 p.2 ≤ 10))).length = 21 ∧
    (grid.filter (fun p => decide (0 ≤ s3x3 (2 ^ 40) p.1 p.2 ∧ s3x3 (2 ^ 40) p.1 p.2 ≤ 10))).length = 21 := by
  decide +kernel

end CutAccounting

#print axioms CutAccounting.qabs_nonneg
#print axioms CutAccounting.le_qabs
#print axioms CutAccounting.neg_le_qabs
#print axioms CutAccounting.qabs_le
#print axioms CutAccounting.qabs_le_iff
#print axioms CutAccounting.qabs_add_le
#print axioms CutAccounting.qabs_of_nonneg
#print axioms CutAccounting.qabs_of_neg
#print axioms CutAccounting.qabs_mul_le
#print axioms CutAccounting.step_identity
#print axioms CutAccounting.step_invariant
#print axioms CutAccounting.run_invariant
#print axioms CutAccounting.qabs_zero
#print axioms CutAccounting.start_ok
#print axioms CutAccounting.trace_take
#print axioms CutAccounting.A1b_every_prefix
#print axioms CutAccounting.A1_entry
#print axioms CutAccounting.upward_chain
#print axioms CutAccounting.stepOf_ok
#print axioms CutAccounting.exactSum_betaPairs
#print axioms CutAccounting.A1c_beta
#print axioms CutAccounting.qabs_neg
#print axioms CutAccounting.betaExact_close
#print axioms CutAccounting.A1d_beta_exact_entries
#print axioms CutAccounting.minTerm_le
#print axioms CutAccounting.le_maxTerm
#print axioms CutAccounting.optSum_cons_some
#print axioms CutAccounting.A2_minAct_le
#print axioms CutAccounting.A2_le_maxAct
#print axioms CutAccounting.A2b_lower
#print axioms CutAccounting.A2b_upper
#print axioms CutAccounting.lhs_append
#print axioms CutAccounting.lhs_split
#print axioms CutAccounting.A3a_drop
#print axioms CutAccounting.A3a_drop_any
#print axioms CutAccounting.A3b_raise
#print axioms CutAccounting.A3c_drop_cost
#print axioms CutAccounting.A3c_raise_cost
#print axioms CutAccounting.term_ok
#print axioms CutAccounting.sums_ok
#print axioms CutAccounting.A3d_many
#print axioms CutAccounting.A3d_many_any
#print axioms CutAccounting.A3e_spread
#print axioms CutAccounting.A3e_spread_2e6
#print axioms CutAccounting.mem_leftAfter
#print axioms CutAccounting.kept_in_leftAfter
#print axioms CutAccounting.A3e_largest_unchanged
#print axioms CutAccounting.A3f_trivial
#print axioms CutAccounting.A4a_drop_pos
#print axioms CutAccounting.A4a_drop_neg
#print axioms CutAccounting.A4b_raise_pos
#print axioms CutAccounting.A4b_raise_neg
#print axioms CutAccounting.A4c_drop_pos
#print axioms CutAccounting.A4c_drop_neg
#print axioms CutAccounting.A4c_raise_pos
#print axioms CutAccounting.A4c_raise_neg
#print axioms CutAccounting.cterm_ok
#print axioms CutAccounting.lhs_moves
#print axioms CutAccounting.A4d_cleaned
#print axioms CutAccounting.A4d_covers_A4ab
#print axioms CutAccounting.third_times_three
#print axioms CutAccounting.mem_grid
#print axioms CutAccounting.isIntIn_nat
#print axioms CutAccounting.nat_isIntIn
#print axioms CutAccounting.S1_entries
#print axioms CutAccounting.S1_beta
#print axioms CutAccounting.S1_gammas
#print axioms CutAccounting.S1_gammas_close
#print axioms CutAccounting.S1_points
#print axioms CutAccounting.S1_count
#print axioms CutAccounting.mem_s1Points
#print axioms CutAccounting.S1_feasible_iff
#print axioms CutAccounting.S1_cut_on_points
#print axioms CutAccounting.S1_cut_valid
#print axioms CutAccounting.S1_plain_violated
#print axioms CutAccounting.S1_small_term
#print axioms CutAccounting.S1_after_drop
#print axioms CutAccounting.S1_after_drop_valid
#print axioms CutAccounting.S1_least_slack
#print axioms CutAccounting.S1_lp_point
#print axioms CutAccounting.S2_entries
#print axioms CutAccounting.S2_W1e9
#print axioms CutAccounting.S2_W1e15
#print axioms CutAccounting.S2_W1e12
#print axioms CutAccounting.S3_entries
#print axioms CutAccounting.S3_beta
#print axioms CutAccounting.S3_gammas
#print axioms CutAccounting.S3_gap_K32
#print axioms CutAccounting.S3_gap_K40_refuted
#print axioms CutAccounting.S3_gap_K40_corrected
#print axioms CutAccounting.S3_whole_row_K32
#print axioms CutAccounting.S3_whole_row_K40
#print axioms CutAccounting.S3_grid_count
