/-
  CliqueTable.lean — exact-arithmetic mathematics behind group PRB-02 of
  SPECIFICATION-v0.2.md (§7.9, the clique table of the `.reduceMILP` presolve).

  Over `Rat`; no floating point.  Core Lean only (no Mathlib, nothing imported).  Standalone:
  the preamble (`sumN`, `dot`, `LP`, `Within1`, `act`, `obj`, `InBox`, `Feasible`,
  `IntegralOn`, `MFeasible`) is copied unchanged from verification/lean/BoundRulesAsBounds.lean,
  so the files say the same thing.

  A literal is a column with a flag: `lval y (x, false) = y x`, `lval y (x, true) = 1 − y x`.
  A list C of literals is a clique at y when `Σ_{ℓ ∈ C} lval y ℓ ≤ 1`; two literals are
  exclusive at y when `lval y a + lval y b ≤ 1`.

  Map: statement → theorem names.
  C1 (a) `row_le_clique`, `row_le_exclusive`; (b) `row_ge_clique`, `row_ge_exclusive`;
     on an LP row: `act_pm_row`, `lp_row_le_valid`, `lp_row_ge_valid`;
     (c) `ex_packing`, `ex_x_minus_y`, `ex_cover`, `ex_partition_le`, `ex_partition_ge_test`,
     `ex_partition_ge_not_clique`, `ex_le_two_test`, `ex_le_two_not_clique`;
     (d) `coef_two_clique`, `coef_two_fixes`, `sign_test_unsound_minus_two`,
     `sign_test_unsound_half`; the continuous column among the −1 entries: REFUTED as a
     counterexample (`continuous_neg_still_exclusive`); the nearest true statements
     `continuous_pos_not_exclusive` (among the +1 entries) and
     `wide_neg_not_exclusive` (among the −1 entries with bounds [−1, 2]).
  C2 `sum_le_one_of_pairwise`, `clique_of_pairwise_exclusive`; (a) `half_values_counterexample`,
     `half_literals_counterexample`; (b) `repeated_literal_counterexample`;
     (c) `lval_compl`, `compl_exclusive`, `clique_with_both`.
  C3 `self_not_exclusive`, `exists_self_not_exclusive`.
  C4 `share_without_contained`; as worded with C = D: REFUTED (`share_lost_when_C_is_D`);
     `grow_clique`; soundness of adjacency and of the merge: `adjacent_exclusive`,
     `merged_clique_sound`, `merged_valid`.
  C5 `holds_in_reduced`, `litIneq_in_reduced`, `clique_in_reduced`, `valid_in_reduced`; where it stops:
     `removed_edge_example` (the removed column fixed at 1).
-/

namespace CliqueTable

/-! ## Sums (copied from BoundRulesAsBounds.lean) -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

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

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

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

/-- A sum with one nonzero term. -/
theorem sumN_single : ∀ (n : Nat) (j : Fin n) (q : Rat),
    sumN n (fun k => if k = j then q else 0) = q := by
  intro n
  induction n with
  | zero => intro j; exact j.elim0
  | succ n ih =>
    intro j q
    simp only [sumN]
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · have e : (fun i : Fin n => if i.castSucc = k.castSucc then q else (0 : Rat)) =
          (fun i => if i = k then q else 0) := by
        funext i; simp [Fin.castSucc_inj]
      have hne : ¬ (Fin.last n = k.castSucc) := by
        have := Fin.castSucc_lt_last k
        intro h; rw [h] at this; exact Fin.lt_irrefl _ this
      rw [e, ih k q]; simp [hne]; grind
    · have e : (fun i : Fin n => if i.castSucc = Fin.last n then q else (0 : Rat)) =
          (fun _ => 0) := by
        funext i
        have := Fin.castSucc_lt_last i
        have hne : ¬ (i.castSucc = Fin.last n) := by
          intro h; rw [h] at this; exact Fin.lt_irrefl _ this
        simp [hne]
      rw [e, sumN_zero]; simp; grind

/-! ## The problem (copied from BoundRulesAsBounds.lean) -/

structure LP (m n : Nat) where
  A : Fin m → Fin n → Rat
  c : Fin n → Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat
  xl : Fin n → Option Rat
  xu : Fin n → Option Rat

/-- `t` lies within the (optional) bounds `lo`, `hi`. -/
def Within1 (lo hi : Option Rat) (t : Rat) : Prop :=
  (∀ l, lo = some l → l ≤ t) ∧ (∀ u, hi = some u → t ≤ u)

variable {m n : Nat}

/-- Row activity `(A·x)_i`. -/
def act (P : LP m n) (x : Fin n → Rat) (i : Fin m) : Rat := dot (P.A i) x

/-- Objective `c·x`. -/
def obj (P : LP m n) (x : Fin n → Rat) : Rat := dot P.c x

def InBox (P : LP m n) (x : Fin n → Rat) : Prop := ∀ j, Within1 (P.xl j) (P.xu j) (x j)

def Feasible (P : LP m n) (x : Fin n → Rat) : Prop :=
  (∀ i, Within1 (P.rl i) (P.ru i) (act P x i)) ∧ InBox P x

def IntegralOn (I : Fin n → Prop) (x : Fin n → Rat) : Prop := ∀ k, I k → ∃ z : Int, x k = z

def MFeasible (P : LP m n) (I : Fin n → Prop) (x : Fin n → Rat) : Prop :=
  Feasible P x ∧ IntegralOn I x

/-! ## Literals, cliques, exclusivity -/

/-- A literal: a column and a flag, `true` for the complement. -/
abbrev Lit (n : Nat) := Fin n × Bool

def lval (y : Fin n → Rat) (l : Lit n) : Rat := if l.2 then 1 - y l.1 else y l.1

def compl (l : Lit n) : Lit n := (l.1, !l.2)

def lsum (y : Fin n → Rat) (C : List (Lit n)) : Rat := (C.map (lval y)).sum

def CliqueAt (y : Fin n → Rat) (C : List (Lit n)) : Prop := lsum y C ≤ 1

def Exclusive (y : Fin n → Rat) (a b : Lit n) : Prop := lval y a + lval y b ≤ 1

def ZeroOne (q : Rat) : Prop := q = 0 ∨ q = 1

/-- A clique valid for a problem: a clique at every mixed-integer feasible point. -/
def Valid (P : LP m n) (I : Fin n → Prop) (C : List (Lit n)) : Prop :=
  ∀ y, MFeasible P I y → CliqueAt y C

/-- `a` and `b` share a clique of the table `T`. -/
def Share (T : List (List (Lit n))) (a b : Lit n) : Prop := ∃ C ∈ T, a ∈ C ∧ b ∈ C

/-- `adjacent(a, b)` of row PRB-02.2. -/
def Adjacent (T : List (List (Lit n))) (a b : Lit n) : Prop :=
  a ≠ b ∧ (Share T a b ∨ b = compl a)

theorem lval_false (y : Fin n → Rat) (x : Fin n) : lval y (x, false) = y x := by simp [lval]

theorem lval_true (y : Fin n → Rat) (x : Fin n) : lval y (x, true) = 1 - y x := by simp [lval]

theorem lval_nonneg (y : Fin n → Rat) (l : Lit n) (h0 : 0 ≤ y l.1) (h1 : y l.1 ≤ 1) :
    0 ≤ lval y l := by
  unfold lval; split <;> grind

theorem lval_zeroOne (y : Fin n → Rat) (l : Lit n) (h : ZeroOne (y l.1)) :
    ZeroOne (lval y l) := by
  unfold lval ZeroOne at *; split <;> grind

theorem zeroOne_nonneg {q : Rat} (h : ZeroOne q) : 0 ≤ q := by
  unfold ZeroOne at h; grind

/-! ## List sums over `Rat` -/

theorem sum_cons' (a : Rat) (L : List Rat) : (a :: L).sum = a + L.sum := by simp

theorem sum_append' : ∀ (L M : List Rat), (L ++ M).sum = L.sum + M.sum := by
  intro L M
  induction L with
  | nil => simp only [List.nil_append, List.sum_nil]; grind
  | cons a L ih => rw [List.cons_append, sum_cons', sum_cons', ih]; grind

theorem sum_nonneg' : ∀ (v : List Rat), (∀ q ∈ v, 0 ≤ q) → 0 ≤ v.sum := by
  intro v
  induction v with
  | nil => intro _; simp
  | cons a L ih =>
    intro h
    rw [sum_cons']
    have h1 := h a (by simp <;> grind)
    have h2 := ih (fun q hq => h q (by simp [hq]))
    grind

theorem mem_le_sum : ∀ (v : List Rat), (∀ q ∈ v, 0 ≤ q) → ∀ b ∈ v, b ≤ v.sum := by
  intro v
  induction v with
  | nil => intro _ b hb; simp at hb
  | cons a L ih =>
    intro h b hb
    rw [sum_cons']
    have hL : ∀ q ∈ L, 0 ≤ q := fun q hq => h q (by simp [hq])
    have h0 := sum_nonneg' L hL
    rcases List.mem_cons.mp hb with rfl | hb'
    · grind
    · have := ih hL b hb'
      have := h a (by simp <;> grind)
      grind

theorem sum_zero_of_all_zero : ∀ (v : List Rat), (∀ q ∈ v, q = 0) → v.sum = 0 := by
  intro v
  induction v with
  | nil => intro _; simp
  | cons a L ih =>
    intro h
    rw [sum_cons', h a (by simp <;> grind), ih (fun q hq => h q (by simp [hq]))]
    grind

/-- Nonnegative values whose sum is at most 1 are pairwise at most 1. -/
theorem pairwise_of_sum_le_one : ∀ (v : List Rat), (∀ q ∈ v, 0 ≤ q) → v.sum ≤ 1 →
    v.Pairwise (fun a b => a + b ≤ 1) := by
  intro v
  induction v with
  | nil => intro _ _; exact List.Pairwise.nil
  | cons a L ih =>
    intro h hs
    rw [sum_cons'] at hs
    have hL : ∀ q ∈ L, 0 ≤ q := fun q hq => h q (by simp [hq])
    have ha := h a (by simp <;> grind)
    have h0 := sum_nonneg' L hL
    refine List.pairwise_cons.mpr ⟨?_, ih hL (by grind)⟩
    intro b hb
    have := mem_le_sum L hL b hb
    grind

/-! ## Sums of literals -/

theorem lsum_nil (y : Fin n → Rat) : lsum y [] = 0 := by simp [lsum]

theorem lsum_cons (y : Fin n → Rat) (l : Lit n) (C : List (Lit n)) :
    lsum y (l :: C) = lval y l + lsum y C := by simp [lsum]

theorem lsum_append (y : Fin n → Rat) (C D : List (Lit n)) :
    lsum y (C ++ D) = lsum y C + lsum y D := by
  unfold lsum; rw [List.map_append, sum_append']

theorem lsum_pos (y : Fin n → Rat) : ∀ (Pos : List (Fin n)),
    lsum y (Pos.map (fun j => (j, false))) = (Pos.map y).sum := by
  intro Pos
  induction Pos with
  | nil => simp [lsum]
  | cons j L ih =>
    rw [List.map_cons, lsum_cons, ih, List.map_cons, sum_cons', lval_false]

theorem lsum_neg (y : Fin n → Rat) : ∀ (Neg : List (Fin n)),
    lsum y (Neg.map (fun j => (j, true))) = (Neg.length : Rat) - (Neg.map y).sum := by
  intro Neg
  induction Neg with
  | nil => simp [lsum]; grind
  | cons j L ih =>
    rw [List.map_cons, lsum_cons, ih, List.map_cons, sum_cons', lval_true, List.length_cons]
    grind

theorem lsum_nonneg (y : Fin n → Rat) (C : List (Lit n)) (h : ∀ l ∈ C, 0 ≤ lval y l) :
    0 ≤ lsum y C := by
  apply sum_nonneg'
  intro q hq
  rcases List.mem_map.mp hq with ⟨l, hl, rfl⟩
  exact h l hl

theorem lsum_erase (y : Fin n → Rat) : ∀ (C : List (Lit n)) (a : Lit n), a ∈ C →
    lsum y C = lval y a + lsum y (C.erase a) := by
  intro C
  induction C with
  | nil => intro a h; simp at h
  | cons d L ih =>
    intro a h
    by_cases hd : d = a
    · subst hd; simp [lsum_cons]
    · have ha : a ∈ L := by
        rcases List.mem_cons.mp h with h' | h'
        · exact absurd h'.symm hd
        · exact h'
      have e : (d :: L).erase a = d :: L.erase a := by
        simp [hd]
      rw [e, lsum_cons, lsum_cons, ih a ha]
      grind

/-- A member's value is at most the sum, when every value is nonnegative. -/
theorem lval_le_lsum (y : Fin n → Rat) (C : List (Lit n)) (h : ∀ l ∈ C, 0 ≤ lval y l)
    (a : Lit n) (ha : a ∈ C) : lval y a ≤ lsum y C := by
  rw [lsum_erase y C a ha]
  have := lsum_nonneg y (C.erase a) (fun l hl => h l (List.mem_of_mem_erase hl))
  grind

/-- Two distinct members: their values add up to at most the sum. -/
theorem pair_le_lsum (y : Fin n → Rat) (C : List (Lit n)) (h : ∀ l ∈ C, 0 ≤ lval y l)
    (a b : Lit n) (ha : a ∈ C) (hb : b ∈ C) (hab : a ≠ b) :
    lval y a + lval y b ≤ lsum y C := by
  rw [lsum_erase y C a ha]
  have hb' : b ∈ C.erase a := (List.mem_erase_of_ne (Ne.symm hab)).mpr hb
  have := lval_le_lsum y (C.erase a) (fun l hl => h l (List.mem_of_mem_erase hl)) b hb'
  grind

/-! ## C1. A row is a clique (row PRB-02.3) -/

/-- The literals of the ≤ side: `(j, false)` for j in Pos, `(j, true)` for j in Neg. -/
def rowLitsLe (Pos Neg : List (Fin n)) : List (Lit n) :=
  Pos.map (fun j => (j, false)) ++ Neg.map (fun j => (j, true))

/-- The literals of the ≥ side: `(j, true)` for j in Pos, `(j, false)` for j in Neg. -/
def rowLitsGe (Pos Neg : List (Fin n)) : List (Lit n) :=
  Pos.map (fun j => (j, true)) ++ Neg.map (fun j => (j, false))

theorem lsum_rowLitsLe (y : Fin n → Rat) (Pos Neg : List (Fin n)) :
    lsum y (rowLitsLe Pos Neg) = (Pos.map y).sum - (Neg.map y).sum + (Neg.length : Rat) := by
  unfold rowLitsLe; rw [lsum_append, lsum_pos, lsum_neg]; grind

theorem lsum_rowLitsGe (y : Fin n → Rat) (Pos Neg : List (Fin n)) :
    lsum y (rowLitsGe Pos Neg) = (Pos.length : Rat) - ((Pos.map y).sum - (Neg.map y).sum) := by
  unfold rowLitsGe; rw [lsum_append, lsum_neg, lsum_pos]; grind

/-- C1 (a), the clique: `ru + |Neg| = 1` and `Σ_Pos y − Σ_Neg y ≤ ru` give
    `Σ_Pos y_j + Σ_Neg (1 − y_j) ≤ 1`.  No bound and no integrality is used. -/
theorem row_le_clique (y : Fin n → Rat) (Pos Neg : List (Fin n)) (ru : Rat)
    (htest : ru + (Neg.length : Rat) = 1)
    (hrow : (Pos.map y).sum - (Neg.map y).sum ≤ ru) :
    CliqueAt y (rowLitsLe Pos Neg) := by
  unfold CliqueAt; rw [lsum_rowLitsLe]; grind

/-- Every literal value of the ≤ side is nonnegative when y ≥ 0 on Pos and y ≤ 1 on Neg. -/
theorem rowLitsLe_nonneg (y : Fin n → Rat) (Pos Neg : List (Fin n))
    (hPos : ∀ j ∈ Pos, 0 ≤ y j) (hNeg : ∀ j ∈ Neg, y j ≤ 1) :
    ∀ l ∈ rowLitsLe Pos Neg, 0 ≤ lval y l := by
  intro l hl
  unfold rowLitsLe at hl
  rcases List.mem_append.mp hl with h | h
  · rcases List.mem_map.mp h with ⟨j, hj, rfl⟩
    rw [lval_false]; exact hPos j hj
  · rcases List.mem_map.mp h with ⟨j, hj, rfl⟩
    rw [lval_true]; have := hNeg j hj; grind

theorem rowLitsGe_nonneg (y : Fin n → Rat) (Pos Neg : List (Fin n))
    (hPos : ∀ j ∈ Pos, y j ≤ 1) (hNeg : ∀ j ∈ Neg, 0 ≤ y j) :
    ∀ l ∈ rowLitsGe Pos Neg, 0 ≤ lval y l := by
  intro l hl
  unfold rowLitsGe at hl
  rcases List.mem_append.mp hl with h | h
  · rcases List.mem_map.mp h with ⟨j, hj, rfl⟩
    rw [lval_true]; have := hPos j hj; grind
  · rcases List.mem_map.mp h with ⟨j, hj, rfl⟩
    rw [lval_false]; exact hNeg j hj

/-- A list of literals with nonnegative values that is a clique at y is pairwise exclusive
    at y (any two members at different positions). -/
theorem exclusive_of_clique (y : Fin n → Rat) (C : List (Lit n))
    (hnn : ∀ l ∈ C, 0 ≤ lval y l) (hc : CliqueAt y C) : C.Pairwise (Exclusive y) := by
  have h := pairwise_of_sum_le_one (C.map (lval y))
    (fun q hq => by rcases List.mem_map.mp hq with ⟨l, hl, rfl⟩; exact hnn l hl) hc
  have h2 : C.Pairwise (fun a b => lval y a + lval y b ≤ 1) := List.pairwise_map.mp h
  exact h2

/-- C1 (a), exclusivity: any two of the ≤ side's literals are exclusive at y.  Uses only that
    every literal value is ≥ 0: y ≥ 0 on Pos, y ≤ 1 on Neg (the bounds 0 and 1 give both). -/
theorem row_le_exclusive (y : Fin n → Rat) (Pos Neg : List (Fin n)) (ru : Rat)
    (htest : ru + (Neg.length : Rat) = 1)
    (hrow : (Pos.map y).sum - (Neg.map y).sum ≤ ru)
    (hPos : ∀ j ∈ Pos, 0 ≤ y j) (hNeg : ∀ j ∈ Neg, y j ≤ 1) :
    (rowLitsLe Pos Neg).Pairwise (Exclusive y) :=
  exclusive_of_clique y _ (rowLitsLe_nonneg y Pos Neg hPos hNeg)
    (row_le_clique y Pos Neg ru htest hrow)

/-- C1 (b), the clique of the ≥ side. -/
theorem row_ge_clique (y : Fin n → Rat) (Pos Neg : List (Fin n)) (rl : Rat)
    (htest : (Pos.length : Rat) - rl = 1)
    (hrow : rl ≤ (Pos.map y).sum - (Neg.map y).sum) :
    CliqueAt y (rowLitsGe Pos Neg) := by
  unfold CliqueAt; rw [lsum_rowLitsGe]; grind

/-- C1 (b), exclusivity on the ≥ side. -/
theorem row_ge_exclusive (y : Fin n → Rat) (Pos Neg : List (Fin n)) (rl : Rat)
    (htest : (Pos.length : Rat) - rl = 1)
    (hrow : rl ≤ (Pos.map y).sum - (Neg.map y).sum)
    (hPos : ∀ j ∈ Pos, y j ≤ 1) (hNeg : ∀ j ∈ Neg, 0 ≤ y j) :
    (rowLitsGe Pos Neg).Pairwise (Exclusive y) :=
  exclusive_of_clique y _ (rowLitsGe_nonneg y Pos Neg hPos hNeg)
    (row_ge_clique y Pos Neg rl htest hrow)

/-! ### C1 (c): the row's examples (columns x = 0, y = 1, z = 2) -/

/-- `x + y + z ≤ 1` gives {x, y, z}: the test `1 + 0 = 1` passes and the clique holds. -/
theorem ex_packing (v : Fin 3 → Rat) (h : v 0 + v 1 + v 2 ≤ 1) :
    (1 : Rat) + (([] : List (Fin 3)).length : Rat) = 1 ∧
    CliqueAt v [(0, false), (1, false), (2, false)] := by
  refine ⟨by simp <;> grind, ?_⟩
  have := row_le_clique v [0, 1, 2] [] 1 (by simp <;> grind) (by simp; grind)
  exact this

/-- `x − y ≤ 0` gives {x, ȳ}: the test `0 + 1 = 1`. -/
theorem ex_x_minus_y (v : Fin 3 → Rat) (h : v 0 - v 1 ≤ 0) :
    (0 : Rat) + ([(1 : Fin 3)].length : Rat) = 1 ∧ CliqueAt v [(0, false), (1, true)] := by
  refine ⟨by simp <;> grind, ?_⟩
  have := row_le_clique v [0] [1] 0 (by simp <;> grind) (by simp; grind)
  exact this

/-- `x + y ≥ 1` gives {x̄, ȳ}: the test `2 − 1 = 1`. -/
theorem ex_cover (v : Fin 3 → Rat) (h : 1 ≤ v 0 + v 1) :
    (([0, 1] : List (Fin 3)).length : Rat) - 1 = 1 ∧ CliqueAt v [(0, true), (1, true)] := by
  refine ⟨by simp; grind, ?_⟩
  have := row_ge_clique v [0, 1] [] 1 (by simp; grind) (by simp; grind)
  exact this

/-- `x + y + z = 1` gives {x, y, z} from its ≤ side. -/
theorem ex_partition_le (v : Fin 3 → Rat) (h : v 0 + v 1 + v 2 = 1) :
    CliqueAt v [(0, false), (1, false), (2, false)] :=
  (ex_packing v (by grind)).2

/-- … and nothing from its ≥ side: `3 − 1 ≠ 1`. -/
theorem ex_partition_ge_test :
    (([0, 1, 2] : List (Fin 3)).length : Rat) - 1 ≠ 1 := by simp; grind

/-- … and the ≥ side's literals {x̄, ȳ, z̄} are indeed no clique: the point (1, 0, 0). -/
theorem ex_partition_ge_not_clique :
    let v : Fin 3 → Rat := fun j => if j.val = 0 then 1 else 0
    v 0 + v 1 + v 2 = 1 ∧ ¬ CliqueAt v (rowLitsGe [0, 1, 2] []) := by
  simp [CliqueAt, rowLitsGe, lsum, lval]
  grind

/-- `x + y ≤ 2` gives none: `2 + 0 ≠ 1` … -/
theorem ex_le_two_test : (2 : Rat) + (([] : List (Fin 3)).length : Rat) ≠ 1 := by simp; grind

/-- … and is indeed no clique: the point x = y = 1. -/
theorem ex_le_two_not_clique :
    let v : Fin 3 → Rat := fun _ => 1
    v 0 + v 1 ≤ 2 ∧ ¬ CliqueAt v (rowLitsLe [0, 1] []) := by
  simp [CliqueAt, rowLitsLe, lsum, lval]
  grind

/-! ### C1 (d): where the test stops -/

/-- `2x + y ≤ 1` with x ≥ 0: {x, y} is a clique (it even holds on the relaxation); the
    code's test refuses the row (coefficient 2): a clique missed, nothing false. -/
theorem coef_two_clique (v : Fin 3 → Rat) (h0 : 0 ≤ v 0)
    (h : 2 * v 0 + v 1 ≤ 1) : CliqueAt v [(0, false), (1, false)] := by
  simp [CliqueAt, lsum, lval]; grind

/-- … and at an integer point in [0, 1] the row fixes x at 0. -/
theorem coef_two_fixes (v : Fin 3 → Rat) (hx : ZeroOne (v 0)) (h1 : 0 ≤ v 1)
    (h : 2 * v 0 + v 1 ≤ 1) : v 0 = 0 := by
  unfold ZeroOne at hx; grind

/-- The sign-count test applied to a row with a coefficient −2 is unsound:
    `x + y − 2z ≤ 0` passes `0 + 1 = 1` (one negative entry), the literals {x, y, z̄} are
    no clique at the binary point (1, 1, 1), which satisfies the row. -/
theorem sign_test_unsound_minus_two :
    let v : Fin 3 → Rat := fun _ => 1
    (0 : Rat) + ([(2 : Fin 3)].length : Rat) = 1 ∧ v 0 + v 1 - 2 * v 2 ≤ 0 ∧
    ¬ CliqueAt v (rowLitsLe [0, 1] [2]) := by
  simp [CliqueAt, rowLitsLe, lsum, lval]
  grind

/-- … and with coefficients 1/2: `x/2 + y/2 ≤ 1` passes `1 + 0 = 1`, the point (1, 1). -/
theorem sign_test_unsound_half :
    let v : Fin 3 → Rat := fun _ => 1
    (1 : Rat) + (([] : List (Fin 3)).length : Rat) = 1 ∧ v 0 / 2 + v 1 / 2 ≤ 1 ∧
    ¬ CliqueAt v (rowLitsLe [0, 1] []) := by
  simp [CliqueAt, rowLitsLe, lsum, lval]
  grind

/-- The brief's (d), second half, as worded: "a continuous column in [−1, 1] among the −1
    entries: a counterexample to exclusivity".  REFUTED: for every such row (here
    `x + y − w ≤ 0`, x, y in [0, 1], w in [−1, 1], not integer) the three literals
    x, y, w̄ are pairwise exclusive — `row_le_exclusive` only needs y ≤ 1 on the −1 entries,
    so every literal value 1 − w is ≥ 0. -/
theorem continuous_neg_still_exclusive (v : Fin 3 → Rat)
    (hx : 0 ≤ v 0 ∧ v 0 ≤ 1) (hy : 0 ≤ v 1 ∧ v 1 ≤ 1) (hw : -1 ≤ v 2 ∧ v 2 ≤ 1)
    (h : v 0 + v 1 - v 2 ≤ 0) :
    (rowLitsLe [0, 1] [2]).Pairwise (Exclusive v) := by
  apply row_le_exclusive v [0, 1] [2] 0 (by simp <;> grind) (by simp; grind)
  · intro j hj; simp at hj; rcases hj with rfl | rfl <;> grind
  · intro j hj; simp at hj; subst hj; grind

/-- The nearest true statement: the same continuous column in [−1, 1] among the +1 entries.
    `x + y + w ≤ 1` passes `1 + 0 = 1`; at x = y = 1, w = −1 the row holds and x, y are not
    exclusive (the clique sum still holds: 1 + 1 − 1 = 1). -/
theorem continuous_pos_not_exclusive :
    let v : Fin 3 → Rat := fun j => if j.val = 2 then -1 else 1
    (1 : Rat) + (([] : List (Fin 3)).length : Rat) = 1 ∧ v 0 + v 1 + v 2 ≤ 1 ∧
    CliqueAt v (rowLitsLe [0, 1, 2] []) ∧ ¬ Exclusive v (0, false) (1, false) := by
  simp [CliqueAt, Exclusive, rowLitsLe, lsum, lval]
  grind

/-- … and among the −1 entries once the column's upper bound exceeds 1: w in [−1, 2],
    `x + y − w ≤ 0` passes `0 + 1 = 1`; at x = y = 1, w = 2 the row holds, x and y are not
    exclusive (the literal w̄ has value −1). -/
theorem wide_neg_not_exclusive :
    let v : Fin 3 → Rat := fun j => if j.val = 2 then 2 else 1
    (0 : Rat) + ([(2 : Fin 3)].length : Rat) = 1 ∧ v 0 + v 1 - v 2 ≤ 0 ∧
    CliqueAt v (rowLitsLe [0, 1] [2]) ∧ ¬ Exclusive v (0, false) (1, false) := by
  simp [CliqueAt, Exclusive, rowLitsLe, lsum, lval]
  grind

/-! ## C2. Pairwise exclusive literals of 0/1 value are a clique (the merge, PRB-02.4) -/

/-- Values each 0 or 1, every two at different positions with sum ≤ 1: the sum is ≤ 1. -/
theorem sum_le_one_of_pairwise : ∀ (v : List Rat), (∀ q ∈ v, ZeroOne q) →
    v.Pairwise (fun a b => a + b ≤ 1) → v.sum ≤ 1 := by
  intro v
  induction v with
  | nil => intro _ _; simp only [List.sum_nil]; grind
  | cons a L ih =>
    intro h hp
    rcases List.pairwise_cons.mp hp with ⟨hab, hL⟩
    have hL01 : ∀ q ∈ L, ZeroOne q := fun q hq => h q (by simp [hq])
    rw [sum_cons']
    rcases h a (by simp) with ha | ha
    · have := ih hL01 hL; grind
    · have hz : ∀ q ∈ L, q = 0 := by
        intro q hq
        have h1 := hab q hq
        rcases hL01 q hq with h2 | h2 <;> grind
      rw [sum_zero_of_all_zero L hz]; grind

/-- Hence: literals without repetition, on columns where y is 0 or 1, every two distinct of
    them exclusive at y, are a clique at y. -/
theorem clique_of_pairwise_exclusive (y : Fin n → Rat) (C : List (Lit n))
    (h01 : ∀ l ∈ C, ZeroOne (y l.1)) (hnd : C.Nodup)
    (hex : ∀ a ∈ C, ∀ b ∈ C, a ≠ b → Exclusive y a b) : CliqueAt y C := by
  have hp : C.Pairwise (Exclusive y) :=
    List.Pairwise.imp_of_mem (fun ha hb hne => hex _ ha _ hb hne) hnd
  have hp' : (C.map (lval y)).Pairwise (fun a b => a + b ≤ 1) := List.pairwise_map.mpr hp
  apply sum_le_one_of_pairwise _ _ hp'
  intro q hq
  rcases List.mem_map.mp hq with ⟨l, hl, rfl⟩
  exact lval_zeroOne y l (h01 l hl)

/-- C2 (a): without integrality.  1/2, 1/2, 1/2 are pairwise exclusive, sum 3/2. -/
theorem half_values_counterexample :
    let v : List Rat := [1/2, 1/2, 1/2]
    v.Pairwise (fun a b => a + b ≤ 1) ∧ (∀ q ∈ v, 0 ≤ q ∧ q ≤ 1) ∧ ¬ v.sum ≤ 1 := by
  simp
  grind

/-- … as literals: three columns at 1/2, literals x, y, z pairwise exclusive, no clique
    (a clique cut can cut off this point of the relaxation). -/
theorem half_literals_counterexample :
    let v : Fin 3 → Rat := fun _ => 1/2
    let C : List (Lit 3) := [(0, false), (1, false), (2, false)]
    C.Nodup ∧ C.Pairwise (Exclusive v) ∧ ¬ CliqueAt v C := by
  simp [Exclusive, CliqueAt, lsum, lval]
  grind

/-- C2 (b): a repeated literal.  [x, x] with y x = 1: no two distinct members, values 0/1,
    sum 2: the table has to store a clique without repetition. -/
theorem repeated_literal_counterexample :
    let v : Fin 1 → Rat := fun _ => 1
    let C : List (Lit 1) := [(0, false), (0, false)]
    (∀ l ∈ C, ZeroOne (v l.1)) ∧ (∀ a ∈ C, ∀ b ∈ C, a ≠ b → Exclusive v a b) ∧
    ¬ C.Nodup ∧ ¬ CliqueAt v C := by
  simp [ZeroOne, CliqueAt, lsum, lval]
  grind

/-- C2 (c): a literal and its complement add up to 1 at every y … -/
theorem lval_compl (y : Fin n → Rat) (l : Lit n) : lval y l + lval y (compl l) = 1 := by
  rcases l with ⟨x, b⟩
  cases b <;> simp [lval, compl] <;> grind

/-- … so they are exclusive at every y. -/
theorem compl_exclusive (y : Fin n → Rat) (l : Lit n) : Exclusive y l (compl l) := by
  unfold Exclusive; rw [lval_compl]; exact Rat.le_refl

theorem compl_ne (l : Lit n) : compl l ≠ l := by
  rcases l with ⟨x, b⟩
  cases b <;> simp [compl]

/-- … and a clique at y holding both x and x̄, values 0 or 1, has every other literal at 0. -/
theorem clique_with_both (y : Fin n → Rat) (C : List (Lit n))
    (h01 : ∀ l ∈ C, ZeroOne (y l.1)) (hc : CliqueAt y C) (l : Lit n) (hl : l ∈ C)
    (hl' : compl l ∈ C) : ∀ a ∈ C, a ≠ l → a ≠ compl l → lval y a = 0 := by
  intro a ha hal halc
  have hnn : ∀ k ∈ C, 0 ≤ lval y k := fun k hk => zeroOne_nonneg (lval_zeroOne y k (h01 k hk))
  have e1 := lsum_erase y C l hl
  have hc' : compl l ∈ C.erase l := (List.mem_erase_of_ne (compl_ne l)).mpr hl'
  have e2 := lsum_erase y (C.erase l) (compl l) hc'
  have ha' : a ∈ (C.erase l).erase (compl l) :=
    (List.mem_erase_of_ne halc).mpr ((List.mem_erase_of_ne hal).mpr ha)
  have hnn2 : ∀ k ∈ (C.erase l).erase (compl l), 0 ≤ lval y k :=
    fun k hk => hnn k (List.mem_of_mem_erase (List.mem_of_mem_erase hk))
  have h3 := lval_le_lsum y _ hnn2 a ha'
  have h4 := lval_compl y l
  have h5 := hnn a ha
  unfold CliqueAt at hc
  grind

/-! ## C3. A literal is not adjacent to itself -/

/-- `lval y a + lval y a ≤ 1` fails where `lval y a = 1`. -/
theorem self_not_exclusive (y : Fin n → Rat) (a : Lit n) (h : lval y a = 1) :
    ¬ Exclusive y a a := by
  unfold Exclusive; rw [h]; grind

theorem exists_self_not_exclusive :
    ∃ (y : Fin 1 → Rat) (a : Lit 1), ¬ Exclusive y a a :=
  ⟨fun _ => 1, (0, false), self_not_exclusive _ _ (by simp [lval])⟩

/-! ## C4. Removing a contained clique; growing a clique -/

/-- Sharing a clique of T and sharing a clique of T without C (every copy of C removed) are the
    same for every pair, when C ⊆ D and D is a clique of T other than C. -/
theorem share_without_contained (T : List (List (Lit n))) (C D : List (Lit n))
    (hsub : ∀ l ∈ C, l ∈ D) (hD : D ∈ T) (hne : D ≠ C) (a b : Lit n) :
    Share T a b ↔ Share (T.filter (fun E => decide (E ≠ C))) a b := by
  constructor
  · rintro ⟨E, hE, ha, hb⟩
    by_cases hEC : E = C
    · subst hEC
      exact ⟨D, List.mem_filter.mpr ⟨hD, by simp [hne]⟩, hsub a ha, hsub b hb⟩
    · exact ⟨E, List.mem_filter.mpr ⟨hE, by simp [hEC]⟩, ha, hb⟩
  · rintro ⟨E, hE, ha, hb⟩
    exact ⟨E, (List.mem_filter.mp hE).1, ha, hb⟩

/-- As worded ("C ⊆ D, D ∈ T") the statement allows D = C, and then it is false: T = [{a, b}],
    C = D = {a, b}; a and b share a clique of T, none of T without C. -/
theorem share_lost_when_C_is_D :
    let a : Lit 2 := (0, false)
    let b : Lit 2 := (1, false)
    let T : List (List (Lit 2)) := [[a, b]]
    let C : List (Lit 2) := [a, b]
    (∀ l ∈ C, l ∈ C) ∧ C ∈ T ∧ Share T a b ∧ ¬ Share (T.filter (fun E => decide (E ≠ C))) a b := by
  refine ⟨fun _ h => h, by simp, ⟨[(0, false), (1, false)], by simp, by simp, by simp⟩, ?_⟩
  rintro ⟨E, hE, _, _⟩
  simp at hE

/-- The step of the greedy merge: a clique C at y grown by a literal ℓ ∉ C exclusive at y to
    every member is a clique at y (and still without repetition), values 0 or 1.  From C2. -/
theorem grow_clique (y : Fin n → Rat) (C : List (Lit n)) (l : Lit n)
    (h01 : ∀ k ∈ l :: C, ZeroOne (y k.1)) (hc : CliqueAt y C)
    (hex : ∀ b ∈ C, Exclusive y l b) (hnd : C.Nodup) (hl : l ∉ C) :
    CliqueAt y (l :: C) ∧ (l :: C).Nodup := by
  refine ⟨?_, List.nodup_cons.mpr ⟨hl, hnd⟩⟩
  have hv01 : ∀ q ∈ (l :: C).map (lval y), ZeroOne q := by
    intro q hq
    rcases List.mem_map.mp hq with ⟨k, hk, rfl⟩
    exact lval_zeroOne y k (h01 k hk)
  have hpC : C.Pairwise (Exclusive y) :=
    exclusive_of_clique y C
      (fun k hk => zeroOne_nonneg (lval_zeroOne y k (h01 k (by simp [hk])))) hc
  have hp : (l :: C).Pairwise (Exclusive y) := List.pairwise_cons.mpr ⟨hex, hpC⟩
  have hp' : ((l :: C).map (lval y)).Pairwise (fun a b => a + b ≤ 1) :=
    List.pairwise_map.mpr hp
  exact sum_le_one_of_pairwise _ hv01 hp'

/-- Adjacency is exclusivity: when every clique of T is a clique at y and every literal of T
    has a value in [0, 1], adjacent literals are exclusive at y. -/
theorem adjacent_exclusive (T : List (List (Lit n))) (y : Fin n → Rat)
    (hT : ∀ C ∈ T, CliqueAt y C) (hnn : ∀ C ∈ T, ∀ l ∈ C, 0 ≤ lval y l)
    (a b : Lit n) (h : Adjacent T a b) : Exclusive y a b := by
  rcases h with ⟨hne, ⟨C, hC, ha, hb⟩ | hcomp⟩
  · have := pair_le_lsum y C (hnn C hC) a b ha hb hne
    have := hT C hC
    unfold Exclusive; unfold CliqueAt at this; grind
  · subst hcomp; exact compl_exclusive y a

/-- The merge is sound: a list without repetition, on columns where y is 0 or 1, every two
    distinct members adjacent in T (T's cliques cliques at y, on 0/1 columns), is a clique at y. -/
theorem merged_clique_sound (T : List (List (Lit n))) (y : Fin n → Rat)
    (hT : ∀ C ∈ T, CliqueAt y C) (hT01 : ∀ C ∈ T, ∀ l ∈ C, ZeroOne (y l.1))
    (D : List (Lit n)) (hD01 : ∀ l ∈ D, ZeroOne (y l.1)) (hnd : D.Nodup)
    (hadj : ∀ a ∈ D, ∀ b ∈ D, a ≠ b → Adjacent T a b) : CliqueAt y D :=
  clique_of_pairwise_exclusive y D hD01 hnd (fun a ha b hb hne =>
    adjacent_exclusive T y hT
      (fun C hC l hl => zeroOne_nonneg (lval_zeroOne y l (hT01 C hC l hl))) a b
      (hadj a ha b hb hne))

/-- … over a problem: valid cliques on binary columns give a valid merged clique. -/
theorem merged_valid (P : LP m n) (I : Fin n → Prop) (T : List (List (Lit n)))
    (hT : ∀ C ∈ T, Valid P I C) (D : List (Lit n)) (hnd : D.Nodup)
    (hbin : ∀ y, MFeasible P I y → ∀ j, (∃ C ∈ T, (j, false) ∈ C ∨ (j, true) ∈ C) ∨
      (j, false) ∈ D ∨ (j, true) ∈ D → ZeroOne (y j))
    (hadj : ∀ a ∈ D, ∀ b ∈ D, a ≠ b → Adjacent T a b) : Valid P I D := by
  intro y hy
  have mem_lit : ∀ (l : Lit n) (L : List (Lit n)), l ∈ L →
      (l.1, false) ∈ L ∨ (l.1, true) ∈ L := by
    intro l L hl
    rcases l with ⟨j, b⟩
    cases b
    · exact Or.inl hl
    · exact Or.inr hl
  apply merged_clique_sound T y (fun C hC => hT C hC y hy)
  · intro C hC l hl
    exact hbin y hy l.1 (Or.inl ⟨C, hC, mem_lit l C hl⟩)
  · intro l hl
    exact hbin y hy l.1 (Or.inr (mem_lit l D hl))
  · exact hnd
  · exact hadj

/-! ## C5. The table in reduced column indices (row PRB-02.5) -/

/-- A reduced literal read as a literal of the original problem. -/
def mapLit {n' : Nat} (keep : Fin n' → Fin n) (l : Lit n') : Lit n := (keep l.1, l.2)

theorem lsum_mapLit {n' : Nat} (keep : Fin n' → Fin n) (x : Fin n → Rat) (C : List (Lit n')) :
    lsum x (C.map (mapLit keep)) = lsum (fun k => x (keep k)) C := by
  unfold lsum
  rw [List.map_map]
  rfl

/-- Any statement about the values of the kept columns that holds at every mixed-integer
    feasible point of P holds at every mixed-integer feasible point of the reduced problem Q,
    when every reduced point z has an expansion E z, mixed-integer feasible for P, that agrees
    with z on the kept columns.  (That the presolve's expansion has this property for its rules
    is verification/lean/MILPReduction.lean: `Expands`, `p6_expands_free`, `p8_expands`,
    `expands_trans`; there a removed column keeps its index with zero entries.)  The injectivity
    of `keep` is not needed for soundness. -/
theorem holds_in_reduced {m' n' : Nat} (P : LP m n) (Q : LP m' n') (I : Fin n → Prop)
    (I' : Fin n' → Prop) (keep : Fin n' → Fin n) (E : (Fin n' → Rat) → Fin n → Rat)
    (hE : ∀ z, MFeasible Q I' z → MFeasible P I (E z) ∧ ∀ k, E z (keep k) = z k)
    (Φ : (Fin n' → Rat) → Prop) (hP : ∀ x, MFeasible P I x → Φ (fun k => x (keep k))) :
    ∀ z, MFeasible Q I' z → Φ z := by
  intro z hz
  have h1 := hP (E z) (hE z hz).1
  have e : (fun k => E z (keep k)) = z := funext (hE z hz).2
  rw [e] at h1
  exact h1

/-- Any inequality over literals of kept columns (coefficients `c`, right side `r`). -/
def LitIneq {n : Nat} (L : List (Rat × Lit n)) (r : Rat) (y : Fin n → Rat) : Prop :=
  (L.map (fun p => p.1 * lval y p.2)).sum ≤ r

theorem litIneq_in_reduced {m' n' : Nat} (P : LP m n) (Q : LP m' n') (I : Fin n → Prop)
    (I' : Fin n' → Prop) (keep : Fin n' → Fin n) (E : (Fin n' → Rat) → Fin n → Rat)
    (hE : ∀ z, MFeasible Q I' z → MFeasible P I (E z) ∧ ∀ k, E z (keep k) = z k)
    (L : List (Rat × Lit n')) (r : Rat)
    (hP : ∀ x, MFeasible P I x → LitIneq (L.map (fun p => (p.1, mapLit keep p.2))) r x) :
    ∀ z, MFeasible Q I' z → LitIneq L r z := by
  apply holds_in_reduced P Q I I' keep E hE (LitIneq L r)
  intro x hx
  have h := hP x hx
  unfold LitIneq at *
  rw [List.map_map] at h
  exact h

/-- A clique of P on kept columns, written in reduced indices, is a clique of Q. -/
theorem clique_in_reduced {m' n' : Nat} (P : LP m n) (Q : LP m' n') (I : Fin n → Prop)
    (I' : Fin n' → Prop) (keep : Fin n' → Fin n) (E : (Fin n' → Rat) → Fin n → Rat)
    (hE : ∀ z, MFeasible Q I' z → MFeasible P I (E z) ∧ ∀ k, E z (keep k) = z k)
    (C : List (Lit n')) (hC : Valid P I (C.map (mapLit keep))) : Valid Q I' C := by
  apply holds_in_reduced P Q I I' keep E hE (fun y => CliqueAt y C)
  intro x hx
  have h := hC x hx
  unfold CliqueAt at *
  rw [lsum_mapLit] at h
  exact h

/-- And so for a whole table: every clique of a valid table on kept columns stays valid. -/
theorem valid_in_reduced {m' n' : Nat} (P : LP m n) (Q : LP m' n') (I : Fin n → Prop)
    (I' : Fin n' → Prop) (keep : Fin n' → Fin n) (E : (Fin n' → Rat) → Fin n → Rat)
    (hE : ∀ z, MFeasible Q I' z → MFeasible P I (E z) ∧ ∀ k, E z (keep k) = z k)
    (T : List (List (Lit n'))) (hT : ∀ C ∈ T, Valid P I (C.map (mapLit keep))) :
    ∀ C ∈ T, Valid Q I' C :=
  fun C hC => clique_in_reduced P Q I I' keep E hE C (hT C hC)

/-! ### Where it stops: an edge with a literal on a removed column

  P: columns x0, x1, both integer; row x0 + x1 ≤ 1; x0 in [1, 1], x1 in [0, 1].  Presolve removes
  x0 (fixed at 1) and substitutes it: Q has the one column x1 (reduced index 0) in [0, 1] and the
  row x1 ≤ 0; keep 0 = 1; E z = (1, z 0).  The edge (x0, x1) is valid for P.  Its literal x0 has
  no reduced column: read through E it says 1 + z 0 ≤ 1, a fixing that uses E's value for x0,
  which the table does not hold.  Dropping the edge loses that conclusion from the table, but
  Q's own row keeps it, and the table claims nothing false. -/

def exP : LP 1 2 where
  A := fun _ _ => 1
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => some 1
  xl := fun j => if j.val = 0 then some 1 else some 0
  xu := fun _ => some 1

def exQ : LP 1 1 where
  A := fun _ _ => 1
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => some 0
  xl := fun _ => some 0
  xu := fun _ => some 1

def exKeep : Fin 1 → Fin 2 := fun _ => 1

def exE (z : Fin 1 → Rat) : Fin 2 → Rat := fun j => if j.val = 0 then 1 else z 0

theorem act_exP (x : Fin 2 → Rat) (i : Fin 1) : act exP x i = x 0 + x 1 := by
  simp [act, dot, sumN, exP]
  grind

theorem act_exQ (z : Fin 1 → Rat) (i : Fin 1) : act exQ z i = z 0 := by
  simp [act, dot, sumN, exQ]
  grind

theorem fin1_eq (k : Fin 1) : k = 0 := Fin.ext (by have := k.isLt; simp)

theorem fin2_cases (j : Fin 2) : j = 0 ∨ j = 1 := by
  rcases j with ⟨v, hv⟩
  have : v = 0 ∨ v = 1 := by omega
  rcases this with rfl | rfl
  · exact Or.inl rfl
  · exact Or.inr rfl

theorem removed_edge_example :
    -- E expands Q's points to P's and agrees on the kept column
    (∀ z, MFeasible exQ (fun _ => True) z →
      MFeasible exP (fun _ => True) (exE z) ∧ ∀ k, exE z (exKeep k) = z k) ∧
    -- the edge (x0, x1) is valid for P; x0 is a removed column (not in the range of keep)
    Valid exP (fun _ => True) [((0 : Fin 2), false), ((1 : Fin 2), false)] ∧
    (∀ k, exKeep k ≠ (0 : Fin 2)) ∧
    -- read through E (x0 = 1) the edge fixes the partner at 0 in Q …
    (∀ z, MFeasible exQ (fun _ => True) z →
      lval (exE z) ((0 : Fin 2), false) + lval (exE z) ((1 : Fin 2), false) ≤ 1 → z 0 = 0) ∧
    -- … and Q's own row already gives it: dropping the edge loses nothing true about Q
    (∀ z, MFeasible exQ (fun _ => True) z → z 0 = 0) := by
  have hQ : ∀ z, MFeasible exQ (fun _ => True) z → 0 ≤ z 0 ∧ z 0 ≤ 0 := by
    intro z hz
    have hr := (hz.1.1 0).2 0 rfl
    rw [act_exQ] at hr
    have hb := (hz.1.2 0).1 0 rfl
    exact ⟨hb, hr⟩
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro z hz
    have ⟨h0, h1⟩ := hQ z hz
    refine ⟨⟨⟨?_, ?_⟩, ?_⟩, fun k => by rw [fin1_eq k]; simp [exE, exKeep]⟩
    · intro i
      refine ⟨fun l hl => by simp [exP] at hl, fun u hu => ?_⟩
      simp [exP] at hu; subst hu
      rw [act_exP]; simp [exE]; grind
    · intro j
      rcases fin2_cases j with rfl | rfl
      · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
        · simp [exP] at hl; subst hl; simp [exE]
        · simp [exP] at hu; subst hu; simp [exE]
      · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
        · simp [exP] at hl; subst hl; simp [exE]; grind
        · simp [exP] at hu; subst hu; simp [exE]; grind
    · intro k _
      have ⟨w, hw⟩ := hz.2 0 trivial
      rcases fin2_cases k with rfl | rfl
      · exact ⟨1, by simp [exE]⟩
      · exact ⟨w, by simp [exE]; exact hw⟩
  · intro x hx
    have hr := (hx.1.1 0).2 1 rfl
    rw [act_exP] at hr
    simp [CliqueAt, lsum, lval]; grind
  · intro k; simp [exKeep]
  · intro z hz h
    have ⟨h0, _⟩ := hQ z hz
    simp [lval, exE] at h; grind
  · intro z hz
    have ⟨h0, h1⟩ := hQ z hz
    grind

/-! ## C1 tied to the LP's row: the activity of a ±1 row is Σ_Pos y − Σ_Neg y -/

theorem sumN_indicator (f : Fin n → Rat) : ∀ (L : List (Fin n)), L.Nodup →
    sumN n (fun j => if j ∈ L then f j else 0) = (L.map f).sum := by
  intro L
  induction L with
  | nil => intro _; simp only [List.not_mem_nil, ite_false, List.map_nil, List.sum_nil]; exact sumN_zero n
  | cons a L ih =>
    intro hnd
    have ⟨ha, hL⟩ := List.nodup_cons.mp hnd
    have e : (fun j => if j ∈ a :: L then f j else 0) =
        (fun j => (if j = a then f a else 0) + (if j ∈ L then f j else 0)) := by
      funext j
      by_cases hja : j = a
      · subst hja; simp [ha]; grind
      · simp [hja]; grind
    rw [e, sumN_add, sumN_single, ih hL, List.map_cons, sum_cons']

/-- The row of C1: entries +1 on Pos, −1 on Neg, 0 elsewhere (Pos, Neg without repetition and
    disjoint): its activity is `Σ_Pos y − Σ_Neg y`. -/
theorem act_pm_row (P : LP m n) (i : Fin m) (Pos Neg : List (Fin n)) (hP : Pos.Nodup)
    (hN : Neg.Nodup) (hdis : ∀ j ∈ Pos, j ∉ Neg)
    (hA : ∀ j, P.A i j = if j ∈ Pos then 1 else if j ∈ Neg then -1 else 0) (y : Fin n → Rat) :
    act P y i = (Pos.map y).sum - (Neg.map y).sum := by
  have e : (fun j => P.A i j * y j) =
      (fun j => (if j ∈ Pos then y j else 0) + (-1) * (if j ∈ Neg then y j else 0)) := by
    funext j
    rw [hA j]
    by_cases hp : j ∈ Pos
    · have := hdis j hp; simp [hp, this]; grind
    · by_cases hn : j ∈ Neg <;> simp [hp, hn] <;> grind
  unfold act dot
  rw [e, sumN_add, sumN_mul, sumN_indicator y Pos hP, sumN_indicator y Neg hN]
  grind

/-- C1 (a) on an LP row with the upper side `ru` and binary columns: every mixed-integer
    feasible point (in fact every feasible point) satisfies the clique. -/
theorem lp_row_le_valid (P : LP m n) (I : Fin n → Prop) (i : Fin m) (Pos Neg : List (Fin n))
    (hP : Pos.Nodup) (hN : Neg.Nodup) (hdis : ∀ j ∈ Pos, j ∉ Neg)
    (hA : ∀ j, P.A i j = if j ∈ Pos then 1 else if j ∈ Neg then -1 else 0)
    (ru : Rat) (hru : P.ru i = some ru) (htest : ru + (Neg.length : Rat) = 1) :
    Valid P I (rowLitsLe Pos Neg) := by
  intro y hy
  have h := (hy.1.1 i).2 ru hru
  rw [act_pm_row P i Pos Neg hP hN hdis hA y] at h
  exact row_le_clique y Pos Neg ru htest h

/-- C1 (b) on an LP row with the lower side `rl`. -/
theorem lp_row_ge_valid (P : LP m n) (I : Fin n → Prop) (i : Fin m) (Pos Neg : List (Fin n))
    (hP : Pos.Nodup) (hN : Neg.Nodup) (hdis : ∀ j ∈ Pos, j ∉ Neg)
    (hA : ∀ j, P.A i j = if j ∈ Pos then 1 else if j ∈ Neg then -1 else 0)
    (rl : Rat) (hrl : P.rl i = some rl) (htest : (Pos.length : Rat) - rl = 1) :
    Valid P I (rowLitsGe Pos Neg) := by
  intro y hy
  have h := (hy.1.1 i).1 rl hrl
  rw [act_pm_row P i Pos Neg hP hN hdis hA y] at h
  exact row_ge_clique y Pos Neg rl htest h


/-! ## Axioms -/

#print axioms row_le_clique
#print axioms row_le_exclusive
#print axioms row_ge_clique
#print axioms row_ge_exclusive
#print axioms act_pm_row
#print axioms lp_row_le_valid
#print axioms lp_row_ge_valid
#print axioms ex_packing
#print axioms ex_x_minus_y
#print axioms ex_cover
#print axioms ex_partition_le
#print axioms ex_partition_ge_test
#print axioms ex_partition_ge_not_clique
#print axioms ex_le_two_test
#print axioms ex_le_two_not_clique
#print axioms coef_two_clique
#print axioms coef_two_fixes
#print axioms sign_test_unsound_minus_two
#print axioms sign_test_unsound_half
#print axioms continuous_neg_still_exclusive
#print axioms continuous_pos_not_exclusive
#print axioms wide_neg_not_exclusive
#print axioms sum_le_one_of_pairwise
#print axioms clique_of_pairwise_exclusive
#print axioms half_values_counterexample
#print axioms half_literals_counterexample
#print axioms repeated_literal_counterexample
#print axioms lval_compl
#print axioms compl_exclusive
#print axioms clique_with_both
#print axioms self_not_exclusive
#print axioms exists_self_not_exclusive
#print axioms share_without_contained
#print axioms share_lost_when_C_is_D
#print axioms grow_clique
#print axioms adjacent_exclusive
#print axioms merged_clique_sound
#print axioms merged_valid
#print axioms holds_in_reduced
#print axioms litIneq_in_reduced
#print axioms clique_in_reduced
#print axioms valid_in_reduced
#print axioms removed_edge_example

end CliqueTable
