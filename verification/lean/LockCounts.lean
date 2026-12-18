/-! The lock claim of `CompiledLP.lockCounts()` (§8.2, PRP-01.7), in exact arithmetic over `Int`:
a column with no up-lock in a row can be raised, and one with no down-lock lowered, without
violating the row where it holds. A row is a list of entries (column, coefficient), columns may
repeat, with optional sides `lo ≤ Σ a·x ≤ hi`. -/

/-- The row's activity at the point `x`. -/
def act : List (Nat × Int) → (Nat → Int) → Int
  | [], _ => 0
  | e :: es, x => e.2 * x e.1 + act es x

/-- The row holds at `x`: each side it has is met. -/
def holds (lo hi : Option Int) (es : List (Nat × Int)) (x : Nat → Int) : Prop :=
  (∀ l, lo = some l → l ≤ act es x) ∧ (∀ u, hi = some u → act es x ≤ u)

/-- `x` with column `j` moved by `d`. -/
def move (x : Nat → Int) (j : Nat) (d : Int) : Nat → Int :=
  fun k => if k = j then x k + d else x k

/-- The difference of the activities is d times the coefficients of `j` summed. -/
def coefSum (j : Nat) : List (Nat × Int) → Int
  | [] => 0
  | e :: es => (if e.1 = j then e.2 else 0) + coefSum j es

theorem act_move (es : List (Nat × Int)) (x : Nat → Int) (j : Nat) (d : Int) :
    act es (move x j d) = act es x + coefSum j es * d := by
  induction es with
  | nil => simp [act, coefSum]
  | cons e es ih =>
    simp only [act, coefSum, ih, move]
    by_cases h : e.1 = j
    · simp [h, Int.mul_add, Int.add_mul]; omega
    · simp [h]; omega

theorem coefSum_nonpos (j : Nat) (es : List (Nat × Int))
    (h : ∀ e ∈ es, e.1 = j → e.2 ≤ 0) : coefSum j es ≤ 0 := by
  induction es with
  | nil => simp [coefSum]
  | cons e es ih =>
    have h1 := h e (List.mem_cons_self ..)
    have h2 := ih (fun e' m => h e' (List.mem_cons_of_mem _ m))
    simp only [coefSum]; split <;> omega

theorem coefSum_nonneg (j : Nat) (es : List (Nat × Int))
    (h : ∀ e ∈ es, e.1 = j → 0 ≤ e.2) : 0 ≤ coefSum j es := by
  induction es with
  | nil => simp [coefSum]
  | cons e es ih =>
    have h1 := h e (List.mem_cons_self ..)
    have h2 := ih (fun e' m => h e' (List.mem_cons_of_mem _ m))
    simp only [coefSum]; split <;> omega

/-- No up-lock: an entry of `j` with a > 0 needs no upper side, with a < 0 no lower side. -/
theorem raise_keeps_row (lo hi : Option Int) (es : List (Nat × Int)) (x : Nat → Int)
    (j : Nat) (d : Int) (hd : 0 ≤ d) (hx : holds lo hi es x)
    (noUp : ∀ e ∈ es, e.1 = j → (0 < e.2 → hi = none) ∧ (e.2 < 0 → lo = none)) :
    holds lo hi es (move x j d) := by
  rw [holds, act_move]
  refine ⟨fun l hl => ?_, fun u hu => ?_⟩
  · have hs := coefSum_nonneg j es (fun e m he => by
      have := (noUp e m he).2; rw [hl] at this; exact Int.not_lt.mp (fun h' => nomatch this h'))
    have := hx.1 l hl
    have := Int.mul_nonneg hs hd; omega
  · have hs := coefSum_nonpos j es (fun e m he => by
      have := (noUp e m he).1; rw [hu] at this; exact Int.not_lt.mp (fun h' => nomatch this h'))
    have := hx.2 u hu
    have := Int.mul_nonneg (Int.neg_nonneg_of_nonpos hs) hd
    rw [Int.neg_mul] at this; omega

/-- No down-lock, the mirror: an entry of `j` with a > 0 needs no lower side, with a < 0 no
upper side; then `j` can be lowered by `d ≥ 0`. -/
theorem lower_keeps_row (lo hi : Option Int) (es : List (Nat × Int)) (x : Nat → Int)
    (j : Nat) (d : Int) (hd : 0 ≤ d) (hx : holds lo hi es x)
    (noDown : ∀ e ∈ es, e.1 = j → (0 < e.2 → lo = none) ∧ (e.2 < 0 → hi = none)) :
    holds lo hi es (move x j (-d)) := by
  rw [holds, act_move]
  refine ⟨fun l hl => ?_, fun u hu => ?_⟩
  · have hs := coefSum_nonpos j es (fun e m he => by
      have := (noDown e m he).1; rw [hl] at this; exact Int.not_lt.mp (fun h' => nomatch this h'))
    have := hx.1 l hl
    have := Int.mul_nonneg (Int.neg_nonneg_of_nonpos hs) hd
    rw [Int.neg_mul] at this; rw [Int.mul_neg]; omega
  · have hs := coefSum_nonneg j es (fun e m he => by
      have := (noDown e m he).2; rw [hu] at this; exact Int.not_lt.mp (fun h' => nomatch this h'))
    have := hx.2 u hu
    have := Int.mul_nonneg hs hd
    rw [Int.mul_neg]; omega

#print axioms raise_keeps_row
#print axioms lower_keeps_row
