/-
  FeasibilityJumpWork.lean — the work counter of `FeasibilityJump` (groups FJ-01 to FJ-04), and the
  bound on one `step()` that `stepWorkLimit` states.

  Core Lean 4.36.0 only (no Mathlib, no Batteries). Check with the binary itself:
    ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean FeasibilityJumpWork.lean

  THE CLAIM (FeasibilityJump.swift, lines 176–180, and the comments of `run`, lines 254–256,
  and of `searchRecord`, lines 334–337, which rest on it): one `step()` adds at most
  `samples + n + m + 4·nnz` to `work`, `samples = 25` (Constants.swift line 281).

  THE VERDICT. The bound holds when no column has two stored entries in one row (`D = 1`
  below): `step_le_claim`. It is FALSE without that hypothesis: a column with 7 stored entries
  in one row of a 1×1 matrix makes one move step add 64 (71 as the first step) against a bound
  of 55 (`dup_counterexample`). The hypothesis holds for every matrix built by
  `SparseCSC.fromTriplets` (it sums duplicate positions, SparseCSC.swift lines 75–76, 103–117)
  and by `compile` (a `LinearExpr` keeps each variable once, LinearExpr.swift lines 30–31), but
  not for one passed to the public `SparseCSC.init` (lines 18–28 check shapes only) or to
  `CompiledLP.init(a:…, transpose:)` (CompiledLP.swift lines 125–137, no check), and
  `SparseCSC.transposed()` (lines 54–73) keeps duplicates. The bound that holds always, with D
  the most stored entries a column has in one row (D ≥ 1): `samples + n + m + (3 + D)·nnz`
  (`step_le_D`); without naming D: `samples + n + m + 3·nnz + nnz²` (`step_le_any`).
  All three need `samples ≥ 1` (it is 25): on a matrix with no entry and n = m = 0 a bump
  still adds 1 (line 501), and only `samples` pays for it.

  THE MODEL (what is model, what is code).
  * The matrix is a list `E` of stored entries `(row, column)`, in any order; `nnz = E.length`
    (CompiledLP.swift line 151: `nnz` is `a.nnz`, the stored entries of `a`).
    `colLen E j` = the entries of column j = `lp.a.count(inColumn: j)`;
    `colRows E j` = the rows of column j's entries with repeats, = the walk
    `for p in lp.a.range(ofColumn: j) { … lp.a.rowIndex[p] … }`.
  * The row view `lp.aT` is a function `rl : row → list of columns`. The code charges
    `entries.count` of the row (line 546), i.e. `(rl r).length`. Hypothesis `Shape.transpose`:
    `(rl r).length = rowLen E r`, which holds when `aT` is `a.transposed()` (CompiledLP.swift
    line 137, SparseCSC.swift lines 54–73) or the CSR scratch arrays of `compile` (Compile.swift
    lines 285–287). Which columns `rl r` lists does not enter any bound proved here.
  * `Shape.cols_lt`: every entry's column is below n (a CSC matrix with n columns).
  * Code `pass` / `recomputedInPass` (lines 445–446, 502, 542–543) is the list `seen` of
    columns recomputed in the current pass; a new pass starts it empty (a fresh stamp).
  * `violatedRows` is a list without repeats: `noteViolation` (lines 828–841) adds a row only
    when its position is −1 and removes it by its position. This is hypothesis `NoRep V`.

  THE COST OF ONE STEP, taken from the code (every `work +=` of the file):
  * first step only (lines 465–468): `recompute` of every column 0..<n (line 467); each
    `recompute(column:)` adds `colLen` (line 739) and nothing else in it adds work (lines
    728–740, 629–717 have no `work +=`). Sum: Σ_{j<n} colLen j = nnz (`first_cost`).
  * a move (lines 469–471): `sampleMove` adds `draws` (line 763), 1 ≤ draws ≤ samples (line 758;
    count ≥ 1 by line 755). Then `jump` (lines 441–449): `move` adds colLen c (line 425); if the
    value stays (lines 442, 444) that is all: `Step.stays`. Otherwise (`Step.jumps`) a new pass
    stamps c (lines 445–446), `recompute(c)` adds colLen c (line 447), and for each entry p of
    column c, repeats included (line 448), `recomputeColumns(ofRow:)` adds the row's length
    (line 546) and colLen of each column of the row not yet stamped in the pass (lines 540–545).
  * a local minimum (lines 473–475), `bumpWeights` (lines 500–519): 1 (line 501), a new pass
    (line 502).
    - with violated rows V (`Step.bump`): `recomputeColumns` of each row of V in one pass
      (line 516); the loop of lines 511–515 adds no work.
    - with none (`Step.candidate`): n (line 508) and `recompute` of every column (line 509);
      the loops of lines 511–516 run over the empty list.
    - then, at most once (one `if`, line 518), `rescaleWeights` (lines 525–533): m (line 531)
      and `recompute` of every column (line 532), i.e. m + nnz.
  * `step()` returns after the move (line 471): no step pays both a move and a bump.

  WHERE THE MODEL SIMPLIFIES. Work is a natural number here, an `Int` in Swift (no overflow is
  modelled). The order in which a row lists its columns is left open (`rl`), and the first
  step's and a rescale's recompute of all columns is a sum over `allCols n` (n−1 down to 0) —
  the code's order 0..<n gives the same sum. Draws, rescale flags and the violated list are
  parameters: which values the floating-point search takes is not modelled, only that the
  counts above are what the code adds for them.

  CONTENTS.
  * §1 counting: `cnt_le_length`, `sumOver_cnt` (the swap of the two sums), `sum_cnt_le`,
    `sum_cnt_allCols`, `occ_keysOf_le`.
  * §2 a pass: `walk_spec`, `walkRows_spec` — the columns recomputed in one pass cost the
    sum of their lengths, each column once, so at most nnz.
  * §3 the kinds of step: `first_cost`, `stays_le`, `jumps_le`, `bump_le`, `candidate_le`,
    `step_ge_one`.
  * §4 any step: `step_le_D`, `step_le_claim`, `step_le_any`, `first_bump_rescale_le`.
  * §5 what breaks it: `dup_counterexample`.
  * §6 the consequences for `run` and `searchRecord`: `run_below`, `run_start_used`,
    `run_below_or_start`, `run_below_of_start`, `run_negative_budget`, `run_dup_exceeds`,
    `search_below`, `search_at_least`.
-/

namespace FeasibilityJumpWork

/-! ## §0 The model -/

/-- A stored entry: (row, column). -/
abbrev Entry := Nat × Nat

/-- The entries of `E` whose `key` is `k`. -/
def cnt (key : Entry → Nat) : List Entry → Nat → Nat
  | [], _ => 0
  | e :: es, k => (if key e = k then 1 else 0) + cnt key es k

/-- The stored entries of column `j`: `lp.a.count(inColumn: j)`. -/
def colLen (E : List Entry) (j : Nat) : Nat := cnt Prod.snd E j
/-- The stored entries of row `r`. -/
def rowLen (E : List Entry) (r : Nat) : Nat := cnt Prod.fst E r

/-- The `other` coordinates of the entries whose `key` is `k`, repeats kept, in `E`'s order. -/
def keysOf (key other : Entry → Nat) : List Entry → Nat → List Nat
  | [], _ => []
  | e :: es, k => if key e = k then other e :: keysOf key other es k else keysOf key other es k

/-- The rows of column `j`'s entries, one per entry: the rows `jump` walks (line 448). -/
def colRows (E : List Entry) (j : Nat) : List Nat := keysOf Prod.snd Prod.fst E j
/-- The columns of row `r`'s entries, one per entry: the transpose built from `E`. -/
def rowCols (E : List Entry) (r : Nat) : List Nat := keysOf Prod.fst Prod.snd E r

/-- How often `k` occurs in `L`. -/
def occ : List Nat → Nat → Nat
  | [], _ => 0
  | x :: xs, k => (if x = k then 1 else 0) + occ xs k

/-- No element of `L` occurs twice. -/
def NoRep (L : List Nat) : Prop := ∀ k, occ L k ≤ 1

def sumOver (f : Nat → Nat) : List Nat → Nat
  | [] => 0
  | x :: xs => f x + sumOver f xs

def sumEnt (g : Entry → Nat) : List Entry → Nat
  | [] => 0
  | e :: es => g e + sumEnt g es

/-- The columns 0..<n (as n−1, …, 0). -/
def allCols : Nat → List Nat
  | 0 => []
  | n + 1 => n :: allCols n

/-- What recomputing the columns of `L` costs, one `colLen` each (line 739). -/
def sumCols (E : List Entry) (L : List Nat) : Nat := sumOver (colLen E) L

/-- One `recomputeColumns(ofRow:)` loop (lines 540–545) over the columns `js` of a row, with
`seen` the columns stamped in the pass: the recompute work and the stamped columns after. -/
def walk (E : List Entry) : List Nat → List Nat → Nat × List Nat
  | seen, [] => (0, seen)
  | seen, j :: js =>
    if j ∈ seen then walk E seen js
    else
      let p := walk E (j :: seen) js
      (colLen E j + p.1, p.2)

/-- `recomputeColumns(ofRow:)` for each row of `rs` in one pass: the row's length
(line 546) plus the walk's recompute work, with the stamps carried from row to row. -/
def walkRows (E : List Entry) (rl : Nat → List Nat) : List Nat → List Nat → Nat × List Nat
  | seen, [] => (0, seen)
  | seen, r :: rs =>
    let p := walk E seen (rl r)
    let q := walkRows E rl p.2 rs
    ((rl r).length + p.1 + q.1, q.2)

/-- The kinds of step, by the path `step()` takes. -/
inductive Step where
  /-- a move whose jump value is the current value (lines 442, 444) -/
  | stays (c draws : Nat)
  /-- a move that changes the value (lines 443–448) -/
  | jumps (c draws : Nat)
  /-- a bump with violated rows `V` (lines 511–518) -/
  | bump (V : List Nat) (rescale : Bool)
  /-- a candidate, no violated row (lines 504–510, 517–518) -/
  | candidate (rescale : Bool)

/-- `rescaleWeights()` (lines 525–533) when called: m + the recompute of every column. -/
def rescaleCost (E : List Entry) (n m : Nat) (b : Bool) : Nat :=
  if b then m + sumCols E (allCols n) else 0

/-- What one step adds to `work` after the first step's recomputation. -/
def stepCost (E : List Entry) (rl : Nat → List Nat) (n m : Nat) : Step → Nat
  | .stays c d => d + colLen E c
  | .jumps c d => d + colLen E c + colLen E c + (walkRows E rl [c] (colRows E c)).1
  | .bump V b => 1 + (walkRows E rl [] V).1 + rescaleCost E n m b
  | .candidate b => 1 + n + sumCols E (allCols n) + rescaleCost E n m b

/-- The first step's recomputation of every column (line 467). -/
def firstCost (E : List Entry) (n : Nat) (first : Bool) : Nat :=
  if first then sumCols E (allCols n) else 0

/-- What one `step()` adds to `work`; `first` is `!started` (line 465). -/
def cost (E : List Entry) (rl : Nat → List Nat) (n m : Nat) (first : Bool) (s : Step) : Nat :=
  firstCost E n first + stepCost E rl n m s

/-- The shape of the matrix: CSC with n columns, and a row view of the right lengths. -/
structure Shape (E : List Entry) (rl : Nat → List Nat) (n : Nat) : Prop where
  cols_lt : ∀ e ∈ E, e.2 < n
  transpose : ∀ r, (rl r).length = rowLen E r

/-- What the code guarantees of a step's parameters: draws ≤ samples (line 758), violated rows
without repeats (lines 828–841); and, the hypothesis the claim needs, the moved column has at
most `D` stored entries in any one row. -/
def StepOK (E : List Entry) (S D : Nat) : Step → Prop
  | .stays _ d => d ≤ S
  | .jumps c d => d ≤ S ∧ ∀ r, occ (colRows E c) r ≤ D
  | .bump V _ => NoRep V
  | .candidate _ => True

/-! ## §1 Counting -/

theorem cnt_le_length (key : Entry → Nat) (k : Nat) : ∀ E, cnt key E k ≤ E.length
  | [] => by simp [cnt]
  | e :: es => by
    have := cnt_le_length key k es
    simp only [cnt, List.length_cons]; split <;> omega

theorem cnt_eq_sumEnt (key : Entry → Nat) (x : Nat) :
    ∀ E, cnt key E x = sumEnt (fun e => if x = key e then 1 else 0) E
  | [] => rfl
  | e :: es => by
    simp only [cnt, sumEnt]
    rw [cnt_eq_sumEnt key x es]
    by_cases h : key e = x
    · simp [h]
    · have h' : ¬ x = key e := fun h2 => h h2.symm
      simp [h, h']

theorem sumEnt_add (f g : Entry → Nat) :
    ∀ E, sumEnt (fun e => f e + g e) E = sumEnt f E + sumEnt g E
  | [] => rfl
  | e :: es => by simp only [sumEnt]; rw [sumEnt_add f g es]; omega

theorem sumEnt_zero : ∀ E, sumEnt (fun _ => 0) E = 0
  | [] => rfl
  | _ :: es => by simp only [sumEnt]; rw [sumEnt_zero es]

/-- The swap: summing over `L` the entries of each key counts each entry as often as its key
occurs in `L`. -/
theorem sumOver_cnt (key : Entry → Nat) (E : List Entry) :
    ∀ L, sumOver (cnt key E) L = sumEnt (fun e => occ L (key e)) E
  | [] => by
    have : (fun e : Entry => occ [] (key e)) = fun _ => 0 := by funext e; rfl
    rw [this, sumEnt_zero]; rfl
  | x :: L => by
    show cnt key E x + sumOver (cnt key E) L = _
    rw [sumOver_cnt key E L, cnt_eq_sumEnt key x E, ← sumEnt_add]
    rfl

theorem sumEnt_le (g : Entry → Nat) (D : Nat) (h : ∀ e, g e ≤ D) :
    ∀ E, sumEnt g E ≤ D * E.length
  | [] => by simp [sumEnt]
  | e :: es => by
    have h1 := sumEnt_le g D h es
    have h2 := h e
    simp only [sumEnt, List.length_cons, Nat.mul_succ]; omega

/-- Summing the key counts over a list in which no key occurs more than D times gives at most
D·nnz. With D = 1: columns (or rows) without repeats cost at most nnz. -/
theorem sum_cnt_le (key : Entry → Nat) (E : List Entry) (L : List Nat) (D : Nat)
    (h : ∀ k, occ L k ≤ D) : sumOver (cnt key E) L ≤ D * E.length := by
  rw [sumOver_cnt]; exact sumEnt_le _ D (fun e => h (key e)) E

theorem occ_allCols (k : Nat) : ∀ n, occ (allCols n) k = if k < n then 1 else 0
  | 0 => by simp [allCols, occ]
  | n + 1 => by
    simp only [allCols, occ, occ_allCols k n]
    by_cases h1 : n = k
    · subst h1; simp
    · by_cases h2 : k < n
      · have : k < n + 1 := by omega
        simp [h1, h2, this]
      · have : ¬ k < n + 1 := by omega
        simp [h1, h2, this]

theorem sumEnt_one (g : Entry → Nat) : ∀ E, (∀ e ∈ E, g e = 1) → sumEnt g E = E.length
  | [], _ => rfl
  | e :: es, h => by
    have h1 := h e (by simp)
    have h2 := sumEnt_one g es (fun e' he' => h e' (by simp [he']))
    simp only [sumEnt, List.length_cons]; omega

/-- Every key below n: the key counts over 0..<n sum to nnz exactly. -/
theorem sum_cnt_allCols (key : Entry → Nat) (E : List Entry) (n : Nat)
    (h : ∀ e ∈ E, key e < n) : sumOver (cnt key E) (allCols n) = E.length := by
  rw [sumOver_cnt]
  exact sumEnt_one _ E (fun e he => by rw [occ_allCols]; simp [h e he])

theorem occ_le_length (k : Nat) : ∀ L, occ L k ≤ L.length
  | [] => by simp [occ]
  | x :: xs => by
    have := occ_le_length k xs
    simp only [occ, List.length_cons]; split <;> omega

theorem keysOf_length (key other : Entry → Nat) (k : Nat) :
    ∀ E, (keysOf key other E k).length = cnt key E k
  | [] => rfl
  | e :: es => by
    have := keysOf_length key other k es
    by_cases h : key e = k
    · simp [keysOf, cnt, h, this]; omega
    · simp [keysOf, cnt, h, this]

/-- Without any hypothesis, a row occurs among the moved column's rows at most nnz times. -/
theorem occ_keysOf_le (E : List Entry) (c r : Nat) : occ (colRows E c) r ≤ E.length := by
  have h1 := occ_le_length r (colRows E c)
  have h2 := keysOf_length Prod.snd Prod.fst c E
  have h3 := cnt_le_length Prod.snd c E
  unfold colRows at h1 ⊢; omega

theorem occ_zero_of_not_mem (j : Nat) : ∀ L, j ∉ L → occ L j = 0
  | [], _ => rfl
  | x :: L, h => by
    have h1 : x ≠ j := by intro hx; subst hx; exact h (by simp)
    have h2 : j ∉ L := fun hm => h (by simp [hm])
    simp [occ, h1, occ_zero_of_not_mem j L h2]

theorem sumOver_congr (f g : Nat → Nat) (h : ∀ x, f x = g x) : ∀ L, sumOver f L = sumOver g L
  | [] => rfl
  | x :: xs => by simp only [sumOver]; rw [h x, sumOver_congr f g h xs]

theorem colLen_le (E : List Entry) (c : Nat) : colLen E c ≤ E.length := cnt_le_length _ _ _

/-! ## §2 One pass -/

theorem norep_cons (j : Nat) (seen : List Nat) (h : NoRep seen) (hj : j ∉ seen) :
    NoRep (j :: seen) := by
  intro k
  have h0 := occ_zero_of_not_mem j seen hj
  have hk := h k
  simp only [occ]
  by_cases e : j = k
  · subst e; simp; omega
  · simp [e]; omega

/-- A row's walk recomputes each column it stamps once: its work is what the newly stamped
columns cost, and the stamps never repeat. -/
theorem walk_spec (E : List Entry) : ∀ (js seen : List Nat), NoRep seen →
    NoRep (walk E seen js).2 ∧
      (walk E seen js).1 + sumCols E seen = sumCols E (walk E seen js).2
  | [], seen, h => by simp [walk]; exact h
  | j :: js, seen, h => by
    by_cases hj : j ∈ seen
    · have := walk_spec E js seen h
      simp only [walk, hj, ite_true]; exact this
    · obtain ⟨h1, h2⟩ := walk_spec E js (j :: seen) (norep_cons j seen h hj)
      simp only [walk, hj, ite_false]
      refine ⟨h1, ?_⟩
      simp only [sumCols, sumOver] at h2 ⊢
      omega

/-- A pass over the rows `rs`: its work is the rows' lengths plus what the newly stamped
columns cost. -/
theorem walkRows_spec (E : List Entry) (rl : Nat → List Nat) : ∀ (rs seen : List Nat),
    NoRep seen →
    NoRep (walkRows E rl seen rs).2 ∧
      (walkRows E rl seen rs).1 + sumCols E seen
        = sumOver (fun r => (rl r).length) rs + sumCols E (walkRows E rl seen rs).2
  | [], seen, h => by simp [walkRows, sumOver]; exact h
  | r :: rs, seen, h => by
    obtain ⟨p1, p2⟩ := walk_spec E (rl r) seen h
    obtain ⟨q1, q2⟩ := walkRows_spec E rl rs (walk E seen (rl r)).2 p1
    simp only [walkRows, sumOver]
    refine ⟨q1, ?_⟩
    omega

/-- Stamped columns without repeats cost at most nnz. -/
theorem sumCols_norep (E : List Entry) (L : List Nat) (h : NoRep L) : sumCols E L ≤ E.length := by
  have h1 := sum_cnt_le Prod.snd E L 1 h
  have h2 : sumCols E L = sumOver (cnt Prod.snd E) L := rfl
  omega

/-- The rows walked cost their lengths, at most D·nnz when no row occurs more than D times. -/
theorem charge_le (E : List Entry) (rl : Nat → List Nat) (hs : ∀ r, (rl r).length = rowLen E r)
    (rs : List Nat) (D : Nat) (h : ∀ k, occ rs k ≤ D) :
    sumOver (fun r => (rl r).length) rs ≤ D * E.length := by
  rw [sumOver_congr _ (cnt Prod.fst E) (fun r => hs r)]
  exact sum_cnt_le Prod.fst E rs D h

/-- The work of one pass, started with `seen`: at most D·nnz for the rows and nnz for the
columns. -/
theorem pass_le (E : List Entry) (rl : Nat → List Nat) (hs : ∀ r, (rl r).length = rowLen E r)
    (rs seen : List Nat) (D : Nat) (h : ∀ k, occ rs k ≤ D) (hseen : NoRep seen) :
    (walkRows E rl seen rs).1 + sumCols E seen ≤ D * E.length + E.length := by
  obtain ⟨h1, h2⟩ := walkRows_spec E rl rs seen hseen
  have := charge_le E rl hs rs D h
  have := sumCols_norep E _ h1
  omega

/-! ## §3 The kinds of step -/

theorem sumCols_all (E : List Entry) (rl : Nat → List Nat) (n : Nat) (sh : Shape E rl n) :
    sumCols E (allCols n) = E.length :=
  sum_cnt_allCols Prod.snd E n sh.cols_lt

/-- The first step's recomputation of every column adds exactly nnz (line 467). -/
theorem first_cost (E : List Entry) (rl : Nat → List Nat) (n : Nat) (sh : Shape E rl n) :
    firstCost E n true = E.length := by
  simp [firstCost, sumCols_all E rl n sh]

theorem firstCost_le (E : List Entry) (rl : Nat → List Nat) (n : Nat) (sh : Shape E rl n)
    (first : Bool) : firstCost E n first ≤ E.length := by
  cases first <;> simp [firstCost, sumCols_all E rl n sh]

theorem rescaleCost_le (E : List Entry) (rl : Nat → List Nat) (n m : Nat) (sh : Shape E rl n)
    (b : Bool) : rescaleCost E n m b ≤ m + E.length := by
  cases b <;> simp [rescaleCost, sumCols_all E rl n sh]

/-- A move that leaves the value: draws + the column's length ≤ samples + nnz. -/
theorem stays_le (E : List Entry) (rl : Nat → List Nat) (n m c d S : Nat) (hd : d ≤ S) :
    stepCost E rl n m (.stays c d) ≤ S + E.length := by
  have := colLen_le E c
  simp only [stepCost]; omega

/-- A move that changes the value, its column with at most D entries in any one row:
at most samples + (2 + D)·nnz. With D = 1 this is the author's "25 + 3·nnz". -/
theorem jumps_le (E : List Entry) (rl : Nat → List Nat) (n m c d S D : Nat) (sh : Shape E rl n)
    (hd : d ≤ S) (hD : ∀ r, occ (colRows E c) r ≤ D) :
    stepCost E rl n m (.jumps c d) ≤ S + (2 + D) * E.length := by
  have hc : NoRep [c] := by
    intro k; simp only [occ]; split <;> omega
  have h := pass_le E rl sh.transpose (colRows E c) [c] D hD hc
  have hcc : sumCols E [c] = colLen E c := by simp [sumCols, sumOver]
  have := colLen_le E c
  simp only [stepCost]
  rw [hcc] at h
  rw [Nat.add_mul]
  omega

/-- A bump over violated rows without repeats: at most 1 + 2·nnz, and 1 + m + 3·nnz with a
rescale (the rescale's cost counted once, line 518). -/
theorem bump_le (E : List Entry) (rl : Nat → List Nat) (n m : Nat) (sh : Shape E rl n)
    (V : List Nat) (b : Bool) (hV : NoRep V) :
    stepCost E rl n m (.bump V b) ≤ 1 + (if b then m + 3 * E.length else 2 * E.length) := by
  have h := pass_le E rl sh.transpose V [] 1 hV (fun k => by simp [occ])
  have h0 : sumCols E [] = 0 := rfl
  cases b <;> simp [stepCost, rescaleCost, sumCols_all E rl n sh] <;> omega

/-- A candidate: 1 + n + nnz, and 1 + n + m + 2·nnz with a rescale. -/
theorem candidate_le (E : List Entry) (rl : Nat → List Nat) (n m : Nat) (sh : Shape E rl n)
    (b : Bool) :
    stepCost E rl n m (.candidate b) ≤ 1 + n + (if b then m + 2 * E.length else E.length) := by
  cases b <;> simp [stepCost, rescaleCost, sumCols_all E rl n sh] <;> omega

/-- Every step adds at least 1 (line 461): a move draws at least once, a bump counts 1. -/
theorem step_ge_one (E : List Entry) (rl : Nat → List Nat) (n m : Nat) (first : Bool)
    (s : Step) (hd : ∀ c d, (s = .stays c d ∨ s = .jumps c d) → 1 ≤ d) :
    1 ≤ cost E rl n m first s := by
  unfold cost
  cases s with
  | stays c d => have := hd c d (Or.inl rfl); simp only [stepCost]; omega
  | jumps c d => have := hd c d (Or.inr rfl); simp only [stepCost]; omega
  | bump V b => simp only [stepCost]; omega
  | candidate b => simp only [stepCost]; omega

/-! ## §4 Any step -/

/-- THE CORRECTED BOUND. With samples ≥ 1 and every moved column having at most D ≥ 1 stored
entries in any one row, one step, the first included, adds at most samples + n + m + (3 + D)·nnz. -/
theorem step_le_D (E : List Entry) (rl : Nat → List Nat) (n m S D : Nat) (hD : 1 ≤ D)
    (hS : 1 ≤ S) (sh : Shape E rl n) (first : Bool) (s : Step) (ok : StepOK E S D s) :
    cost E rl n m first s ≤ S + n + m + (3 + D) * E.length := by
  have hf := firstCost_le E rl n sh first
  have hmul : (3 + D) * E.length = 3 * E.length + D * E.length := Nat.add_mul _ _ _
  have hD' : E.length ≤ D * E.length := by
    have := Nat.mul_le_mul_right E.length hD; omega
  unfold cost
  cases s with
  | stays c d =>
    have := stays_le E rl n m c d S ok
    omega
  | jumps c d =>
    have := jumps_le E rl n m c d S D sh ok.1 ok.2
    rw [Nat.add_mul] at this
    omega
  | bump V b =>
    have := bump_le E rl n m sh V b ok
    cases b <;> simp at this <;> omega
  | candidate b =>
    have := candidate_le E rl n m sh b
    cases b <;> simp at this <;> omega

/-- THE CLAIM, under its hypothesis: when the moved column has no two stored entries in one
row (`NoRep (colRows E c)`, true of every matrix of `fromTriplets` and `compile`), one step
adds at most samples + n + m + 4·nnz: `stepWorkLimit` (line 180). -/
theorem step_le_claim (E : List Entry) (rl : Nat → List Nat) (n m S : Nat) (hS : 1 ≤ S)
    (sh : Shape E rl n) (first : Bool) (s : Step) (ok : StepOK E S 1 s) :
    cost E rl n m first s ≤ S + n + m + 4 * E.length :=
  step_le_D E rl n m S 1 (Nat.le_refl 1) hS sh first s ok

/-- With no hypothesis on repeated entries (draws ≤ samples, violated rows without repeats,
as the code guarantees): samples + n + m + 3·nnz + nnz². -/
theorem step_le_any (E : List Entry) (rl : Nat → List Nat) (n m S : Nat) (hS : 1 ≤ S)
    (sh : Shape E rl n) (first : Bool) (s : Step)
    (okd : ∀ c d, (s = .stays c d ∨ s = .jumps c d) → d ≤ S)
    (okV : ∀ V b, s = .bump V b → NoRep V) :
    cost E rl n m first s ≤ S + n + m + 3 * E.length + E.length * E.length := by
  by_cases h0 : E.length = 0
  · -- no stored entry: D = 1 gives S + n + m
    have ok1 : StepOK E S 1 s := by
      cases s with
      | stays c d => exact okd c d (Or.inl rfl)
      | jumps c d =>
        refine ⟨okd c d (Or.inr rfl), fun r => ?_⟩
        have := occ_keysOf_le E c r; omega
      | bump V b => exact okV V b rfl
      | candidate b => trivial
    have := step_le_claim E rl n m S hS sh first s ok1
    rw [h0] at this ⊢; simpa using this
  · have hpos : 1 ≤ E.length := by omega
    have okN : StepOK E S E.length s := by
      cases s with
      | stays c d => exact okd c d (Or.inl rfl)
      | jumps c d => exact ⟨okd c d (Or.inr rfl), fun r => occ_keysOf_le E c r⟩
      | bump V b => exact okV V b rfl
      | candidate b => trivial
    have := step_le_D E rl n m S E.length hpos hS sh first s okN
    rw [Nat.add_mul] at this
    omega

/-- The first step being a bump with a rescale: nnz + 1 + m + 3·nnz, inside the claimed limit. -/
theorem first_bump_rescale_le (E : List Entry) (rl : Nat → List Nat) (n m : Nat)
    (sh : Shape E rl n) (V : List Nat) (hV : NoRep V) :
    cost E rl n m true (.bump V true) ≤ 1 + m + 4 * E.length := by
  have h1 := first_cost E rl n sh
  have h2 := bump_le E rl n m sh V true hV
  simp at h2
  unfold cost; omega

/-! ## §5 What breaks it: a column with repeated entries in one row -/

/-- A 1×1 matrix whose one column holds 7 stored entries, all in row 0, as the public
`SparseCSC.init` accepts (`colStart = [0, 7]`, `rowIndex = [0,0,0,0,0,0,0]`). -/
def E7 : List Entry := List.replicate 7 (0, 0)

/-- The claim refuted. The matrix has the CSC shape (its transpose `rowCols E7` is what
`transposed()` builds), the move draws once (1 ≤ 25), the column has 7 entries in row 0.
A move that changes the value then adds 1 + 7 + 7 + 7·7 = 64 > 55 = 25 + 1 + 1 + 4·7, and 71 as
the run's first step; the author's per-move bound 25 + 3·nnz = 46 fails too. The corrected
bound of `step_le_D` with D = 7, 25 + 1 + 1 + 10·7 = 97, holds. -/
theorem dup_counterexample :
    Shape E7 (rowCols E7) 1 ∧ StepOK E7 25 7 (.jumps 0 1) ∧ E7.length = 7 ∧
    occ (colRows E7 0) 0 = 7 ∧
    cost E7 (rowCols E7) 1 1 false (.jumps 0 1) = 64 ∧
    cost E7 (rowCols E7) 1 1 true (.jumps 0 1) = 71 ∧
    25 + 1 + 1 + 4 * E7.length < 64 ∧ 25 + 3 * E7.length < 64 ∧
    71 ≤ 25 + 1 + 1 + (3 + 7) * E7.length := by
  refine ⟨⟨by decide, fun r => ?_⟩, ⟨by decide, fun r => ?_⟩, rfl, rfl, rfl, rfl,
    by decide, by decide, by decide⟩
  · rw [rowCols, keysOf_length]; rfl
  · have := occ_le_length r (colRows E7 0)
    have h : (colRows E7 0).length = 7 := rfl
    omega

/-! ## §6 The consequences for `run` and `searchRecord`

A run (lines 269–289) starts at `work = w` (`nnz`, line 220) and takes the steps of costs `as`,
in order. "No step begins once `work ≥ budget`" (line 271) is `Begins budget w as`. A stall
(line 272) or a stop (line 273) ends the run between steps; it adds no work, and is covered by
letting `as` be any list of steps the loop began. -/

def isum : List Int → Int
  | [] => 0
  | a :: as => a + isum as

/-- Each step of `as` begins with the work below the budget. -/
def Begins (budget : Int) : Int → List Int → Prop
  | _, [] => True
  | w, a :: as => w < budget ∧ Begins budget (w + a) as

/-- At least one step taken, each adding at most L: `work` at return is below budget + L. -/
theorem run_below (budget L : Int) : ∀ (as : List Int) (w : Int), Begins budget w as →
    (∀ a ∈ as, a ≤ L) → as ≠ [] → w + isum as < budget + L
  | [], _, _, _, h => absurd rfl h
  | [a], w, hb, hL, _ => by
    have h1 := hb.1
    have h2 := hL a (by simp)
    simp only [isum]; omega
  | a :: b :: rest, w, hb, hL, _ => by
    have ih := run_below budget L (b :: rest) (w + a) hb.2
      (fun x hx => hL x (List.mem_cons_of_mem a hx)) (by simp)
    simp only [isum] at ih ⊢; omega

/-- When the start alone has used the budget (`budget ≤ w`), no step is taken and `work` at
return is the start's, `nnz`. -/
theorem run_start_used (budget w : Int) (as : List Int) (hw : budget ≤ w)
    (hb : Begins budget w as) : as = [] ∧ w + isum as = w := by
  cases as with
  | nil => exact ⟨rfl, by simp [isum]⟩
  | cons a as => have := hb.1; omega

/-- Exactly what holds at return: below budget + L, or no step taken and `work` is the start's. -/
theorem run_below_or_start (budget L w : Int) (as : List Int) (hb : Begins budget w as)
    (hL : ∀ a ∈ as, a ≤ L) : w + isum as < budget + L ∨ (as = [] ∧ w + isum as = w) := by
  cases as with
  | nil => exact Or.inr ⟨rfl, by simp [isum]⟩
  | cons a as => exact Or.inl (run_below budget L (a :: as) w hb hL (by simp))

/-- When the start is below budget + L — in particular when `0 ≤ budget`, since the start is
nnz < samples + n + m + 4·nnz = L — `work` at return is below budget + L, steps or none. -/
theorem run_below_of_start (budget L w : Int) (as : List Int) (hb : Begins budget w as)
    (hL : ∀ a ∈ as, a ≤ L) (hw : w < budget + L) : w + isum as < budget + L := by
  rcases run_below_or_start budget L w as hb hL with h | ⟨_, h⟩
  · exact h
  · omega

/-- The sentence of line 255 fails only for a budget below −(samples + n + m + 3·nnz): with
nnz = n = m = 0 and budget −25 no step is taken and work 0 is not below −25 + 25. -/
theorem run_negative_budget :
    Begins (-25) 0 [] ∧ ¬ ((0 : Int) + isum [] < -25 + 25) := by
  refine ⟨trivial, ?_⟩; decide

/-- With the counterexample of §5 (start 7, budget 8, limit 55), the first step adds 71 and the
run returns at 78, not below 8 + 55 = 63. -/
theorem run_dup_exceeds : Begins 8 7 [71] ∧ ¬ ((7 : Int) + isum [71] < 8 + 55) := by
  refine ⟨⟨by decide, trivial⟩, ?_⟩; decide

/-- `searchRecord` (lines 356–375): run k is given `R` = what is left, begins only when
`0 < R` (line 360), and does `w < R + L` (`run_below_of_start` with `0 < R`); then
`R` becomes `R − w` (line 372). -/
def SearchOK (L : Int) : Int → List Int → Prop
  | _, [] => True
  | R, w :: ws => 0 < R ∧ w < R + L ∧ SearchOK L (R - w) ws

/-- The work of all runs is below the budget plus L (line 336). -/
theorem search_below (L : Int) : ∀ (ws : List Int) (B : Int), SearchOK L B ws → ws ≠ [] →
    isum ws < B + L
  | [], _, _, h => absurd rfl h
  | [w], B, hs, _ => by have := hs.2.1; simp only [isum]; omega
  | w :: v :: rest, B, hs, _ => by
    have ih := search_below L (v :: rest) (B - w) hs.2.2 (by simp)
    simp only [isum] at ih ⊢; omega

/-- When the search ends on its budget, not by a stop, what is left is at most 0
(line 360): the work of all runs is at least the budget (line 335). -/
theorem search_at_least (B : Int) (ws : List Int) (hend : B - isum ws ≤ 0) : B ≤ isum ws := by
  omega

end FeasibilityJumpWork

#print axioms FeasibilityJumpWork.step_le_claim
#print axioms FeasibilityJumpWork.step_le_D
#print axioms FeasibilityJumpWork.step_le_any
#print axioms FeasibilityJumpWork.first_cost
#print axioms FeasibilityJumpWork.stays_le
#print axioms FeasibilityJumpWork.jumps_le
#print axioms FeasibilityJumpWork.bump_le
#print axioms FeasibilityJumpWork.candidate_le
#print axioms FeasibilityJumpWork.first_bump_rescale_le
#print axioms FeasibilityJumpWork.step_ge_one
#print axioms FeasibilityJumpWork.dup_counterexample
#print axioms FeasibilityJumpWork.run_below
#print axioms FeasibilityJumpWork.run_start_used
#print axioms FeasibilityJumpWork.run_below_or_start
#print axioms FeasibilityJumpWork.run_below_of_start
#print axioms FeasibilityJumpWork.run_negative_budget
#print axioms FeasibilityJumpWork.run_dup_exceeds
#print axioms FeasibilityJumpWork.search_below
#print axioms FeasibilityJumpWork.search_at_least
