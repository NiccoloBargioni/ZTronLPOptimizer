/-
  CliqueCuts.lean — exact-arithmetic mathematics behind group CUT-23 of
  SPECIFICATION-v0.2.md (§6.11, clique cuts from the clique table).

  Over `Rat`; no floating point.  Core Lean only (nothing imported).  Standalone: the
  preamble (sums, the problem, literals, cliques, `Exclusive`, `Adjacent`, `Valid`, and the
  theorems of CliqueTable.lean this file uses) is copied unchanged from
  verification/lean/CliqueTable.lean, so the files say the same thing.
-/

namespace CliqueCuts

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

/-! ## Copied from CliqueTable.lean (C1, C2, C4) -/

/-- A list of literals with nonnegative values that is a clique at y is pairwise exclusive
    at y (any two members at different positions). -/
theorem exclusive_of_clique (y : Fin n → Rat) (C : List (Lit n))
    (hnn : ∀ l ∈ C, 0 ≤ lval y l) (hc : CliqueAt y C) : C.Pairwise (Exclusive y) := by
  have h := pairwise_of_sum_le_one (C.map (lval y))
    (fun q hq => by rcases List.mem_map.mp hq with ⟨l, hl, rfl⟩; exact hnn l hl) hc
  have h2 : C.Pairwise (fun a b => lval y a + lval y b ≤ 1) := List.pairwise_map.mp h
  exact h2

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

/-! ## K1. The cut's form (row CUT-23.3) -/

/-- The columns of the plain literals of C, in order. -/
def plainCols (C : List (Lit n)) : List (Fin n) := C.filterMap (fun l => if l.2 then none else some l.1)

/-- The columns of the complemented literals of C, in order. -/
def complCols (C : List (Lit n)) : List (Fin n) := C.filterMap (fun l => if l.2 then some l.1 else none)

/-- The cut's left side: `Σ_Plain y − Σ_Compl y`. -/
def cutLhs (y : Fin n → Rat) (C : List (Lit n)) : Rat :=
  ((plainCols C).map y).sum - ((complCols C).map y).sum

/-- The cut's right side: `1 − |Compl|`. -/
def cutRhs (C : List (Lit n)) : Rat := 1 - ((complCols C).length : Rat)

/-- The cut of C holds at y. -/
def CutHolds (y : Fin n → Rat) (C : List (Lit n)) : Prop := cutLhs y C ≤ cutRhs C

/-- The identity: `Σ lval = Σ_Plain y − Σ_Compl y + |Compl|`. -/
theorem lsum_eq_cut (y : Fin n → Rat) : ∀ (C : List (Lit n)),
    lsum y C = cutLhs y C + ((complCols C).length : Rat) := by
  intro C
  induction C with
  | nil => simp [lsum, cutLhs, plainCols, complCols]; grind
  | cons l C ih =>
    rcases l with ⟨j, b⟩
    cases b
    · have e1 : plainCols ((j, false) :: C) = j :: plainCols C := by simp [plainCols]
      have e2 : complCols ((j, false) :: C) = complCols C := by simp [complCols]
      rw [lsum_cons, ih, lval_false]
      unfold cutLhs; rw [e1, e2, List.map_cons, sum_cons']; grind
    · have e1 : plainCols ((j, true) :: C) = plainCols C := by simp [plainCols]
      have e2 : complCols ((j, true) :: C) = j :: complCols C := by simp [complCols]
      rw [lsum_cons, ih, lval_true]
      unfold cutLhs; rw [e1, e2, List.map_cons, sum_cons', List.length_cons]
      push_cast; grind

/-- K1: the clique at y and the cut at y say the same. -/
theorem clique_iff_cut (y : Fin n → Rat) (C : List (Lit n)) : CliqueAt y C ↔ CutHolds y C := by
  unfold CliqueAt CutHolds cutRhs; rw [lsum_eq_cut]; constructor <;> intro h <;> grind

/-- The row's examples (columns x = 0, y = 1, z = 2): {x, ȳ} is `x − y ≤ 0`. -/
theorem ex_cut_x_ybar (v : Fin 3 → Rat) :
    cutLhs v [(0, false), (1, true)] = v 0 - v 1 ∧ cutRhs ([(0, false), (1, true)] : List (Lit 3)) = 0 := by
  simp [cutLhs, cutRhs, plainCols, complCols]; grind

/-- {x, y, z} is `x + y + z ≤ 1`. -/
theorem ex_cut_xyz (v : Fin 3 → Rat) :
    cutLhs v [(0, false), (1, false), (2, false)] = v 0 + v 1 + v 2 ∧
    cutRhs ([(0, false), (1, false), (2, false)] : List (Lit 3)) = 1 := by
  simp [cutLhs, cutRhs, plainCols, complCols]; grind

/-- {x̄, ȳ} is `−x − y ≤ −1`. -/
theorem ex_cut_xbar_ybar (v : Fin 3 → Rat) :
    cutLhs v [(0, true), (1, true)] = -v 0 - v 1 ∧ cutRhs ([(0, true), (1, true)] : List (Lit 3)) = -1 := by
  simp [cutLhs, cutRhs, plainCols, complCols]; grind

/-! ## K2. The greedy clique gives a valid cut (rows CUT-23.2, CUT-23.4) -/

/-- A binary column: integer, bounds 0 and 1. -/
def Binary (P : LP m n) (I : Fin n → Prop) (j : Fin n) : Prop :=
  I j ∧ P.xl j = some 0 ∧ P.xu j = some 1

theorem binary_zeroOne (P : LP m n) (I : Fin n → Prop) (j : Fin n) (hb : Binary P I j)
    (y : Fin n → Rat) (hy : MFeasible P I y) : ZeroOne (y j) := by
  obtain ⟨z, hz⟩ := hy.2 j hb.1
  have h0 := (hy.1.2 j).1 0 hb.2.1
  have h1 := (hy.1.2 j).2 1 hb.2.2
  rw [hz] at h0 h1
  have a0 : (0 : Int) ≤ z := by exact_mod_cast h0
  have a1 : z ≤ 1 := by exact_mod_cast h1
  have : z = 0 ∨ z = 1 := by omega
  unfold ZeroOne; rw [hz]
  rcases this with rfl | rfl
  · exact Or.inl (by simp)
  · exact Or.inr (by simp)

theorem compl_compl (l : Lit n) : compl (compl l) = l := by
  rcases l with ⟨x, b⟩; cases b <;> simp [compl]

theorem adjacent_symm (T : List (List (Lit n))) (a b : Lit n) (h : Adjacent T a b) :
    Adjacent T b a := by
  rcases h with ⟨hne, ⟨C, hC, ha, hb⟩ | hc⟩
  · exact ⟨Ne.symm hne, Or.inl ⟨C, hC, hb, ha⟩⟩
  · exact ⟨Ne.symm hne, Or.inr (by rw [hc, compl_compl])⟩

/-- The invariant of the walk: no repetition, every two distinct members adjacent. -/
def GreedyInv (T : List (List (Lit n))) (D : List (Lit n)) : Prop :=
  D.Nodup ∧ ∀ a ∈ D, ∀ b ∈ D, a ≠ b → Adjacent T a b

theorem greedyInv_seed (T : List (List (Lit n))) (s : Lit n) : GreedyInv T [s] := by
  refine ⟨by simp, ?_⟩
  intro a ha b hb hab
  simp at ha hb; subst ha; subst hb; exact absurd rfl hab

/-- The code's test for a literal of the walk: adjacent to every member and the complement
    of none. -/
def Admits (T : List (List (Lit n))) (D : List (Lit n)) (l : Lit n) : Prop :=
  (∀ b ∈ D, Adjacent T l b) ∧ (∀ b ∈ D, l ≠ compl b)

/-- A literal adjacent to every member is not a member (no literal is adjacent to itself). -/
theorem not_mem_of_adjacent_all (T : List (List (Lit n))) (D : List (Lit n)) (l : Lit n)
    (h : ∀ b ∈ D, Adjacent T l b) : l ∉ D := by
  intro hl; exact (h l hl).1 rfl

/-- The greedy step, without the complement test: adjacency to every member keeps the
    invariant (the test "not the complement of one" is not used). -/
theorem greedy_step_adj (T : List (List (Lit n))) (D : List (Lit n)) (l : Lit n)
    (hI : GreedyInv T D) (h : ∀ b ∈ D, Adjacent T l b) : GreedyInv T (D ++ [l]) := by
  have hl := not_mem_of_adjacent_all T D l h
  refine ⟨?_, ?_⟩
  · rw [List.nodup_append]
    refine ⟨hI.1, by simp, ?_⟩
    intro a ha b hb; simp at hb; subst hb; intro e; subst e; exact hl ha
  · intro a ha b hb hab
    rcases List.mem_append.mp ha with ha' | ha' <;> rcases List.mem_append.mp hb with hb' | hb'
    · exact hI.2 a ha' b hb' hab
    · have e : b = l := by simpa using hb'
      rw [e]; exact adjacent_symm T _ _ (h a ha')
    · have e : a = l := by simpa using ha'
      rw [e]; exact h b hb'
    · have e1 : a = l := by simpa using ha'
      have e2 : b = l := by simpa using hb'
      exact absurd (e1.trans e2.symm) hab

/-- The greedy step as the code takes it (CUT-23.2): the invariant is kept. -/
theorem greedy_step (T : List (List (Lit n))) (D : List (Lit n)) (l : Lit n)
    (hI : GreedyInv T D) (h : Admits T D l) : GreedyInv T (D ++ [l]) :=
  greedy_step_adj T D l hI h.1

instance (T : List (List (Lit n))) (a b : Lit n) : Decidable (Adjacent T a b) := by
  unfold Adjacent Share; infer_instance

instance (T : List (List (Lit n))) (D : List (Lit n)) (l : Lit n) : Decidable (Admits T D l) := by
  unfold Admits; infer_instance

/-- `growClique`: walk `ordered`, appending each literal the code admits. -/
def growFrom (T : List (List (Lit n))) : List (Lit n) → List (Lit n) → List (Lit n)
  | D, [] => D
  | D, l :: rest => growFrom T (if Admits T D l then D ++ [l] else D) rest

def growClique (T : List (List (Lit n))) (seed : Lit n) (ordered : List (Lit n)) : List (Lit n) :=
  growFrom T [seed] ordered

/-- The invariant holds through the walk, whatever the order of the walk. -/
theorem growFrom_inv (T : List (List (Lit n))) : ∀ (ordered D : List (Lit n)),
    GreedyInv T D → GreedyInv T (growFrom T D ordered) := by
  intro ordered
  induction ordered with
  | nil => intro D h; exact h
  | cons l rest ih =>
    intro D h
    simp only [growFrom]
    split
    · exact ih _ (greedy_step T D l h ‹_›)
    · exact ih _ h

theorem growClique_inv (T : List (List (Lit n))) (seed : Lit n) (ordered : List (Lit n)) :
    GreedyInv T (growClique T seed ordered) :=
  growFrom_inv T ordered [seed] (greedyInv_seed T seed)

/-- K2: a valid table on binary columns; D without repetition and pairwise adjacent: the cut
    of D (K1's right-hand form) holds at every mixed-integer feasible point. -/
theorem cut_valid (P : LP m n) (I : Fin n → Prop) (T : List (List (Lit n)))
    (hT : ∀ C ∈ T, Valid P I C)
    (hbin : ∀ j, (∃ C ∈ T, (j, false) ∈ C ∨ (j, true) ∈ C) → Binary P I j)
    (D : List (Lit n)) (hDbin : ∀ l ∈ D, Binary P I l.1) (hI : GreedyInv T D) :
    ∀ y, MFeasible P I y → CutHolds y D := by
  have hv : Valid P I D := by
    apply merged_valid P I T hT D hI.1 _ hI.2
    intro y hy j hj
    rcases hj with hj | hj | hj
    · exact binary_zeroOne P I j (hbin j hj) y hy
    · exact binary_zeroOne P I j (hDbin _ hj) y hy
    · exact binary_zeroOne P I j (hDbin _ hj) y hy
  intro y hy
  exact (clique_iff_cut y D).mp (hv y hy)

/-- K2 for the code's clique: the cut of `growClique` is valid. -/
theorem growClique_cut_valid (P : LP m n) (I : Fin n → Prop) (T : List (List (Lit n)))
    (hT : ∀ C ∈ T, Valid P I C)
    (hbin : ∀ j, (∃ C ∈ T, (j, false) ∈ C ∨ (j, true) ∈ C) → Binary P I j)
    (seed : Lit n) (ordered : List (Lit n))
    (hDbin : ∀ l ∈ growClique T seed ordered, Binary P I l.1) :
    ∀ y, MFeasible P I y → CutHolds y (growClique T seed ordered) :=
  cut_valid P I T hT hbin _ hDbin (growClique_inv T seed ordered)

/-- The walk without the complement test keeps the invariant too. -/
def growFromNoCompl (T : List (List (Lit n))) : List (Lit n) → List (Lit n) → List (Lit n)
  | D, [] => D
  | D, l :: rest =>
    growFromNoCompl T (if (∀ b ∈ D, Adjacent T l b) then D ++ [l] else D) rest

theorem growFromNoCompl_inv (T : List (List (Lit n))) : ∀ (ordered D : List (Lit n)),
    GreedyInv T D → GreedyInv T (growFromNoCompl T D ordered) := by
  intro ordered
  induction ordered with
  | nil => intro D h; exact h
  | cons l rest ih =>
    intro D h
    simp only [growFromNoCompl]
    split
    · exact ih _ (greedy_step_adj T D l h ‹_›)
    · exact ih _ h

/-- So "not the complement of one" is not needed for validity: the cut of a clique grown
    without that test is valid too (by `cut_valid`). -/
theorem noCompl_cut_valid (P : LP m n) (I : Fin n → Prop) (T : List (List (Lit n)))
    (hT : ∀ C ∈ T, Valid P I C)
    (hbin : ∀ j, (∃ C ∈ T, (j, false) ∈ C ∨ (j, true) ∈ C) → Binary P I j)
    (seed : Lit n) (ordered : List (Lit n))
    (hDbin : ∀ l ∈ growFromNoCompl T [seed] ordered, Binary P I l.1) :
    ∀ y, MFeasible P I y → CutHolds y (growFromNoCompl T [seed] ordered) :=
  cut_valid P I T hT hbin _ hDbin (growFromNoCompl_inv T ordered [seed] (greedyInv_seed T seed))

/-- What such a cut says: {x, x̄, z} reads `x − x + z ≤ 1 − 1`, that is `z ≤ 0` (a fixing,
    not a cut of the relaxation's sum form). -/
theorem cut_with_both (v : Fin 2 → Rat) :
    CutHolds v [(0, false), (0, true), (1, false)] ↔ v 1 ≤ 0 := by
  simp [CutHolds, cutLhs, cutRhs, plainCols, complCols]; constructor <;> intro h <;> grind

/-! ## K3. K5: the cut cuts off a point of the relaxation, and only such points -/

/-- The ten rows `x_i + x_j ≤ 1` over five columns. -/
def K5Rows (v : Fin 5 → Rat) : Prop :=
  v 0 + v 1 ≤ 1 ∧ v 0 + v 2 ≤ 1 ∧ v 0 + v 3 ≤ 1 ∧ v 0 + v 4 ≤ 1 ∧ v 1 + v 2 ≤ 1 ∧
  v 1 + v 3 ≤ 1 ∧ v 1 + v 4 ≤ 1 ∧ v 2 + v 3 ≤ 1 ∧ v 2 + v 4 ≤ 1 ∧ v 3 + v 4 ≤ 1

/-- The table: the ten rows' cliques. -/
def K5T : List (List (Lit 5)) :=
  [[(0, false), (1, false)], [(0, false), (2, false)], [(0, false), (3, false)],
   [(0, false), (4, false)], [(1, false), (2, false)], [(1, false), (3, false)],
   [(1, false), (4, false)], [(2, false), (3, false)], [(2, false), (4, false)],
   [(3, false), (4, false)]]

def K5lits : List (Lit 5) := [(0, false), (1, false), (2, false), (3, false), (4, false)]

/-- Every table clique holds at every point satisfying the ten rows. -/
theorem k5_table_holds (v : Fin 5 → Rat) (h : K5Rows v) : ∀ C ∈ K5T, CliqueAt v C := by
  intro C hC
  simp [K5T] at hC
  unfold K5Rows at h
  rcases hC with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp [CliqueAt, lsum, lval] <;> grind

/-- Every two of the five literals are adjacent, and the greedy walk from x0 over the five
    takes all five. -/
theorem k5_greedy : GreedyInv K5T K5lits ∧ growClique K5T (0, false) K5lits = K5lits := by
  refine ⟨⟨by decide, ?_⟩, by decide⟩
  intro a ha b hb hab
  revert a b
  decide

/-- The cut is `Σ x ≤ 1`. -/
theorem k5_cut_form (v : Fin 5 → Rat) :
    cutLhs v K5lits = v 0 + v 1 + v 2 + v 3 + v 4 ∧ cutRhs K5lits = 1 := by
  simp [cutLhs, cutRhs, plainCols, complCols, K5lits]; grind

/-- x = (1/2, …, 1/2) satisfies the ten rows and violates the cut by 3/2. -/
theorem k5_half_cut_off :
    K5Rows (fun _ => 1/2) ∧ cutLhs (fun _ => (1/2 : Rat)) K5lits - cutRhs K5lits = 3/2 := by
  refine ⟨by unfold K5Rows; grind, ?_⟩
  rw [(k5_cut_form _).1, (k5_cut_form (fun _ => (1/2 : Rat))).2]; grind

/-- No 0/1 point satisfying the rows violates the cut. -/
theorem k5_binary_satisfies (v : Fin 5 → Rat) (h01 : ∀ j, ZeroOne (v j)) (h : K5Rows v) :
    CutHolds v K5lits := by
  have := (clique_iff_cut v K5lits).mp
  apply this
  apply clique_of_pairwise_exclusive v K5lits (fun l _ => h01 l.1) (by decide)
  intro a ha b hb hab
  exact adjacent_exclusive K5T v (k5_table_holds v h)
    (fun C _ l _ => zeroOne_nonneg (lval_zeroOne v l (h01 l.1))) a b
    (k5_greedy.1.2 a ha b hb hab)

/-- The maximum of Σx over the 0/1 points satisfying the rows is 1, and it is attained. -/
theorem k5_max_is_one :
    (∀ v : Fin 5 → Rat, (∀ j, ZeroOne (v j)) → K5Rows v → v 0 + v 1 + v 2 + v 3 + v 4 ≤ 1) ∧
    (∃ v : Fin 5 → Rat, (∀ j, ZeroOne (v j)) ∧ K5Rows v ∧ v 0 + v 1 + v 2 + v 3 + v 4 = 1) := by
  refine ⟨?_, ?_⟩
  · intro v h01 h
    have hc := k5_binary_satisfies v h01 h
    unfold CutHolds at hc; rw [(k5_cut_form v).1, (k5_cut_form v).2] at hc; exact hc
  · refine ⟨fun j => if j.val = 0 then 1 else 0, ?_, ?_, ?_⟩
    · intro j; unfold ZeroOne; by_cases hj : j.val = 0 <;> simp [hj]
    · unfold K5Rows; simp; grind
    · simp; grind

/-! ## K4. A clique contained in a row clique adds nothing (row CUT-23.4's skip) -/

theorem lsum_le_of_sub (y : Fin n → Rat) : ∀ (C R : List (Lit n)), C.Nodup →
    (∀ l ∈ C, l ∈ R) → (∀ l ∈ R, 0 ≤ lval y l) → lsum y C ≤ lsum y R := by
  intro C
  induction C with
  | nil => intro R _ _ hR; rw [lsum_nil]; exact lsum_nonneg y R hR
  | cons c C ih =>
    intro R hnd hsub hR
    have ⟨hc, hC⟩ := List.nodup_cons.mp hnd
    have hcR : c ∈ R := hsub c (by simp)
    rw [lsum_cons, lsum_erase y R c hcR]
    have hsub' : ∀ l ∈ C, l ∈ R.erase c := by
      intro l hl
      have hne : l ≠ c := by intro e; subst e; exact hc hl
      exact (List.mem_erase_of_ne hne).mpr (hsub l (by simp [hl]))
    have := ih (R.erase c) hC hsub' (fun l hl => hR l (List.mem_of_mem_erase hl))
    grind

/-- K4: C ⊆ R, C without repetition, the row clique R holds at y and every literal of R is
    ≥ 0 at y: the cut of C holds at y, so skipping C loses no violated cut. -/
theorem contained_adds_nothing (y : Fin n → Rat) (C R : List (Lit n)) (hnd : C.Nodup)
    (hsub : ∀ l ∈ C, l ∈ R) (hR : ∀ l ∈ R, 0 ≤ lval y l) (hrow : CliqueAt y R) :
    CutHolds y C := by
  apply (clique_iff_cut y C).mp
  unfold CliqueAt at *
  have := lsum_le_of_sub y C R hnd hsub hR
  grind

/-- Where it stops: a literal of R negative at y (its column outside [0, 1]).
    R = {x, y'}, C = {x}, at x = 3/2, y' = −1/2: R holds (sum 1), C's cut `x ≤ 1` fails. -/
theorem contained_negative_counterexample :
    let v : Fin 2 → Rat := fun j => if j.val = 0 then 3/2 else -1/2
    CliqueAt v [(0, false), (1, false)] ∧ ¬ CutHolds v [((0 : Fin 2), false)] := by
  simp [CliqueAt, CutHolds, cutLhs, cutRhs, plainCols, complCols, lsum, lval]; grind

/-- And without "C without repetition": C = [x, x] ⊆ R = {x} at x = 1. -/
theorem contained_repeated_counterexample :
    let v : Fin 1 → Rat := fun _ => 1
    (∀ l ∈ ([(0, false), (0, false)] : List (Lit 1)), l ∈ ([(0, false)] : List (Lit 1))) ∧
    CliqueAt v [(0, false)] ∧ ¬ CutHolds v [(0, false), (0, false)] := by
  simp [CliqueAt, CutHolds, cutLhs, cutRhs, plainCols, complCols, lsum, lval]; grind

/-! ## K5. Where the claims stop -/

/-! ### (a) One wrong edge.  Columns x, y, z binary; one row x + y ≤ 1.  The table holds the
  valid edge {x, y} and the wrong edge {y, z}; the greedy clique {y, z} gives `y + z ≤ 1`,
  which cuts off the feasible 0/1 point (0, 1, 1). -/

def wrongP : LP 1 3 where
  A := fun _ j => if j.val = 2 then 0 else 1
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => some 1
  xl := fun _ => some 0
  xu := fun _ => some 1

def wrongT : List (List (Lit 3)) := [[(0, false), (1, false)], [(1, false), (2, false)]]

theorem act_wrongP (v : Fin 3 → Rat) (i : Fin 1) : act wrongP v i = v 0 + v 1 := by
  simp [act, dot, sumN, wrongP]; grind

theorem wrong_edge_cuts_off_feasible :
    let v : Fin 3 → Rat := fun j => if j.val = 0 then 0 else 1
    Valid wrongP (fun _ => True) [(0, false), (1, false)] ∧
    GreedyInv wrongT [(1, false), (2, false)] ∧
    (∀ j, Binary wrongP (fun _ => True) j) ∧
    MFeasible wrongP (fun _ => True) v ∧ ¬ CutHolds v [(1, false), (2, false)] := by
  intro v
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro x hx
    have hr := (hx.1.1 0).2 1 rfl
    rw [act_wrongP] at hr
    simp [CliqueAt, lsum, lval]; grind
  · refine ⟨by decide, ?_⟩
    intro a ha b hb hab
    revert a b; decide
  · intro j; exact ⟨trivial, rfl, rfl⟩
  · refine ⟨⟨fun i => ⟨fun l hl => by simp [wrongP] at hl, fun u hu => ?_⟩, fun j => ?_⟩, ?_⟩
    · simp [wrongP] at hu; subst hu; rw [act_wrongP]; simp [v] <;> grind
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · simp [wrongP] at hl; subst hl; simp only [v]; split <;> grind
      · simp [wrongP] at hu; subst hu; simp only [v]; split <;> grind
    · intro k _
      by_cases hk : k.val = 0
      · exact ⟨0, by simp only [v, hk, ite_true]; simp⟩
      · exact ⟨1, by simp only [v, hk, ite_false]; simp⟩
  · simp [CutHolds, cutLhs, cutRhs, plainCols, complCols, v]; grind

/-! ### (b) A column that is not binary.  Columns x, y, w; rows x + w ≤ 1, y + w ≤ 1,
  x + y ≤ 1; bounds [0, 1].  The table of the three rows is valid; {x, y, w} is pairwise
  adjacent and its cut is `x + y + w ≤ 1`. -/

def tri : LP 3 3 where
  A := fun i j => if (i.val = 0 ∧ j.val = 1) ∨ (i.val = 1 ∧ j.val = 0) ∨ (i.val = 2 ∧ j.val = 2)
    then 0 else 1
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => some 1
  xl := fun _ => some 0
  xu := fun _ => some 1

def triT : List (List (Lit 3)) :=
  [[(0, false), (2, false)], [(1, false), (2, false)], [(0, false), (1, false)]]

def triD : List (Lit 3) := [(0, false), (1, false), (2, false)]

theorem act_tri (v : Fin 3 → Rat) :
    act tri v 0 = v 0 + v 2 ∧ act tri v 1 = v 1 + v 2 ∧ act tri v 2 = v 0 + v 1 := by
  simp [act, dot, sumN, tri]; grind

theorem tri_rows (v : Fin 3 → Rat) (h : Feasible tri v) :
    v 0 + v 2 ≤ 1 ∧ v 1 + v 2 ≤ 1 ∧ v 0 + v 1 ≤ 1 := by
  have h0 := (h.1 0).2 1 rfl
  have h1 := (h.1 1).2 1 rfl
  have h2 := (h.1 2).2 1 rfl
  have ⟨e0, e1, e2⟩ := act_tri v
  rw [e0] at h0; rw [e1] at h1; rw [e2] at h2
  exact ⟨h0, h1, h2⟩

theorem triT_valid (I : Fin 3 → Prop) : ∀ C ∈ triT, Valid tri I C := by
  intro C hC y hy
  have ⟨h0, h1, h2⟩ := tri_rows y hy.1
  simp [triT] at hC
  rcases hC with rfl | rfl | rfl <;> simp [CliqueAt, lsum, lval] <;> grind

theorem triD_greedy : GreedyInv triT triD ∧ growClique triT (0, false) triD = triD := by
  refine ⟨⟨by decide, ?_⟩, by decide⟩
  intro a ha b hb hab
  revert a b; decide

theorem tri_cut_form (v : Fin 3 → Rat) : CutHolds v triD ↔ v 0 + v 1 + v 2 ≤ 1 := by
  simp [CutHolds, cutLhs, cutRhs, plainCols, complCols, triD]; constructor <;> intro h <;> grind

/-- Three continuous columns (no column integer): the point (1/2, 1/2, 1/2) is feasible and
    violates the cut by 1/2. -/
theorem three_continuous_cut_off :
    MFeasible tri (fun _ => False) (fun _ => 1/2) ∧
    ¬ CutHolds (fun _ => (1/2 : Rat)) triD := by
  refine ⟨⟨⟨fun i => ⟨fun l hl => by simp [tri] at hl, fun u hu => ?_⟩, fun j => ?_⟩,
    fun k hk => absurd hk id⟩, ?_⟩
  · simp [tri] at hu; subst hu
    have ⟨e0, e1, e2⟩ := act_tri (fun _ => (1/2 : Rat))
    have hi : i = 0 ∨ i = 1 ∨ i = 2 := by
      rcases i with ⟨v, hv⟩
      have : v = 0 ∨ v = 1 ∨ v = 2 := by omega
      rcases this with rfl | rfl | rfl
      · exact Or.inl rfl
      · exact Or.inr (Or.inl rfl)
      · exact Or.inr (Or.inr rfl)
    rcases hi with rfl | rfl | rfl
    · rw [e0]; grind
    · rw [e1]; grind
    · rw [e2]; grind
  · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · simp [tri] at hl; subst hl; grind
    · simp [tri] at hu; subst hu; grind
  · rw [tri_cut_form]; grind

/-- The brief's wording, read as ONE non-binary column beside binaries: REFUTED.  With x, y
    binary and only w continuous in [0, 1] the cut `x + y + w ≤ 1` holds at every feasible
    point. -/
theorem one_continuous_cut_valid (y : Fin 3 → Rat)
    (hy : MFeasible tri (fun j => j.val ≠ 2) y) : CutHolds y triD := by
  have hx := binary_zeroOne _ _ 0 ⟨by decide, rfl, rfl⟩ y hy
  have hy1 := binary_zeroOne _ _ 1 ⟨by decide, rfl, rfl⟩ y hy
  have hw := (hy.1.2 2).1 0 rfl
  have hw1 := (hy.1.2 2).2 1 rfl
  have ⟨h0, h1, h2⟩ := tri_rows y hy.1
  rw [tri_cut_form]
  unfold ZeroOne at hx hy1
  grind

/-- The general statement behind it: in a list without repetition, pairwise exclusive, with
    every value 0 or 1 except one literal a whose value is at most 1, the clique holds
    (no lower bound on a's value is needed). -/
theorem one_fractional_clique (y : Fin n → Rat) (D : List (Lit n)) (a : Lit n) (ha : a ∈ D)
    (hnd : D.Nodup) (h01 : ∀ l ∈ D, l ≠ a → ZeroOne (lval y l)) (ha1 : lval y a ≤ 1)
    (hex : ∀ b ∈ D, ∀ c ∈ D, b ≠ c → Exclusive y b c) : CliqueAt y D := by
  unfold CliqueAt
  rw [lsum_erase y D a ha]
  have hmem : ∀ b ∈ D.erase a, b ∈ D ∧ b ≠ a := by
    intro b hb
    exact ⟨List.mem_of_mem_erase hb, ((List.Nodup.mem_erase_iff hnd).mp hb).1⟩
  have hndE : (D.erase a).Nodup := List.Nodup.erase a hnd
  have hv01 : ∀ q ∈ (D.erase a).map (lval y), ZeroOne q := by
    intro q hq
    rcases List.mem_map.mp hq with ⟨b, hb, rfl⟩
    exact h01 b (hmem b hb).1 (hmem b hb).2
  have hp : (D.erase a).Pairwise (Exclusive y) :=
    List.Pairwise.imp_of_mem (fun hb hc hne => hex _ (hmem _ hb).1 _ (hmem _ hc).1 hne) hndE
  have hsE : lsum y (D.erase a) ≤ 1 :=
    sum_le_one_of_pairwise _ hv01 (List.pairwise_map.mpr hp)
  by_cases h1 : ∃ b ∈ D.erase a, lval y b = 1
  · obtain ⟨b, hb, hb1⟩ := h1
    have := hex a ha b (hmem b hb).1 (Ne.symm (hmem b hb).2)
    unfold Exclusive at this
    grind
  · have hz : ∀ q ∈ (D.erase a).map (lval y), q = 0 := by
      intro q hq
      rcases List.mem_map.mp hq with ⟨b, hb, rfl⟩
      rcases h01 b (hmem b hb).1 (hmem b hb).2 with h | h
      · exact h
      · exact absurd ⟨b, hb, h⟩ h1
    have : lsum y (D.erase a) = 0 := sum_zero_of_all_zero _ hz
    grind

/-- Two continuous columns beside one binary are harmless too: with x binary and y, w
    continuous in [0, 1] the cut `x + y + w ≤ 1` holds at every feasible point; it takes three
    columns that are not binary to break the cut (`three_continuous_cut_off`). -/
theorem two_continuous_cut_valid (y : Fin 3 → Rat)
    (hy : MFeasible tri (fun j => j.val = 0) y) : CutHolds y triD := by
  have hx := binary_zeroOne _ _ 0 ⟨by decide, rfl, rfl⟩ y hy
  have hy0 := (hy.1.2 1).1 0 rfl
  have hw0 := (hy.1.2 2).1 0 rfl
  have ⟨h0, h1, h2⟩ := tri_rows y hy.1
  rw [tri_cut_form]
  unfold ZeroOne at hx
  grind

/-! ## Axioms -/

#print axioms lsum_eq_cut
#print axioms clique_iff_cut
#print axioms ex_cut_x_ybar
#print axioms ex_cut_xyz
#print axioms ex_cut_xbar_ybar
#print axioms binary_zeroOne
#print axioms greedy_step
#print axioms greedy_step_adj
#print axioms growFrom_inv
#print axioms growClique_inv
#print axioms cut_valid
#print axioms growClique_cut_valid
#print axioms noCompl_cut_valid
#print axioms cut_with_both
#print axioms k5_table_holds
#print axioms k5_greedy
#print axioms k5_cut_form
#print axioms k5_half_cut_off
#print axioms k5_binary_satisfies
#print axioms k5_max_is_one
#print axioms lsum_le_of_sub
#print axioms contained_adds_nothing
#print axioms contained_negative_counterexample
#print axioms contained_repeated_counterexample
#print axioms wrong_edge_cuts_off_feasible
#print axioms triT_valid
#print axioms triD_greedy
#print axioms three_continuous_cut_off
#print axioms one_continuous_cut_valid
#print axioms two_continuous_cut_valid
#print axioms one_fractional_clique

end CliqueCuts
