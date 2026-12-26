Model: claude-opus-5-6. File: /private/tmp/claude-501/s/149215044765/scratchpad/mpr03/lean/DoubletonEquations.lean, exit 0, no warnings, no sorry/axiom/native_decide.

REFUTED OR CORRECTED
- D8, read as "x_j is non-integer for EVERY integer |x_k| >= 1/(2|q-q^|)": false (`D8_not_for_every`: q = 1+1e-10, x_k = 1e10 gives an integer). True: if q is not an integer, of any two neighbouring integers x_k at least one gives a non-integer x_j (`D8_two_neighbours`), so a box with two integers is already wide enough; every integer x_k works iff p AND q are integers (`D8_iff`).
- D9 (f), "the point gained": false. An inequality treated as an equation gains nothing (`D9f_gained_refuted`); it LOSES points and the optimum (`D9f_point_lost`: min x+y, x+y <= 1, true value 0, on the equation 1).
CHECKED AND RIGHT
- D4, the design's "ends swapped when a_k/a_j > 0" is right as worded: q > 0, upper bound of x_j gives the LOWER end of x_k; q < 0, lower gives lower, upper gives upper.
- Your opposite-signs numbers are right (`x - 2y = -2`: y in [1,2], lower end from x >= 0, upper from x <= 2). But row MPR-03.4's "opposite signs swap the ends" is true only relative to its own first example: with opposite signs the ends are NOT swapped (lower gives lower). Word the test that way.

WHAT THE CODE MUST DECIDE (D8)
- A ratio integral only to 1e-9 is not safe by itself. With |x_k| <= M and d = |q-q^|M + |p-p^| < 1/2, X = p^ - q^ x_k is the only integer closer than 1/2 to x_j, |x_j - X| <= d, and row i is missed by at most |a_j|d (`D8_rounding`). The bound is attained (`D8_attained`: q = 1+1e-10, M = 1e9, miss 0.1; the exact row has only the integer point (0,0) there, the reduced problem accepts every x_k). So the test to make is |a_j|d <= row tolerance (and d < 1/2) over the box of x_k; with an infinite box only an exact ratio passes. X stays inside integer bounds of x_j (`D8_box_kept`); its effect on the OTHER rows (|a_rj|d by the same argument) is not stated as a theorem.

THEOREMS (names prefixed `DoubletonEquations.`)
- D1 `D1_row_iff`, `D1_row_iff_pq`: a_j != 0: row iff x_j = (b - a_k x_k)/a_j = p - q x_k.
- D2 `D2_activity`, `D2_lower`, `D2_upper` (each side alone), `D2_fill` (new coefficient -a_rj q, not 0), `D2_cancel` (coefficient 0: lo - a_rj p <= rest <= hi - a_rj p), `D2_within` (optional bounds).
- D3 `D3_objective`.
- D4 `D4_pos_lower/_upper`, `D4_neg_lower/_upper` (per end), `D4_pos`, `D4_neg`, `D4_transfer` (infinite bounds), `D4_example_same_signs`, `D4_example_opposite_signs`.
- D5, for ANY m other rows, ANY n other columns, optional bounds, integer marks, constant: `D5a_drop`, `D5b_expand`, `D5_value`, `D5_activity` (reduced activity + a_rj p), `D5_rounded` (inward rounding for integer x_k changes no feasible point), `D5c_infeasible`, `D5c_values` (same attained values, hence same unboundedness), `D5c_optimal_expands`, `D5c_optimal_drops` (minimisation); `D5_example`: 2 rows + row i, usable for MPR-03.5: x_j+2x_k=4, x_j+x_k+x_l<=10, x_k-x_l>=-3, min 3x_j+x_k+2x_l+5, x_j in [0,2], x_k in [0,5] -> -x_k+x_l<=6, second row unchanged, cost -5x_k+2x_l+17, x_k in [1,2].
- D6 (a) continuous x_j: nothing beyond D5 (the hypothesis `Applies` asks nothing of integrality then). (b) `D6b_integral`, inside `D5b_expand`. (c) `D6c_no_integer_point`: q integer, p not: row i has NO integer point, so the rule's `nil` leaves an infeasible row to others. (d) `D6d_roles`; extra: `D6d_neither_role`, 2x_j+3x_k=5 has the point (1,1) with neither ratio integral: `nil` must not be read as infeasible there. (e) `D6e_integer_removed`: x_j+x_k=1, integer x_j removed: x_k = 1/2 gained although q = p = 1.
- D7 `D7_round`, `D7_crossed`, `D7_within`. Not in IntegerRows.lean as such (nearest: `R2_lower`, `R2_upper`, `R4_infeasible`, for multiples of g); proved from core `Rat.ceil_le_iff`, `Rat.le_floor_iff`.
- D8 also `D8_example` (off by exactly 1/2 at 5e9), `D8_distance`, `D8_nearest_unique`.
- D9 (a) `D9a_zero_pivot`; (b) `D9b_own_row` (0 = 0); (c) `D9c_three_columns`; (e) `D9e_inward_loses`, `D9e_outward` (x_j leaves its bound by at most |q|e), `D9e_attained`, `D9e_rounding_loses_an_integer`: a lower end 1 computed 1e-12 too high rounds to 2 and the feasible y = 1 is lost, so an integer x_k needs a tolerance before ceil/floor.

NOT PROVED: D9 (d), the 1e8 ratio limit (a judgement about doubles, not a theorem); anything about doubles; the duals and basis (MPR-04).

COMPILE: 53 `#print axioms` lines, each only [propext, Classical.choice, Quot.sound]; last 12 lines of compile.txt = `D8_box_kept`, `D8_attained`, `D9a_zero_pivot`, `D9b_own_row`, `D9c_three_columns`, `D9e_inward_loses`, `D9e_outward`, `D9e_attained`, `D9e_rounding_loses_an_integer`, `D9f_gained_refuted`, `D9f_point_lost` (that axiom list on each), then `exit 0`.
931 lines, 78 theorems. Clock: 12:26 to 12:31, about 5 minutes.
