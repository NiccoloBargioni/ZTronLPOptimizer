/-
  ResidualRefinementLoop.lean — exact-arithmetic model of the loop that calls the simplex
  engine's `residualCorrection()` up to `residualRefinementPasses = 3` times.

  `residualCorrection()` (1) measures the infinity norm of the residual of the current point,
  (2) applies one correction step to the point, and (3) returns the norm measured *before* the
  correction.  If the measured residual is not finite it returns infinity and corrects nothing.
  The loop (Swift):

      var previous = Double.infinity
      for _ in 0..<3 {
          let residual = residualCorrection()   // measures the current point, then corrects it
          guard residual.isFinite, residual <= previous / 4 else { break }
          previous = residual
      }

  and an alternative (T8) that keeps a point only once a later call has measured it:

      var kept = x
      var previous = Double.infinity
      for _ in 0..<3 {
          let candidate = x
          let residual = residualCorrection()   // measures `candidate`, then moves on
          guard residual.isFinite, residual <= previous / 4 else { break }
          kept = candidate
          previous = residual
      }
      x = kept

  Everything here is over `Rat`; there is no floating point.

  Core Lean only (no Mathlib).  Check with:  lean verification/lean/ResidualRefinementLoop.lean

  Encoding.
  * A `System P` has points `P`, one correction `c : P → P`, the residual norm `ρ : P → Rat`
    and `fin : P → Bool` (the residual of the point is finite).
  * One call at `p` (`call S p`) returns `(some (ρ p), c p)` when `fin p`, and `(none, p)`
    otherwise: `none` is infinity, and the point is not corrected.
  * `previous : Option Rat`, `none` = infinity.  `accepts r previous` is the guard
    `residual.isFinite && residual <= previous / 4`: false when `r = none`; true when
    `r = some _` and `previous = none` (a quarter of infinity is infinity); `r ≤ q / 4` when
    `previous = some q`.
  * `loop S n previous p` runs `n` passes from point `p` and returns (final point, number of
    calls).  `run S n p = loop S n none p`.  `measured S n none p` is the list of the values the
    calls returned, in order; its length is the number of calls (`measured_length`).
  * `keepLoop S n previous kept x` / `keepRun S n p` is the T8 loop; the point it returns is the
    final `kept` (the Swift ends with `x = kept`).
  * `p1 = c p0`, `p2 = c p1`, `p3 = c p2`; `iter c k p` is `c` applied `k` times.
  * `|q|` is the local definition `qabs q`.

  Map: theorem → what it says about the loop.
  * T1 `three_passes_make_one_to_three_calls` (from the general `loop_calls_bounds`) — 1 to 3
    calls.  Proved as stated.
  * T2 `three_passes_unrolled` — the unrolled form.  Proved as stated.
  * T3 `three_calls_iff`, `second_correction_is_applied` — three calls exactly when
    `fin p0 ∧ fin p1 ∧ ρ p1 ≤ ρ p0 / 4`; when `fin p0 ∧ fin p1` the result is `p2` or `p3`
    whatever `ρ p1` is.  The parenthetical "the result is never `p1`", read literally as
    `result ≠ p1`, is FALSE: `result_can_equal_p1` (an exact correction already exact at `p1`,
    so `p3 = p2 = p1`).  What holds is that the second correction has been applied:
    `result = p2 ∨ result = p3` (`second_correction_is_applied`).
  * T4 `exact_correction_loop` — exact correction: 3 calls, result `c p0`, residual 0.
    Proved as stated.
  * T5 `contracting_correction_loop` — contracting correction: 3 calls, result `p3`,
    `ρ result ≤ ρ p0 / 64`.  Proved as stated; `contracting_correction_loop_without_sign` shows
    the hypothesis `0 ≤ ρ p` is not needed.
  * T6 `loop_can_end_above_its_start` — counterexample: `P = Rat`, `ρ = |·|`, `c p = 2p`,
    `p0 = 1`: two calls, result `4`, residual `4 > 1`.  Refutes "ρ result ≤ ρ p0" by design.
  * T7 `result_residual_not_determined_by_measurements` — two systems on `Nat` with
    `c k = k + 1`, residuals `16, 1, 1/8` on `0, 1, 2` and `0` resp. `100` on `3`: both make 3
    calls, return point 3, the calls return the same three values `16, 1, 1/8`, and the
    residuals of the results are `0` and `100`.
  * T8 (the loop that keeps only measured points)
    (a) `keep_three_passes_make_one_to_three_calls` — proved as stated;
        `keep_three_passes_unrolled` is its unrolled form.
    (b) `keep_result_is_p0_p1_or_p2` — the result is one of `p0, p1, p2`.  "Never `p3`" read
        literally as `result ≠ p3` is false whenever `p3` happens to equal `p0`, `p1` or `p2`
        (e.g. under T4's hypotheses `p3 = p1`); what is proved is membership in
        `{p0, p1, p2}`: the result is the start corrected at most twice, never three times.
    (c) `keep_result_residual_bound` — `result = iter c k p0` with `k ≤ 2` and
        `ρ result ≤ ρ p0 / 4^k`, which needs no sign hypothesis (stronger than asked), and
        `keep_result_not_above_start` — with `0 ≤ ρ p` for all `p`, `ρ result ≤ ρ p0`.
    (d) `keep_on_the_doubling_system` — on T6's system: 2 calls, result `p0 = 1`.
    (e) `keep_exact_correction` — under T4's hypotheses (only `0 ≤ ρ p0` is needed, not
        `0 < ρ p0`): 3 calls, result `c p0`, residual 0; `keep_exact_correction_positive` is
        (e) as stated.
    (f) `keep_exact_correction_at_zero` — under T4's hypotheses with `ρ p0 = 0`: 3 calls, the
        result is `p0` itself (since `c p0 = p0`), residual 0.

  Model decisions.  A non-finite residual returns `none` and leaves the point unchanged, so the
  guard fails and the loop breaks after that call; the call is counted.  The residual of a
  finite point is `ρ p`, a rational, so "finite" is only `fin p`.  Nothing is weakened: the two
  literal readings refuted above are stated next to the precise forms that hold.
-/

namespace ResidualRefinementLoop

/-! ## Definitions -/

/-- A system: points `P`, one correction `c`, the residual norm `ρ`, and finiteness `fin`. -/
structure System (P : Type) where
  c : P → P
  ρ : P → Rat
  fin : P → Bool

/-- One call of `residualCorrection()` at `p`: the returned value (`none` = infinity) and the
point afterwards. -/
def call {P : Type} (S : System P) (p : P) : Option Rat × P :=
  if S.fin p then (some (S.ρ p), S.c p) else (none, p)

/-- The guard `residual.isFinite && residual <= previous / 4` (`none` = infinity). -/
def accepts : Option Rat → Option Rat → Bool
  | none, _ => false
  | some _, none => true
  | some r, some q => decide (r ≤ q / 4)

/-- `n` passes of the loop from point `p`: (final point, number of calls). -/
def loop {P : Type} (S : System P) : Nat → Option Rat → P → P × Nat
  | 0, _, p => (p, 0)
  | n + 1, previous, p =>
    let out := call S p
    if accepts out.1 previous then
      let rest := loop S n out.1 out.2
      (rest.1, rest.2 + 1)
    else (out.2, 1)

/-- The loop as the engine starts it: `previous = infinity`. -/
def run {P : Type} (S : System P) (n : Nat) (p : P) : P × Nat := loop S n none p

/-- The values the calls of `loop S n previous p` returned, in order. -/
def measured {P : Type} (S : System P) : Nat → Option Rat → P → List (Option Rat)
  | 0, _, _ => []
  | n + 1, previous, p =>
    let out := call S p
    if accepts out.1 previous then out.1 :: measured S n out.1 out.2 else [out.1]

/-- T8: the loop that keeps a point only once a call has measured it and the guard passed. -/
def keepLoop {P : Type} (S : System P) : Nat → Option Rat → P → P → P × Nat
  | 0, _, kept, _ => (kept, 0)
  | n + 1, previous, kept, x =>
    let candidate := x
    let out := call S x
    if accepts out.1 previous then
      let rest := keepLoop S n out.1 candidate out.2
      (rest.1, rest.2 + 1)
    else (kept, 1)

/-- T8 as the engine starts it: `kept = x`, `previous = infinity`. -/
def keepRun {P : Type} (S : System P) (n : Nat) (p : P) : P × Nat := keepLoop S n none p p

/-- `iter c k p` applies `c` to `p` `k` times. -/
def iter {P : Type} (c : P → P) : Nat → P → P
  | 0, p => p
  | k + 1, p => c (iter c k p)

/-- `qabs q` is the absolute value `|q|` of a rational. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-! ## General facts -/

theorem qabs_of_nonneg (q : Rat) (h : 0 ≤ q) : qabs q = q := by
  unfold qabs; grind

theorem qabs_zero : qabs 0 = 0 := qabs_of_nonneg 0 (by grind)
theorem qabs_one : qabs 1 = 1 := qabs_of_nonneg 1 (by grind)
theorem qabs_two : qabs 2 = 2 := qabs_of_nonneg 2 (by grind)
theorem qabs_four : qabs 4 = 4 := qabs_of_nonneg 4 (by grind)

/-- The list of measured values has one entry per call. -/
theorem measured_length {P : Type} (S : System P) :
    ∀ (n : Nat) (previous : Option Rat) (p : P),
      (measured S n previous p).length = (loop S n previous p).2 := by
  intro n
  induction n with
  | zero => intro previous p; rfl
  | succ n ih =>
    intro previous p
    simp only [measured, loop]
    split <;> simp [ih]

/-- `n + 1` passes make at least one and at most `n + 1` calls. -/
theorem loop_calls_bounds {P : Type} (S : System P) :
    ∀ (n : Nat) (previous : Option Rat) (p : P),
      1 ≤ (loop S (n + 1) previous p).2 ∧ (loop S (n + 1) previous p).2 ≤ n + 1 := by
  intro n
  induction n with
  | zero =>
    intro previous p
    simp only [loop]
    split <;> simp
  | succ n ih =>
    intro previous p
    simp only [loop] at ih ⊢
    split
    · have := (ih (call S p).1 (call S p).2).2
      constructor <;> omega
    · simp

/-! ## T1, T2, T3: the three-pass loop -/

/-- T1: three passes make at least one and at most three calls. -/
theorem three_passes_make_one_to_three_calls {P : Type} (S : System P) (p0 : P) :
    1 ≤ (run S 3 p0).2 ∧ (run S 3 p0).2 ≤ 3 :=
  loop_calls_bounds S 2 none p0

/-- T2: the unrolled form of three passes. -/
theorem three_passes_unrolled {P : Type} (S : System P) (p0 : P) :
    let p1 := S.c p0
    let p2 := S.c p1
    let p3 := S.c p2
    run S 3 p0 =
      if S.fin p0 = false then (p0, 1)
      else if S.fin p1 = false then (p1, 2)
      else if ¬ (S.ρ p1 ≤ S.ρ p0 / 4) then (p2, 2)
      else if S.fin p2 = true then (p3, 3)
      else (p2, 3) := by
  intro p1 p2 p3
  cases h0 : S.fin p0 <;> cases h1 : S.fin p1 <;> cases h2 : S.fin p2 <;>
    by_cases hq : S.ρ p1 ≤ S.ρ p0 / 4 <;>
    simp [run, loop, call, accepts, p1, p2, p3, h0, h1, h2, hq] at * <;>
    simp_all

/-- T3: three calls are made exactly when `fin p0`, `fin p1` and `ρ p1 ≤ ρ p0 / 4`. -/
theorem three_calls_iff {P : Type} (S : System P) (p0 : P) :
    (run S 3 p0).2 = 3 ↔
      (S.fin p0 = true ∧ S.fin (S.c p0) = true ∧ S.ρ (S.c p0) ≤ S.ρ p0 / 4) := by
  rw [three_passes_unrolled]
  cases h0 : S.fin p0 <;> cases h1 : S.fin (S.c p0) <;> cases h2 : S.fin (S.c (S.c p0)) <;>
    by_cases hq : S.ρ (S.c p0) ≤ S.ρ p0 / 4 <;> simp [hq]

/-- T3 (second part): when `fin p0` and `fin p1`, the second correction is applied whatever
`ρ p1` is: the result is `p2` or `p3`. -/
theorem second_correction_is_applied {P : Type} (S : System P) (p0 : P)
    (h0 : S.fin p0 = true) (h1 : S.fin (S.c p0) = true) :
    (run S 3 p0).1 = S.c (S.c p0) ∨ (run S 3 p0).1 = S.c (S.c (S.c p0)) := by
  rw [three_passes_unrolled]
  by_cases hq : S.ρ (S.c p0) ≤ S.ρ p0 / 4
  · cases S.fin (S.c (S.c p0)) <;> simp [h0, h1, hq]
  · simp [h0, h1, hq]

/-- T3 (literal reading refuted): with `fin p0` and `fin p1` the result can still equal `p1`,
when the correction leaves `p1` unchanged.  Here `P = Rat`, `c = fun _ => 0` (exact),
`ρ = |·|`, `p0 = 1`, so `p1 = p2 = p3 = 0`. -/
theorem result_can_equal_p1 :
    let S : System Rat := ⟨fun _ => 0, qabs, fun _ => true⟩
    S.fin 1 = true ∧ S.fin (S.c 1) = true ∧ (run S 3 1).1 = S.c 1 := by
  intro S
  refine ⟨rfl, rfl, ?_⟩
  have hq : qabs 0 ≤ qabs 1 / 4 := by rw [qabs_one, qabs_zero]; grind
  rw [three_passes_unrolled]
  simp [S, hq]

/-! ## T4, T5: exact and contracting corrections -/

/-- T4: an exact correction (`ρ (c p) = 0`, and `c` fixes points of residual 0): three calls,
the result is `c p0`, and its residual is 0. -/
theorem exact_correction_loop {P : Type} (S : System P) (p0 : P)
    (hfin : ∀ p, S.fin p = true) (hexact : ∀ p, S.ρ (S.c p) = 0)
    (hfix : ∀ p, S.ρ p = 0 → S.c p = p) (hnonneg : 0 ≤ S.ρ p0) :
    (run S 3 p0).2 = 3 ∧ (run S 3 p0).1 = S.c p0 ∧ S.ρ (run S 3 p0).1 = 0 := by
  have hp2 : S.c (S.c p0) = S.c p0 := hfix _ (hexact p0)
  have hq : (0 : Rat) ≤ S.ρ p0 / 4 := by grind
  rw [three_passes_unrolled]
  simp [hfin, hq, hp2, hexact]

/-- T5 without the sign hypothesis: `ρ (c p) ≤ ρ p / 4` alone gives three calls, result `p3`
and `ρ result ≤ ρ p0 / 64`. -/
theorem contracting_correction_loop_without_sign {P : Type} (S : System P) (p0 : P)
    (hfin : ∀ p, S.fin p = true) (hcontr : ∀ p, S.ρ (S.c p) ≤ S.ρ p / 4) :
    (run S 3 p0).2 = 3 ∧ (run S 3 p0).1 = S.c (S.c (S.c p0)) ∧
      S.ρ (run S 3 p0).1 ≤ S.ρ p0 / 64 := by
  have h1 := hcontr p0
  have h2 := hcontr (S.c p0)
  have h3 := hcontr (S.c (S.c p0))
  have e : run S 3 p0 = (S.c (S.c (S.c p0)), 3) := by
    rw [three_passes_unrolled]; simp [hfin, h1]
  rw [e]
  exact ⟨rfl, rfl, by grind⟩

/-- T5: a contracting correction (`0 ≤ ρ p`, `ρ (c p) ≤ ρ p / 4`): three calls and
`ρ result ≤ ρ p0 / 64`. -/
theorem contracting_correction_loop {P : Type} (S : System P) (p0 : P)
    (hfin : ∀ p, S.fin p = true) (_hnonneg : ∀ p, 0 ≤ S.ρ p)
    (hcontr : ∀ p, S.ρ (S.c p) ≤ S.ρ p / 4) :
    (run S 3 p0).2 = 3 ∧ S.ρ (run S 3 p0).1 ≤ S.ρ p0 / 64 := by
  have h := contracting_correction_loop_without_sign S p0 hfin hcontr
  exact ⟨h.1, h.2.2⟩

/-! ## T6, T7: what the loop does not guarantee -/

/-- The system of T6: `P = Rat`, `ρ = |·|`, `c p = 2p`, every point finite.  This `c` is the
step `x ← x + δ` with `B'·δ = −r`, solved with the factor `B' = −1` of the wrong matrix when
`B = 1`: `r = x`, `δ = x`, so `x ← 2x` (`ResidualCorrection.lean`,
`a_wrong_factor_can_raise_the_residual`). -/
def doubling : System Rat := ⟨fun p => 2 * p, qabs, fun _ => true⟩

/-- T6: the loop can end above its start.  From `p0 = 1`: the first call returns `1` and
moves to `2`; the second returns `2 > 1/4`, moves to `4`, and the loop breaks.  Two calls,
result `4`, residual `4 > 1`. -/
theorem loop_can_end_above_its_start :
    run doubling 3 1 = (4, 2) ∧ doubling.ρ (run doubling 3 1).1 = 4 ∧
      doubling.ρ 1 < doubling.ρ (run doubling 3 1).1 := by
  have hq : ¬ (qabs 2 ≤ qabs 1 / 4) := by rw [qabs_one, qabs_two]; grind
  have hr : run doubling 3 1 = (4, 2) := by
    rw [three_passes_unrolled]
    have h4 : (2 : Rat) * 2 = 4 := by grind
    simp [doubling, hq, h4]
  refine ⟨hr, ?_, ?_⟩
  · rw [hr]; exact qabs_four
  · rw [hr]; show qabs 1 < qabs 4; rw [qabs_one, qabs_four]; grind

/-- T7, system A: `c k = k + 1`, residuals `16, 1, 1/8` on `0, 1, 2`, and `0` from `3` on. -/
def systemA : System Nat :=
  ⟨fun k => k + 1,
   fun k => if k = 0 then 16 else if k = 1 then 1 else if k = 2 then 1 / 8 else 0,
   fun _ => true⟩

/-- T7, system B: as A on `0, 1, 2`, and `100` from `3` on. -/
def systemB : System Nat :=
  ⟨fun k => k + 1,
   fun k => if k = 0 then 16 else if k = 1 then 1 else if k = 2 then 1 / 8 else 100,
   fun _ => true⟩

/-- T7: the residual of the result is not determined by what the loop measured.  Both systems
agree on points 0, 1, 2; both loops make 3 calls and return point 3; the calls return the
same values `16, 1, 1/8`; the residuals of the results are `0` and `100`. -/
theorem result_residual_not_determined_by_measurements :
    (∀ k, k ≤ 2 → systemA.ρ k = systemB.ρ k) ∧
    run systemA 3 0 = (3, 3) ∧ run systemB 3 0 = (3, 3) ∧
    measured systemA 3 none 0 = [some 16, some 1, some (1 / 8)] ∧
    measured systemB 3 none 0 = [some 16, some 1, some (1 / 8)] ∧
    systemA.ρ (run systemA 3 0).1 = 0 ∧ systemB.ρ (run systemB 3 0).1 = 100 := by
  have q1 : (1 : Rat) ≤ 16 / 4 := by grind
  have q2 : (1 / 8 : Rat) ≤ 1 / 4 := by grind
  have hA : run systemA 3 0 = (3, 3) := by
    rw [three_passes_unrolled]; simp [systemA, q1]
  have hB : run systemB 3 0 = (3, 3) := by
    rw [three_passes_unrolled]; simp [systemB, q1]
  refine ⟨?_, hA, hB, ?_, ?_, ?_, ?_⟩
  · intro k hk
    simp only [systemA, systemB]
    by_cases h0 : k = 0
    · simp [h0]
    by_cases h1 : k = 1
    · simp [h1]
    have h2 : k = 2 := by omega
    simp [h2]
  · simp [measured, call, accepts, systemA, q1, q2]
  · simp [measured, call, accepts, systemB, q1, q2]
  · rw [hA]; simp [systemA]
  · rw [hB]; simp [systemB]

/-! ## T8: the loop that keeps only measured points -/

/-- T8: the unrolled form of three passes of the keeping loop. -/
theorem keep_three_passes_unrolled {P : Type} (S : System P) (p0 : P) :
    let p1 := S.c p0
    let p2 := S.c p1
    keepRun S 3 p0 =
      if S.fin p0 = false then (p0, 1)
      else if S.fin p1 = false then (p0, 2)
      else if ¬ (S.ρ p1 ≤ S.ρ p0 / 4) then (p0, 2)
      else if S.fin p2 = false then (p1, 3)
      else if ¬ (S.ρ p2 ≤ S.ρ p1 / 4) then (p1, 3)
      else (p2, 3) := by
  intro p1 p2
  cases h0 : S.fin p0 <;> cases h1 : S.fin p1 <;> cases h2 : S.fin p2 <;>
    by_cases hq : S.ρ p1 ≤ S.ρ p0 / 4 <;> by_cases hq' : S.ρ p2 ≤ S.ρ p1 / 4 <;>
    simp [keepRun, keepLoop, call, accepts, p1, p2, h0, h1, h2, hq, hq'] at * <;>
    simp_all

/-- T8 (a): three passes of the keeping loop make one to three calls. -/
theorem keep_three_passes_make_one_to_three_calls {P : Type} (S : System P) (p0 : P) :
    1 ≤ (keepRun S 3 p0).2 ∧ (keepRun S 3 p0).2 ≤ 3 := by
  rw [keep_three_passes_unrolled]
  split <;> (try split) <;> (try split) <;> (try split) <;> (try split) <;> simp

/-- T8 (c), precise form (no sign hypothesis needed): the result is `iter c k p0` for some
`k ≤ 2`, and `ρ result ≤ ρ p0 / 4^k`. -/
theorem keep_result_residual_bound {P : Type} (S : System P) (p0 : P) :
    ∃ k, k ≤ 2 ∧ (keepRun S 3 p0).1 = iter S.c k p0 ∧
      S.ρ (keepRun S 3 p0).1 ≤ S.ρ p0 / 4 ^ k := by
  rw [keep_three_passes_unrolled]
  have k0 : S.ρ p0 ≤ S.ρ p0 / 4 ^ 0 := by grind
  by_cases h0 : S.fin p0 = false
  · exact ⟨0, by omega, by simp [h0, iter], by simp [h0] <;> grind⟩
  by_cases h1 : S.fin (S.c p0) = false
  · exact ⟨0, by omega, by simp [h0, h1, iter], by simp [h0, h1] <;> grind⟩
  by_cases hq : S.ρ (S.c p0) ≤ S.ρ p0 / 4
  · have k1 : S.ρ (S.c p0) ≤ S.ρ p0 / 4 ^ 1 := by grind
    by_cases h2 : S.fin (S.c (S.c p0)) = false
    · exact ⟨1, by omega, by simp [h0, h1, hq, h2, iter], by simp [h0, h1, hq, h2] <;> grind⟩
    by_cases hq' : S.ρ (S.c (S.c p0)) ≤ S.ρ (S.c p0) / 4
    · have k2 : S.ρ (S.c (S.c p0)) ≤ S.ρ p0 / 4 ^ 2 := by grind
      exact ⟨2, by omega, by simp [h0, h1, hq, h2, hq', iter],
        by simp [h0, h1, hq, h2, hq'] <;> grind⟩
    · exact ⟨1, by omega, by simp [h0, h1, hq, h2, hq', iter],
        by simp [h0, h1, hq, h2, hq'] <;> grind⟩
  · exact ⟨0, by omega, by simp [h0, h1, hq, iter], by simp [h0, h1, hq] <;> grind⟩

/-- T8 (b): the result of the keeping loop is `p0`, `p1` or `p2`: the start corrected at most
twice. -/
theorem keep_result_is_p0_p1_or_p2 {P : Type} (S : System P) (p0 : P) :
    (keepRun S 3 p0).1 = p0 ∨ (keepRun S 3 p0).1 = S.c p0 ∨
      (keepRun S 3 p0).1 = S.c (S.c p0) := by
  obtain ⟨k, hk, he, _⟩ := keep_result_residual_bound S p0
  rw [he]
  match k, hk with
  | 0, _ => exact Or.inl rfl
  | 1, _ => exact Or.inr (Or.inl rfl)
  | 2, _ => exact Or.inr (Or.inr rfl)

/-- T8 (c): with `0 ≤ ρ p` for every `p`, the keeping loop never ends above its start. -/
theorem keep_result_not_above_start {P : Type} (S : System P) (p0 : P)
    (hnonneg : ∀ p, 0 ≤ S.ρ p) :
    S.ρ (keepRun S 3 p0).1 ≤ S.ρ p0 := by
  obtain ⟨k, hk, _, hb⟩ := keep_result_residual_bound S p0
  have h := hnonneg p0
  match k, hk with
  | 0, _ => grind
  | 1, _ => grind
  | 2, _ => grind

/-- T8 (d): on the system of T6 the keeping loop makes two calls and returns `p0 = 1`. -/
theorem keep_on_the_doubling_system : keepRun doubling 3 1 = (1, 2) := by
  have hq : ¬ (qabs 2 ≤ qabs 1 / 4) := by rw [qabs_one, qabs_two]; grind
  rw [keep_three_passes_unrolled]
  simp [doubling, hq]

/-- T8 (e), general form: under T4's hypotheses the keeping loop makes three calls, its result
is `c p0`, and the residual of the result is 0 (`0 ≤ ρ p0` suffices). -/
theorem keep_exact_correction {P : Type} (S : System P) (p0 : P)
    (hfin : ∀ p, S.fin p = true) (hexact : ∀ p, S.ρ (S.c p) = 0)
    (hfix : ∀ p, S.ρ p = 0 → S.c p = p) (hnonneg : 0 ≤ S.ρ p0) :
    (keepRun S 3 p0).2 = 3 ∧ (keepRun S 3 p0).1 = S.c p0 ∧
      S.ρ (keepRun S 3 p0).1 = 0 := by
  have hp2 : S.c (S.c p0) = S.c p0 := hfix _ (hexact p0)
  have hq : (0 : Rat) ≤ S.ρ p0 / 4 := by grind
  have hq' : (0 : Rat) ≤ 0 / 4 := by grind
  rw [keep_three_passes_unrolled]
  simp [hfin, hq, hp2, hq', hexact]

/-- T8 (e) as stated: under T4's hypotheses with `0 < ρ p0`, the result has residual 0. -/
theorem keep_exact_correction_positive {P : Type} (S : System P) (p0 : P)
    (hfin : ∀ p, S.fin p = true) (hexact : ∀ p, S.ρ (S.c p) = 0)
    (hfix : ∀ p, S.ρ p = 0 → S.c p = p) (hpos : 0 < S.ρ p0) :
    S.ρ (keepRun S 3 p0).1 = 0 :=
  (keep_exact_correction S p0 hfin hexact hfix (by grind)).2.2

/-- T8 (f): under T4's hypotheses with `ρ p0 = 0`, the keeping loop makes three calls and
returns `p0` itself (`c p0 = p0`), whose residual is 0. -/
theorem keep_exact_correction_at_zero {P : Type} (S : System P) (p0 : P)
    (hfin : ∀ p, S.fin p = true) (hexact : ∀ p, S.ρ (S.c p) = 0)
    (hfix : ∀ p, S.ρ p = 0 → S.c p = p) (hzero : S.ρ p0 = 0) :
    (keepRun S 3 p0).2 = 3 ∧ (keepRun S 3 p0).1 = p0 ∧ S.ρ (keepRun S 3 p0).1 = 0 := by
  have h := keep_exact_correction S p0 hfin hexact hfix (by grind)
  have hp1 : S.c p0 = p0 := hfix p0 hzero
  exact ⟨h.1, by rw [h.2.1, hp1], h.2.2⟩

end ResidualRefinementLoop

#print axioms ResidualRefinementLoop.qabs_of_nonneg
#print axioms ResidualRefinementLoop.qabs_zero
#print axioms ResidualRefinementLoop.qabs_one
#print axioms ResidualRefinementLoop.qabs_two
#print axioms ResidualRefinementLoop.qabs_four
#print axioms ResidualRefinementLoop.measured_length
#print axioms ResidualRefinementLoop.loop_calls_bounds
#print axioms ResidualRefinementLoop.three_passes_make_one_to_three_calls
#print axioms ResidualRefinementLoop.three_passes_unrolled
#print axioms ResidualRefinementLoop.three_calls_iff
#print axioms ResidualRefinementLoop.second_correction_is_applied
#print axioms ResidualRefinementLoop.result_can_equal_p1
#print axioms ResidualRefinementLoop.exact_correction_loop
#print axioms ResidualRefinementLoop.contracting_correction_loop_without_sign
#print axioms ResidualRefinementLoop.contracting_correction_loop
#print axioms ResidualRefinementLoop.loop_can_end_above_its_start
#print axioms ResidualRefinementLoop.result_residual_not_determined_by_measurements
#print axioms ResidualRefinementLoop.keep_three_passes_unrolled
#print axioms ResidualRefinementLoop.keep_three_passes_make_one_to_three_calls
#print axioms ResidualRefinementLoop.keep_result_residual_bound
#print axioms ResidualRefinementLoop.keep_result_is_p0_p1_or_p2
#print axioms ResidualRefinementLoop.keep_result_not_above_start
#print axioms ResidualRefinementLoop.keep_on_the_doubling_system
#print axioms ResidualRefinementLoop.keep_exact_correction
#print axioms ResidualRefinementLoop.keep_exact_correction_positive
#print axioms ResidualRefinementLoop.keep_exact_correction_at_zero
