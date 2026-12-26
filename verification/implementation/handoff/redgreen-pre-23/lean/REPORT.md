IntegerRows.lean (PRE-23, rule M3): compiles clean, exit 0, no sorry/axiom/native_decide/import.
Every axiom list is within {propext, Classical.choice, Quot.sound}.

REFUTED: nothing in R1 to R6 is false as worded. R7 has the counterexamples the brief asked for (below).
Changes to how claims are stated: R1 needs no g > 0. In R5(b), "the new bound is g·k" gets the
hypothesis 0 ≤ t < 1, which holds for t = 10⁻⁹. With t ≥ 1 the floor can pass k.
Floors and ceilings are the core Rat.floor and Rat.ceil. The gcd of a list is a fold of Int.gcd.

Headline theorems (namespace IntegerRows):
- R1_multiple: a_j = g·k_j ⇒ act = g·Σ k_j x_j at every integer point.
- gcdList_dvd, dvd_gcdList: gcd of a list divides every entry; every common divisor divides it.
- R1_gcd: s > 0, s·a_j = c_j ∈ Int ⇒ act = (gcd(c)/s)·K for an integer K.
- R6_scale: s > 0, s·a_j = c_j, G ∣ c_j ⇒ a_j = (G/s)·(c_j / G).
- R2_upper / R2_lower: g > 0: g·n ≤ ru ↔ g·n ≤ g⌊ru/g⌋; rl ≤ g·n ↔ g⌈rl/g⌉ ≤ g·n.
- R2_inside: g⌊ru/g⌋ ≤ ru and rl ≤ g⌈rl/g⌉.  R2_row: the given row and the rounded row hold at
  exactly the same integer points.
- R3_multiple_divisor: k_j = d·m_j ⇒ a_j = (g·d)·m_j. R3_tighter_upper / R3_tighter_lower: an integer
  d ≥ 1 gives g·d⌊ru/(gd)⌋ ≤ g⌊ru/g⌋ and the mirror for the lower side.
- R3_gcd_tightest: rounding with gcd/s is at least as tight as with D/s, for any common divisor D > 0.
- R3_attained_examples: 2x+4y ≤ 7 → 6, reached at (1,1); 0.5x+1.5y ≤ 7.3 → 7, reached at (2,4).
- R4_infeasible: g⌊ru/g⌋ < g⌈rl/g⌉ ⇒ no g·n lies in [rl, ru].  R4_infeasible_tolerance: the same
  from ⌊ru/g+t⌋ < ⌈rl/g−t⌉ for any t ≥ 0.  R4_example: 2x+4y = 7 gives ⌈3.5⌉=4 > 3=⌊3.5⌋, no
  integer (x, y).
- R5a_monotone: ⌊r⌋ ≤ ⌊r+t⌋ and ⌈r−t⌉ ≤ ⌈r⌉ for t ≥ 0. R5a_keeps: the code's bounds lose no multiple of g.
- R5b_outward_bound: g⌊ru/g+t⌋ ≤ ru + g·t, and the mirror. R5b_near_integer: k−t ≤ ru/g < k,
  0 ≤ t < 1 ⇒ the bound is g·k > ru.
- R5b_example: g=10⁶, ru=2999999.9995, t=10⁻⁹ → 3000000, outward by 5·10⁻⁴ ≤ g·t. The exact rounding
  gives 2000000. x=3 breaks 10⁶x ≤ ru but passes the code's bound. The min gives back ru.
- R5b_min_keeps: with min/max (tightUpper/tightLower) the row is never loosened and no multiple
  of g is lost.  R5c_exact_quotient: (3/10)/(1/10) = 3, floor 3, over Rat.
- R6_examples: gcd[2,4]=2 (7→6); s=10 gives 5,15, gcd 5, g=1/2; gcd[2,3]=1.  R6_third: p·(1/3) is
  not an integer for any of the seven powers p = 1 … 10⁶.
- R7a_near_integral_coefficient (counterexample): 2x+(4+10⁻¹⁰)y ≤ 7 passes an "integral to 10⁻⁹"
  test and rounds to 6. x = 3−2·10⁹, y = 10⁹ gives 6.1, which satisfies the row and breaks ≤ 6.
- R7a_near_multiple: |a_j − g·k_j| ≤ ε and |x_j| ≤ X ⇒ |act − g·Σk_j x_j| ≤ n·ε·X.
- R7b_continuous_column: 2x+4y+z ≤ 7 with z continuous: (1,1,1) is cut off by ≤ 6.
- R7c_shift: g·n + c ≤ ru ↔ g·n + c ≤ g⌊(ru−c)/g⌋ + c, so R2 applies to the shifted bound.
  R7c_example: w=0.5, 7.5 → shifted 7 → 6 → 6.5. Rounding 7.5 itself to 6 cuts off (1,1,0.5).
- R7d_zero_and_negative: gcd[0,0] = 0. With g = 0 (r/0 = 0 in Rat), the infeasible zero row
  5 ≤ 0 ≤ 7 becomes 0 ≤ 0 ≤ 0. With g = −2 the bound 7 becomes 8, which is looser. Guard g > 0.

NOT PROVED: Bézout attainment in general. The core library has no extended gcd, so only the
two examples are proved. Nothing is proved about doubles: R5(c) is the exact-arithmetic half only.

Last 12 lines of compile.txt:
'IntegerRows.R5b_min_keeps' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R5c_exact_quotient' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R6_scale' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R6_examples' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R6_third' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R7a_near_integral_coefficient' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R7a_near_multiple' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R7b_continuous_column' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R7c_shift' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R7c_example' depends on axioms: [propext, Classical.choice, Quot.sound]
'IntegerRows.R7d_zero_and_negative' depends on axioms: [propext, Classical.choice, Quot.sound]
exit 0
Lines: 578 (32 #print axioms; gcdList_dvd uses only propext, Quot.sound).  Clock: 08:25 to 08:31, about 6 minutes.
