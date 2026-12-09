/-
  CompensatedRowActivity.lean — exact-arithmetic model of the row activity the record's
  measure reads (`CompiledLP.compensatedRowActivity(at:)`, read by `maxViolation(at:)` and by
  the rounding-floor warning; closing review of group STB-04, finding 2).

  Each row is accumulated as two doubles, `high` and `low` (Swift, `CompensatedSum` of
  `FarkasCertificate.swift`, now shared inside ZTronLPCore):

      add(x):        sum = high + x;  low += what the addition rounded away;  high = sum
      add(a, times: b):  product = a·b;  low += what the product rounded away;  add(product)
      value:         high + low

  What rounds and what does not.
  * The rounded sum and product: `fl (a + b)` and `fl (a·b)`, for ANY rounding `fl`.
  * Two-sum (six operations) gives `a + b − fl (a + b)` exactly, and the fused multiply-add
    gives `a·b − fl (a·b)` exactly: Knuth's and the FMA's theorems for doubles, ASSUMED here
    (they hold without overflow, and for products at least 2^-968 in magnitude or with a factor
    0; `DoubleDoubleTests` of STB-04.5 tests both in doubles).  So the model DEFINES the error
    as that exact remainder.
  * The additions into `low`, and the last `high + low`, round in doubles.  NOT modelled:
    `low` is exact here.  What that rounding costs is the assumption the Swift tests measure
    against an exact oracle (`ViolationTests`, Shewchuk's `ExactSum`).

  Everything here is over `Rat`.  Core Lean only (no Mathlib).
  Check with:  lean CompensatedRowActivity.lean

  Map: theorem → what it says.
  * R1 `accumulate_is_exact` — with exact error terms and an exact `low`, `high + low` after
    the terms of a row is the exact activity Σ a_k·b_k, whatever `fl` is.
  * R2 `high_is_the_plain_sum` — `high` alone is the plain loop's value: the rounded products
    summed with a rounding at every step, in the same order.  (The Swift falls back on it where
    `high + low` is not a number, so that a row that overflows is measured as before.)
  * R3 `violation_lipschitz` — the row's excess max(rl − act, act − ru, 0) (`none` = an infinite
    bound) moves by at most what the activity moves: |viol a − viol a'| ≤ |a − a'|.
  * R4 `holding_row_measured_within_error` — a row that holds in exact arithmetic is measured
    at most |computed − exact|.
  * R5 `missed_row_measured_within_error` — a row missed by v is measured at least
    v − |computed − exact|.
  * R6 `plain_sum_can_miss_the_exact_value` — the plain sum is not the exact value in general:
    with a rounding that sends 5/2 to 2 (and leaves every other number as it is), 2 + 1/2 − 2
    sums plainly to 0 and exactly to 1/2.  What the plain sum leaves can exceed any floor a test chooses: the
    reviewer's row in doubles shows 1.0986e-3 against a floor of 9.77e-4 (the Swift tests).
-/

namespace CompensatedRowActivity

/-- `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- Two-sum: the rounded sum and the exact remainder. -/
def twoSum (fl : Rat → Rat) (a b : Rat) : Rat × Rat := (fl (a + b), a + b - fl (a + b))

/-- Two-product: the rounded product and the exact remainder (the fused multiply-add). -/
def twoProduct (fl : Rat → Rat) (a b : Rat) : Rat × Rat := (fl (a * b), a * b - fl (a * b))

/-- The accumulator `(high, low)`. -/
structure Acc where
  high : Rat
  low : Rat

/-- `add(x)`. -/
def add (fl : Rat → Rat) (s : Acc) (x : Rat) : Acc :=
  let t := twoSum fl s.high x
  ⟨t.1, s.low + t.2⟩

/-- `add(a, times: b)`. -/
def addProduct (fl : Rat → Rat) (s : Acc) (a b : Rat) : Acc :=
  let p := twoProduct fl a b
  add fl ⟨s.high, s.low + p.2⟩ p.1

/-- The terms of a row, in order, from a start. -/
def accumulate (fl : Rat → Rat) : Acc → List (Rat × Rat) → Acc
  | s, [] => s
  | s, (a, b) :: rest => accumulate fl (addProduct fl s a b) rest

/-- The exact activity Σ a_k·b_k. -/
def exactSum : List (Rat × Rat) → Rat
  | [] => 0
  | (a, b) :: rest => a * b + exactSum rest

/-- The plain loop: each product rounded, each addition rounded. -/
def plainSum (fl : Rat → Rat) : Rat → List (Rat × Rat) → Rat
  | y, [] => y
  | y, (a, b) :: rest => plainSum fl (fl (y + fl (a * b))) rest

/-- One step keeps `high + low` equal to what it was plus `a·b`. -/
theorem addProduct_value (fl : Rat → Rat) (s : Acc) (a b : Rat) :
    (addProduct fl s a b).high + (addProduct fl s a b).low = s.high + s.low + a * b := by
  simp only [addProduct, add, twoSum, twoProduct]
  grind

/-- R1: the accumulation is exact. -/
theorem accumulate_is_exact (fl : Rat → Rat) :
    ∀ (terms : List (Rat × Rat)) (s : Acc),
      (accumulate fl s terms).high + (accumulate fl s terms).low = s.high + s.low + exactSum terms
  | [], s => by simp only [accumulate, exactSum]; grind
  | (a, b) :: rest, s => by
    simp only [accumulate, exactSum]
    rw [accumulate_is_exact fl rest (addProduct fl s a b), addProduct_value]
    grind

/-- R1 from an empty accumulator: `high + low` is the exact activity. -/
theorem row_value_is_exact (fl : Rat → Rat) (terms : List (Rat × Rat)) :
    (accumulate fl ⟨0, 0⟩ terms).high + (accumulate fl ⟨0, 0⟩ terms).low = exactSum terms := by
  rw [accumulate_is_exact]
  grind

/-- R2: `high` is the plain loop's value. -/
theorem high_is_the_plain_sum (fl : Rat → Rat) :
    ∀ (terms : List (Rat × Rat)) (s : Acc),
      (accumulate fl s terms).high = plainSum fl s.high terms
  | [], s => by simp [accumulate, plainSum]
  | (a, b) :: rest, s => by
    simp only [accumulate, plainSum]
    rw [high_is_the_plain_sum fl rest]
    simp [addProduct, add, twoSum, twoProduct]

/-- The excess of an activity over a row's bounds (`none` = an infinite bound). -/
def rowExcess (rl ru : Option Rat) (act : Rat) : Rat :=
  let below := match rl with
    | none => 0
    | some l => max (l - act) 0
  let above := match ru with
    | none => 0
    | some u => max (act - u) 0
  max below above

theorem rowExcess_nonneg (rl ru : Option Rat) (act : Rat) : 0 ≤ rowExcess rl ru act := by
  unfold rowExcess
  cases rl <;> cases ru <;> simp <;> grind

/-- R3: the excess moves by at most what the activity moves. -/
theorem violation_lipschitz (rl ru : Option Rat) (a a' : Rat) :
    qabs (rowExcess rl ru a - rowExcess rl ru a') ≤ qabs (a - a') := by
  unfold rowExcess qabs
  cases rl <;> cases ru <;> simp <;> grind

/-- R4: a row that holds is measured at most the error of the activity. -/
theorem holding_row_measured_within_error (rl ru : Option Rat) (exact computed : Rat)
    (h : rowExcess rl ru exact = 0) :
    rowExcess rl ru computed ≤ qabs (computed - exact) := by
  have := violation_lipschitz rl ru computed exact
  have := rowExcess_nonneg rl ru computed
  unfold qabs at *
  grind

/-- R5: a row missed by `v` is measured at least `v` less the error of the activity. -/
theorem missed_row_measured_within_error (rl ru : Option Rat) (exact computed v : Rat)
    (h : rowExcess rl ru exact = v) :
    v - qabs (computed - exact) ≤ rowExcess rl ru computed := by
  have := violation_lipschitz rl ru computed exact
  unfold qabs at *
  grind

/-- The rounding of R6: 5/2 goes to 2, every other number stays. -/
def dropHalf (q : Rat) : Rat := if q = 5 / 2 then 2 else q

/-- R6: the plain loop can miss the exact value. -/
theorem plain_sum_can_miss_the_exact_value :
    ∃ (fl : Rat → Rat) (terms : List (Rat × Rat)),
      plainSum fl 0 terms ≠ exactSum terms ∧
      (accumulate fl ⟨0, 0⟩ terms).high + (accumulate fl ⟨0, 0⟩ terms).low = exactSum terms := by
  refine ⟨dropHalf, [(2, 1), (1 / 2, 1), (-2, 1)], ?_, row_value_is_exact _ _⟩
  simp only [plainSum, exactSum, dropHalf]
  grind

end CompensatedRowActivity

#print axioms CompensatedRowActivity.addProduct_value
#print axioms CompensatedRowActivity.accumulate_is_exact
#print axioms CompensatedRowActivity.row_value_is_exact
#print axioms CompensatedRowActivity.high_is_the_plain_sum
#print axioms CompensatedRowActivity.rowExcess_nonneg
#print axioms CompensatedRowActivity.violation_lipschitz
#print axioms CompensatedRowActivity.holding_row_measured_within_error
#print axioms CompensatedRowActivity.missed_row_measured_within_error
#print axioms CompensatedRowActivity.plain_sum_can_miss_the_exact_value
