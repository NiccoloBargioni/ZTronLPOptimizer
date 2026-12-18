/-- D: a cut whose norm is at least 1 (a cover cut: every coefficient ±1, at least one term)
and whose efficacy v / ‖a‖ is at least e ≥ 0 is violated by at least e. -/
theorem D_violation_from_efficacy (v e nrm : Rat) (hn : 1 ≤ nrm) (he : 0 ≤ e) (h : e * nrm ≤ v) :
    e ≤ v := by
  have h1 : e * 1 ≤ e * nrm := Rat.mul_le_mul_of_nonneg_left hn he
  grind

/-- With the defaults: minEfficacy = 1/100000 gives a violation above 1/1000000. -/
theorem D_defaults (v nrm : Rat) (hn : 1 ≤ nrm) (h : (1/100000 : Rat) * nrm ≤ v) :
    (1/1000000 : Rat) < v := by
  have := D_violation_from_efficacy v (1/100000) nrm hn (by grind) h
  grind
