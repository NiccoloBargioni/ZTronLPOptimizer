/-
  CutSearch.lean: the mathematics behind handing the LP of a cut loop over to the tree search
  when the loop's slack cuts are dropped, in exact arithmetic over `Rat`.

  The model.  A mixed-integer problem in minimization form over n columns: cost `c`, column
  bounds `l ≤ x ≤ u` (FINITE rationals here: no bound is missing).  There are m rows, each
  written `a_i · x ≥ r_i` (a `≤` row is a negated one, a range row two of them), and each
  carries a group `g i`: `own` (the problem's rows O), `kept` (the kept cuts K) or `dropped`
  (the dropped cuts D).  A point is `Fin n → Rat`.
  * `Fall M x`  : x in the box, every row (O, K and D) satisfied: "the LP with every cut".
  * `Fkept M x` : x in the box, the rows of O and K satisfied: "the LP the tree gets".
  * `ValidP M P`: every point of `P` ("the integer points of the problem") is in the box and
    satisfies O, K and D (the cuts are valid).
  * A node is a box `lB ≤ x ≤ uB` (`InBox lB uB`) inside the root box (`SubBox`).
  * `red M y j = c_j − Σ_i a_ij y_i` (the reduced costs over all rows), `lowTerm` the term of
    column j in z, `zval M y = Σ_i y_i r_i + Σ_{d_j>0} d_j l_j + Σ_{d_j<0} d_j u_j`.

  Results (all proved; none weakened silently).
  * S1 `S1_root_bound`: a lower bound of c·x over the LP with every cut is one over P.  So
        the bound of the LP with every cut may stand as the root bound of a tree whose LP
        has only the kept cuts.
  * S2 `S2_node_bound`: with b as in S1 and `dual` a lower bound over Fkept ∩ B, for every
        obj, `max(b, min(obj, dual))` is a lower bound over P ∩ B.  (`SubBox` is not needed.)
  * S3 `S3a_reduced_cost_lower`, `S3b_reduced_cost_upper`: with y ≥ 0 on every row, for
        every x in Fall, `c·x ≥ z + d_k (x_k − l_k)` when d_k > 0 and
        `c·x ≥ z + (−d_k)(u_k − x_k)` when d_k < 0.  `S3_fix_lower`, `S3_fix_upper`: every x
        of P with c·x ≤ cutoff meets `x_k ≤ l_k + (cutoff − z)/d_k` (d_k > 0), resp.
        `u_k − (cutoff − z)/(−d_k) ≤ x_k` (d_k < 0): a fixing computed from the multipliers of
        the LP with every cut removes no point of P at or below the cutoff.
        Core: `reduced_cost_core`, which needs only y_i (a_i·x − r_i) ≥ 0 on every row.
  * S4 REFUTED as stated: `S4_refuted` (and the numbers in `S4_counterexample`): one column,
        0 ≤ x ≤ 10, c = 2, no row of O or K, one dropped cut x ≥ 2 with y = 1: d = 1, z = 2,
        x = 0 is in Fkept and c·x = 0 < 2 = z + d (x − l).  The same numbers with cutoff 2:
        x = 1 is in Fkept, c·x = 2 ≤ 2, and the fixing x ≤ 0 + (2 − 2)/1 = 0 removes it.
        Repaired: `S4a_repaired`, `S4b_repaired`: if y_i = 0 on every row of D, S3(a) and
        S3(b) hold for every x of Fkept.
  * S5 `S5_removed_above_cutoff`: under S3's hypotheses, a point x of P ∩ B that the fixing
        `x_k ≤ l_k + (cutoff − z)/d_k` (d_k > 0) removes has c·x > cutoff (B is not used);
        `S5_removed_above_cutoff_upper` is the d_k < 0 side.  So `cutoff` is a valid bound
        of what a fixing removed.
  * S6 `running_get` (the i-th running bound is max(b0, bs[0], …, bs[i])),
        `S6_increasing` (the bounds of the rounds whose running bound rises form a strictly
        increasing list), `S6_above_start` (each is > b0), `S6_last_is_final` (when the list
        is non-empty its last element is the final running bound `bs.foldl max b0`).
        The search emits one bound event per such round.

  Self-contained; core Lean only (no Mathlib, no `sorry`, no extra axioms).  Copied from
  DroppedCuts.lean (namespace changed): `sumN`, `sumN_add`, `sumN_mul`, `sumN_zero`,
  `sumN_sub`, `sumN_le`, `sumN_exchange`, `sumN_single`; `cost_split` is adapted from it.
  Compile with the 4.36.0 binary directly.
-/

namespace CutSearch

/-! # Helpers (copied from DroppedCuts.lean) -/

/-- `sumN n f` is `f 0 + … + f (n-1)`. -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

theorem sumN_add : ∀ (n : Nat) (f g : Fin n → Rat),
    sumN n (fun j => f j + g j) = sumN n f + sumN n g := by
  intro n
  induction n with
  | zero => intro f g; show (0 : Rat) = 0 + 0; grind
  | succ n ih =>
    intro f g
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]
    grind

theorem sumN_mul : ∀ (n : Nat) (k : Rat) (f : Fin n → Rat),
    sumN n (fun j => k * f j) = k * sumN n f := by
  intro n
  induction n with
  | zero => intro k f; simp [sumN]
  | succ n ih =>
    intro k f
    simp only [sumN]
    rw [ih k (fun i => f i.castSucc)]
    grind

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

theorem sumN_sub (n : Nat) (f g : Fin n → Rat) :
    sumN n (fun j => f j - g j) = sumN n f - sumN n g := by
  have h := sumN_add n f (fun j => (-1) * g j)
  have e : (fun j => f j + (-1) * g j) = (fun j => f j - g j) := by funext j; grind
  rw [e] at h; rw [h, sumN_mul]; grind

theorem sumN_le : ∀ (n : Nat) (f g : Fin n → Rat), (∀ j, f j ≤ g j) → sumN n f ≤ sumN n g := by
  intro n
  induction n with
  | zero => intro f g _; exact Rat.le_refl
  | succ n ih =>
    intro f g h
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    grind

/-- The exchange of sums: `Σ_i r_i·(Σ_j A_ij·x_j) = Σ_j (Σ_i A_ij·r_i)·x_j`. -/
theorem sumN_exchange : ∀ (m n : Nat) (A : Fin m → Fin n → Rat) (r : Fin m → Rat)
    (x : Fin n → Rat),
    sumN m (fun i => r i * sumN n (fun j => A i j * x j)) =
    sumN n (fun j => sumN m (fun i => A i j * r i) * x j) := by
  intro m
  induction m with
  | zero =>
    intro n A r x
    have h := sumN_mul n 0 x
    simp only [sumN]
    grind
  | succ m ih =>
    intro n A r x
    have h := ih n (fun i => A i.castSucc) (fun i => r i.castSucc) x
    simp only [sumN]
    rw [h]
    have e : (fun j => (sumN m (fun i => A i.castSucc j * r i.castSucc) +
        A (Fin.last m) j * r (Fin.last m)) * x j) =
        (fun j => sumN m (fun i => A i.castSucc j * r i.castSucc) * x j +
          r (Fin.last m) * (A (Fin.last m) j * x j)) := by
      funext j; grind
    rw [e, sumN_add, sumN_mul]

/-- A sum with one nonzero term (the term of `j0`). -/
theorem sumN_single : ∀ (n : Nat) (j0 : Fin n) (x : Fin n → Rat),
    sumN n (fun j => (if j = j0 then 1 else 0) * x j) = x j0 := by
  intro n
  induction n with
  | zero => intro j0; exact j0.elim0
  | succ n ih =>
    intro j0 x
    simp only [sumN]
    by_cases hl : j0 = Fin.last n
    · subst hl
      have e : (fun i : Fin n => (if i.castSucc = Fin.last n then (1 : Rat) else 0) *
          x i.castSucc) = (fun _ => 0) := by
        funext i
        have : i.castSucc ≠ Fin.last n := by
          intro h; have := congrArg Fin.val h; simp at this; omega
        simp [this]
      rw [e, sumN_zero]; simp <;> grind
    · have hlt : j0.val < n := by
        have := j0.isLt
        have : j0.val ≠ n := fun h => hl (Fin.ext (by simp [h]))
        omega
      have hj : j0 = (⟨j0.val, hlt⟩ : Fin n).castSucc := Fin.ext rfl
      have e : (fun i : Fin n => (if i.castSucc = j0 then (1 : Rat) else 0) * x i.castSucc) =
          (fun i => (if i = ⟨j0.val, hlt⟩ then 1 else 0) * (fun i => x i.castSucc) i) := by
        funext i
        have : (i.castSucc = j0) = (i = ⟨j0.val, hlt⟩) := by simp [Fin.ext_iff]
        simp only [this]
      rw [e, ih ⟨j0.val, hlt⟩ (fun i => x i.castSucc), ← hj]
      have : ¬ Fin.last n = j0 := fun h => hl h.symm
      simp [this] <;> grind

/-- A sum of nonnegative terms is at least any one of them. -/
theorem sumN_ge_term (n : Nat) (f : Fin n → Rat) (hf : ∀ j, 0 ≤ f j) (k : Fin n) :
    f k ≤ sumN n f := by
  have hs := sumN_single n k f
  have h := sumN_le n (fun _ => 0) (fun j => f j - (if j = k then 1 else 0) * f j)
    (fun j => by
      by_cases hj : j = k
      · simp [hj]; grind
      · simp [hj]; have := hf j; grind)
  rw [sumN_zero, sumN_sub, hs] at h
  grind

/-! # The setting -/

/-- The group of a row: the problem's own rows O, the kept cuts K, the dropped cuts D. -/
inductive Group | own | kept | dropped
  deriving DecidableEq

/-- Minimize c·x, rows `a_i · x ≥ r_i` labelled by group, finite bounds `l ≤ x ≤ u`. -/
structure MIP (m n : Nat) where
  c : Fin n → Rat
  l : Fin n → Rat
  u : Fin n → Rat
  A : Fin m → Fin n → Rat
  r : Fin m → Rat
  g : Fin m → Group

variable {m n : Nat}

/-- The objective c·x. -/
def cx (M : MIP m n) (x : Fin n → Rat) : Rat := sumN n (fun j => M.c j * x j)

/-- The activity a_i · x of row i. -/
def act (M : MIP m n) (x : Fin n → Rat) (i : Fin m) : Rat := sumN n (fun j => M.A i j * x j)

/-- x lies in the box `lo ≤ x ≤ up`. -/
def InBox (lo up : Fin n → Rat) (x : Fin n → Rat) : Prop := ∀ j, lo j ≤ x j ∧ x j ≤ up j

/-- The LP with every cut: the box, O, K and D. -/
def Fall (M : MIP m n) (x : Fin n → Rat) : Prop :=
  InBox M.l M.u x ∧ ∀ i, M.r i ≤ act M x i

/-- The LP the tree gets: the box, O and K (the rows of D are not imposed). -/
def Fkept (M : MIP m n) (x : Fin n → Rat) : Prop :=
  InBox M.l M.u x ∧ ∀ i, M.g i ≠ .dropped → M.r i ≤ act M x i

/-- The integer points: in the box, satisfying O, and every cut of K and D is valid. -/
def ValidP (M : MIP m n) (P : (Fin n → Rat) → Prop) : Prop := ∀ x, P x → Fall M x

/-- A node's box `lB ≤ x ≤ uB` inside the root box. -/
def SubBox (M : MIP m n) (lB uB : Fin n → Rat) : Prop := ∀ j, M.l j ≤ lB j ∧ uB j ≤ M.u j

theorem Fall_Fkept (M : MIP m n) (x : Fin n → Rat) (h : Fall M x) : Fkept M x :=
  ⟨h.1, fun i _ => h.2 i⟩

/-- The reduced cost of column j over all the rows: d_j = c_j − Σ_i a_ij y_i. -/
def red (M : MIP m n) (y : Fin m → Rat) (j : Fin n) : Rat :=
  M.c j - sumN m (fun i => M.A i j * y i)

/-- Column j's term of z: d·l if d > 0, d·u if d < 0, 0 if d = 0. -/
def lowTerm (d lo up : Rat) : Rat := if 0 < d then d * lo else if d < 0 then d * up else 0

/-- z = y·r + Σ_{d_j>0} d_j l_j + Σ_{d_j<0} d_j u_j. -/
def zval (M : MIP m n) (y : Fin m → Rat) : Rat :=
  sumN m (fun i => y i * M.r i) + sumN n (fun j => lowTerm (red M y j) (M.l j) (M.u j))

/-! # S1, S2: the bounds -/

/-- S1: a lower bound of c·x over the LP with every cut is a lower bound over P. -/
theorem S1_root_bound (M : MIP m n) (P : (Fin n → Rat) → Prop) (hP : ValidP M P) (b : Rat)
    (hb : ∀ x, Fall M x → b ≤ cx M x) : ∀ x, P x → b ≤ cx M x :=
  fun x hx => hb x (hP x hx)

/-- S2: b as in S1, `dual` a lower bound over Fkept ∩ B; for every obj,
`max(b, min(obj, dual))` is a lower bound over P ∩ B. -/
theorem S2_node_bound (M : MIP m n) (P : (Fin n → Rat) → Prop) (hP : ValidP M P) (b : Rat)
    (hb : ∀ x, Fall M x → b ≤ cx M x) (lB uB : Fin n → Rat) (dual : Rat)
    (hdual : ∀ x, Fkept M x → InBox lB uB x → dual ≤ cx M x) (obj : Rat) :
    ∀ x, P x → InBox lB uB x → max b (min obj dual) ≤ cx M x := by
  intro x hx hB
  have h1 := S1_root_bound M P hP b hb x hx
  have h2 := hdual x (Fall_Fkept M x (hP x hx)) hB
  grind

/-! # S3: reduced-cost fixing with the multipliers of the LP with every cut -/

/-- c·x = Σ_j d_j x_j + Σ_i y_i (a_i·x). -/
theorem cost_split (M : MIP m n) (y : Fin m → Rat) (x : Fin n → Rat) :
    cx M x = sumN n (fun j => red M y j * x j) + sumN m (fun i => y i * act M x i) := by
  have hx := sumN_exchange m n M.A y x
  simp only [act, cx]; rw [hx, ← sumN_add]
  congr 1; funext j; simp only [red]; grind

/-- Column j's term of z is at most d·x_j for x_j in [lo, up]. -/
theorem lowTerm_le (d lo up v : Rat) (hl : lo ≤ v) (hu : v ≤ up) : lowTerm d lo up ≤ d * v := by
  unfold lowTerm
  by_cases hp : 0 < d
  · simp only [hp, ite_true]
    have := Rat.mul_nonneg (show 0 ≤ d by grind) (show 0 ≤ v - lo by grind)
    grind
  · by_cases hn : d < 0
    · simp only [hp, hn, ite_true, ite_false]
      have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ up - v by grind)
      grind
    · simp only [hp, hn, ite_false]
      have : d = 0 := by grind
      subst this; grind

/-- The core: if x is in the box and y_i (a_i·x − r_i) ≥ 0 on every row, then
c·x − z ≥ d_k x_k − (column k's term of z) for every column k. -/
theorem reduced_cost_core (M : MIP m n) (y : Fin m → Rat) (x : Fin n → Rat)
    (hbox : InBox M.l M.u x) (hrow : ∀ i, 0 ≤ y i * (act M x i - M.r i)) (k : Fin n) :
    zval M y + (red M y k * x k - lowTerm (red M y k) (M.l k) (M.u k)) ≤ cx M x := by
  have hcol : ∀ j, 0 ≤ red M y j * x j - lowTerm (red M y j) (M.l j) (M.u j) := fun j => by
    have := lowTerm_le (red M y j) (M.l j) (M.u j) (x j) (hbox j).1 (hbox j).2; grind
  have h1 := sumN_ge_term n _ hcol k
  have h2 := sumN_le m (fun _ => 0) _ hrow
  rw [sumN_zero] at h2
  have e1 : (fun i => y i * (act M x i - M.r i)) =
      (fun i => y i * act M x i - y i * M.r i) := by funext i; grind
  rw [e1, sumN_sub] at h2
  rw [sumN_sub] at h1
  rw [cost_split M y x]
  simp only [zval]
  grind

theorem lowTerm_pos (d lo up : Rat) (h : 0 < d) : lowTerm d lo up = d * lo := by
  simp [lowTerm, h]

theorem lowTerm_neg (d lo up : Rat) (h : d < 0) : lowTerm d lo up = d * up := by
  have : ¬ 0 < d := by grind
  simp [lowTerm, h, this]

/-- The rows' part of the core holds on Fall when y ≥ 0. -/
theorem rows_of_Fall (M : MIP m n) (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i) (x : Fin n → Rat)
    (hx : Fall M x) : ∀ i, 0 ≤ y i * (act M x i - M.r i) :=
  fun i => Rat.mul_nonneg (hy i) (by have := hx.2 i; grind)

/-- S3(a): d_k > 0 gives c·x ≥ z + d_k (x_k − l_k) on the LP with every cut. -/
theorem S3a_reduced_cost_lower (M : MIP m n) (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i)
    (x : Fin n → Rat) (hx : Fall M x) (k : Fin n) (hd : 0 < red M y k) :
    zval M y + red M y k * (x k - M.l k) ≤ cx M x := by
  have h := reduced_cost_core M y x hx.1 (rows_of_Fall M y hy x hx) k
  rw [lowTerm_pos _ _ _ hd] at h
  grind

/-- S3(b): d_k < 0 gives c·x ≥ z + (−d_k)(u_k − x_k) on the LP with every cut. -/
theorem S3b_reduced_cost_upper (M : MIP m n) (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i)
    (x : Fin n → Rat) (hx : Fall M x) (k : Fin n) (hd : red M y k < 0) :
    zval M y + (-red M y k) * (M.u k - x k) ≤ cx M x := by
  have h := reduced_cost_core M y x hx.1 (rows_of_Fall M y hy x hx) k
  rw [lowTerm_neg _ _ _ hd] at h
  grind

/-- `d·a ≤ b` with `d > 0` gives `a ≤ b/d`. -/
theorem le_div_of_mul_le (a b d : Rat) (hd : 0 < d) (h : d * a ≤ b) : a ≤ b / d := by
  apply Rat.not_lt.mp
  intro hlt
  have := (Rat.div_lt_iff hd).mp hlt
  grind

/-- S3, consequence (d_k > 0): every x of P with c·x ≤ cutoff meets the fixing
`x_k ≤ l_k + (cutoff − z)/d_k`. -/
theorem S3_fix_lower (M : MIP m n) (P : (Fin n → Rat) → Prop) (hP : ValidP M P)
    (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i) (cutoff : Rat) (x : Fin n → Rat) (hx : P x)
    (hcut : cx M x ≤ cutoff) (k : Fin n) (hd : 0 < red M y k) :
    x k ≤ M.l k + (cutoff - zval M y) / red M y k := by
  have h := S3a_reduced_cost_lower M y hy x (hP x hx) k hd
  have := le_div_of_mul_le (x k - M.l k) (cutoff - zval M y) (red M y k) hd (by grind)
  grind

/-- S3, consequence (d_k < 0): every x of P with c·x ≤ cutoff meets the fixing
`u_k − (cutoff − z)/(−d_k) ≤ x_k`. -/
theorem S3_fix_upper (M : MIP m n) (P : (Fin n → Rat) → Prop) (hP : ValidP M P)
    (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i) (cutoff : Rat) (x : Fin n → Rat) (hx : P x)
    (hcut : cx M x ≤ cutoff) (k : Fin n) (hd : red M y k < 0) :
    M.u k - (cutoff - zval M y) / (-red M y k) ≤ x k := by
  have h := S3b_reduced_cost_upper M y hy x (hP x hx) k hd
  have := le_div_of_mul_le (M.u k - x k) (cutoff - zval M y) (-red M y k) (by grind) (by grind)
  grind

/-! # S4: the same bound over the LP the tree gets -/

/-- The counterexample: one column 0 ≤ x ≤ 10, c = 2, one dropped cut x ≥ 2. -/
def exM : MIP 1 1 :=
  { c := fun _ => 2, l := fun _ => 0, u := fun _ => 10, A := fun _ _ => 1, r := fun _ => 2,
    g := fun _ => .dropped }

def exY : Fin 1 → Rat := fun _ => 1

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  show sumN 0 (fun i => f i.castSucc) + f (Fin.last 0) = f 0
  show (0 : Rat) + f (Fin.last 0) = f 0
  rw [Rat.zero_add]; rfl

theorem ex_red : red exM exY 0 = 1 := by
  simp only [red, sumN_one, exM, exY]; grind

theorem ex_zval : zval exM exY = 2 := by
  simp only [zval, sumN_one]
  rw [ex_red, lowTerm_pos _ _ _ (by grind)]
  simp only [exM, exY]; grind

theorem ex_cx (v : Rat) : cx exM (fun _ => v) = 2 * v := by
  simp only [cx, sumN_one, exM]

/-- S4, the numbers: y = 1 ≥ 0, d = 1 > 0, z = 2; x = 0 is in Fkept (not in Fall) and
c·x = 0 < 2 = z + d (x − l).  With cutoff 2, x = 1 is in Fkept with c·x = 2 ≤ 2, and the
fixing `x ≤ l + (cutoff − z)/d = 0` removes it. -/
theorem S4_counterexample :
    (∀ i, 0 ≤ exY i) ∧ red exM exY 0 = 1 ∧ zval exM exY = 2 ∧
    Fkept exM (fun _ => 0) ∧ ¬ Fall exM (fun _ => 0) ∧
    cx exM (fun _ => 0) = 0 ∧
    cx exM (fun _ => 0) < zval exM exY + red exM exY 0 * ((fun _ => (0 : Rat)) 0 - exM.l 0) ∧
    Fkept exM (fun _ => 1) ∧ cx exM (fun _ => 1) ≤ 2 ∧
    exM.l 0 + (2 - zval exM exY) / red exM exY 0 < (fun _ => (1 : Rat)) 0 := by
  refine ⟨fun _ => by simp [exY]; grind, ex_red, ex_zval, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · refine ⟨fun _ => ?_, fun i hi => absurd rfl hi⟩
    simp only [exM]; grind
  · intro h
    have := h.2 0
    simp only [act, sumN_one, exM] at this
    grind
  · rw [ex_cx]; grind
  · rw [ex_cx, ex_zval, ex_red]; simp only [exM]; grind
  · refine ⟨fun _ => ?_, fun i hi => absurd rfl hi⟩
    simp only [exM]; grind
  · rw [ex_cx]; grind
  · rw [ex_zval, ex_red]; simp only [exM]
    show (0 : Rat) + (2 - 2) / 1 < 1
    grind

/-- S4 refuted: S3(a) over Fkept with the same y, d, z is false. -/
theorem S4_refuted :
    ¬ (∀ (m n : Nat) (M : MIP m n) (y : Fin m → Rat), (∀ i, 0 ≤ y i) →
        ∀ x, Fkept M x → ∀ k, 0 < red M y k →
          zval M y + red M y k * (x k - M.l k) ≤ cx M x) := by
  intro h
  have ⟨hy, hr, _, hk, _, _, hlt, _⟩ := S4_counterexample
  have := h 1 1 exM exY hy (fun _ => 0) hk 0 (by rw [hr]; grind)
  grind

/-- The rows' part of the core holds on Fkept when y ≥ 0 and y = 0 on every row of D. -/
theorem rows_of_Fkept (M : MIP m n) (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i)
    (hyD : ∀ i, M.g i = .dropped → y i = 0) (x : Fin n → Rat) (hx : Fkept M x) :
    ∀ i, 0 ≤ y i * (act M x i - M.r i) := by
  intro i
  by_cases hg : M.g i = .dropped
  · rw [hyD i hg]; grind
  · exact Rat.mul_nonneg (hy i) (by have := hx.2 i hg; grind)

/-- S4 repaired, (a): with y = 0 on every row of D, S3(a) holds on Fkept. -/
theorem S4a_repaired (M : MIP m n) (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i)
    (hyD : ∀ i, M.g i = .dropped → y i = 0)
    (x : Fin n → Rat) (hx : Fkept M x) (k : Fin n) (hd : 0 < red M y k) :
    zval M y + red M y k * (x k - M.l k) ≤ cx M x := by
  have h := reduced_cost_core M y x hx.1 (rows_of_Fkept M y hy hyD x hx) k
  rw [lowTerm_pos _ _ _ hd] at h
  grind

/-- S4 repaired, (b): with y = 0 on every row of D, S3(b) holds on Fkept. -/
theorem S4b_repaired (M : MIP m n) (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i)
    (hyD : ∀ i, M.g i = .dropped → y i = 0)
    (x : Fin n → Rat) (hx : Fkept M x) (k : Fin n) (hd : red M y k < 0) :
    zval M y + (-red M y k) * (M.u k - x k) ≤ cx M x := by
  have h := reduced_cost_core M y x hx.1 (rows_of_Fkept M y hy hyD x hx) k
  rw [lowTerm_neg _ _ _ hd] at h
  grind

/-! # S5: what a fixing removes lies above the cutoff -/

/-- S5: a point of P ∩ B removed by the fixing `x_k ≤ l_k + (cutoff − z)/d_k` (d_k > 0) has
c·x > cutoff. -/
theorem S5_removed_above_cutoff (M : MIP m n) (P : (Fin n → Rat) → Prop) (hP : ValidP M P)
    (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i) (cutoff : Rat) (lB uB : Fin n → Rat)
    (x : Fin n → Rat) (hx : P x) (_hB : InBox lB uB x) (k : Fin n) (hd : 0 < red M y k)
    (hrem : M.l k + (cutoff - zval M y) / red M y k < x k) : cutoff < cx M x := by
  apply Rat.not_le.mp
  intro hle
  have := S3_fix_lower M P hP y hy cutoff x hx hle k hd
  grind

/-- S5, the other side (d_k < 0): a point removed by `u_k − (cutoff − z)/(−d_k) ≤ x_k` has
c·x > cutoff. -/
theorem S5_removed_above_cutoff_upper (M : MIP m n) (P : (Fin n → Rat) → Prop)
    (hP : ValidP M P) (y : Fin m → Rat) (hy : ∀ i, 0 ≤ y i) (cutoff : Rat)
    (lB uB : Fin n → Rat) (x : Fin n → Rat) (hx : P x) (_hB : InBox lB uB x) (k : Fin n)
    (hd : red M y k < 0) (hrem : x k < M.u k - (cutoff - zval M y) / (-red M y k)) :
    cutoff < cx M x := by
  apply Rat.not_le.mp
  intro hle
  have := S3_fix_upper M P hP y hy cutoff x hx hle k hd
  grind

/-! # S6: the running maximum and its rises -/

/-- The running bounds after each round: max(b0, bs[0], …, bs[i]) for i = 0, 1, …. -/
def running : Rat → List Rat → List Rat
  | _, [] => []
  | cur, b :: bs => max cur b :: running (max cur b) bs

/-- The elements of a list strictly above the element before them (the first compared with
`prev`). -/
def rises : Rat → List Rat → List Rat
  | _, [] => []
  | prev, r :: rs => if prev < r then r :: rises r rs else rises r rs

/-- The bound events: the running bounds of the rounds whose running bound rose. -/
def events (b0 : Rat) (bs : List Rat) : List Rat := rises b0 (running b0 bs)

/-- The final running bound. -/
def final (b0 : Rat) (bs : List Rat) : Rat := bs.foldl max b0

theorem events_cons (b0 b : Rat) (bs : List Rat) :
    events b0 (b :: bs) =
      if b0 < max b0 b then max b0 b :: events (max b0 b) bs else events (max b0 b) bs := rfl

/-- The i-th running bound is max(b0, bs[0], …, bs[i]). -/
theorem running_get : ∀ (bs : List Rat) (b0 : Rat) (i : Nat), i < bs.length →
    (running b0 bs)[i]? = some ((bs.take (i + 1)).foldl max b0)
  | [], _, _, h => absurd h (by simp)
  | b :: bs, b0, 0, _ => by simp [running]
  | b :: bs, b0, i + 1, h => by
    have := running_get bs (max b0 b) i (by simp at h; omega)
    simp only [running, List.getElem?_cons_succ, this, List.take_succ_cons, List.foldl_cons]

/-- S6: every event is above the start. -/
theorem S6_above_start : ∀ (bs : List Rat) (b0 : Rat) (e : Rat), e ∈ events b0 bs → b0 < e
  | [], _, _, h => by simp [events, running, rises] at h
  | b :: bs, b0, e, h => by
    rw [events_cons] at h
    have ih := S6_above_start bs (max b0 b) e
    split at h
    · rcases List.mem_cons.mp h with h | h
      · grind
      · have := ih h; grind
    · have := ih h; grind

/-- S6: the events are strictly increasing. -/
theorem S6_increasing : ∀ (bs : List Rat) (b0 : Rat), (events b0 bs).Pairwise (· < ·)
  | [], _ => by simp [events, running, rises]
  | b :: bs, b0 => by
    rw [events_cons]
    split
    · exact List.pairwise_cons.mpr
        ⟨fun e he => S6_above_start bs (max b0 b) e he, S6_increasing bs (max b0 b)⟩
    · exact S6_increasing bs (max b0 b)

theorem final_of_no_events : ∀ (bs : List Rat) (b0 : Rat), events b0 bs = [] → final b0 bs = b0
  | [], _, _ => rfl
  | b :: bs, b0, h => by
    rw [events_cons] at h
    split at h
    · exact absurd h (List.cons_ne_nil _ _)
    · have := final_of_no_events bs (max b0 b) h
      simp only [final, List.foldl_cons] at this ⊢
      grind

/-- S6: when there is an event, the last one is the final running bound. -/
theorem S6_last_is_final : ∀ (bs : List Rat) (b0 : Rat) (h : events b0 bs ≠ []),
    (events b0 bs).getLast h = final b0 bs
  | [], _, h => absurd rfl h
  | b :: bs, b0, h => by
    have hf : final b0 (b :: bs) = final (max b0 b) bs := rfl
    rw [hf]
    by_cases hlt : b0 < max b0 b
    · have e := events_cons b0 b bs
      simp only [hlt, ite_true] at e
      simp only [e]
      by_cases hn : events (max b0 b) bs = []
      · simp only [hn, List.getLast_singleton]
        exact (final_of_no_events bs (max b0 b) hn).symm
      · rw [List.getLast_cons hn]
        exact S6_last_is_final bs (max b0 b) hn
    · have e := events_cons b0 b bs
      simp only [hlt, ite_false] at e
      simp only [e]
      have hn : events (max b0 b) bs ≠ [] := by rw [← e]; exact h
      exact S6_last_is_final bs (max b0 b) hn

end CutSearch

#print axioms CutSearch.S1_root_bound
#print axioms CutSearch.S2_node_bound
#print axioms CutSearch.reduced_cost_core
#print axioms CutSearch.S3a_reduced_cost_lower
#print axioms CutSearch.S3b_reduced_cost_upper
#print axioms CutSearch.S3_fix_lower
#print axioms CutSearch.S3_fix_upper
#print axioms CutSearch.S4_counterexample
#print axioms CutSearch.S4_refuted
#print axioms CutSearch.S4a_repaired
#print axioms CutSearch.S4b_repaired
#print axioms CutSearch.S5_removed_above_cutoff
#print axioms CutSearch.S5_removed_above_cutoff_upper
#print axioms CutSearch.running_get
#print axioms CutSearch.S6_above_start
#print axioms CutSearch.S6_increasing
#print axioms CutSearch.S6_last_is_final
