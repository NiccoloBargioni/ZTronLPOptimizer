# Amendment after the review of PRP-01.6: the propagator answers to the incumbent rule (§9.5).
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §8.2 --------------------------------------------------------------------------------------
rep("""  **A crossing by rounding is a fixed column.** A bound of a continuous column that passes
  the column's other bound by no more than τ·max(1, |other|), or by no more than τ in the
  row's units (|a|·crossing ≤ τ: the row then holds within τ at the fixed column, which is
  what `propagate` tests), is set to the other bound, never past the bound it replaces, and
  is no change when it was there already. An integer column's working bounds are integers
  from the start (the initializer rounds them inward by rule 6 of §5.3), and a rounded bound
  crosses by a whole unit; when it does, the bound is judged as it was before rounding, by
  the same two measures, and within them the column is fixed at its other bound: in
  `0.01·x ≤ 0.029999985` with x an integer in [3, 10] the bound 2.9999985 rounds to 2, and
  x = 3 misses the row by 1.5e-8, which the row's own test allows.
""", """  **What the propagator promises.** It never excludes a point that the incumbent rule
  admits (§9.5): every integer column integral, every continuous column within
  τ + r·|bound| of its bounds, every row within τ·u_i + r·Σ_j |a_ij·x_j| of its sides, with
  u_i = min(1, the row's largest |a_ij|) and r = 1e4 units in the last place
  (`LinearPropagator.roundoff`). A bound it sets holds at every such point, and
  `.infeasible` says there is none. So every implied bound and every test carries the
  **allowance** of its row: over the entries the activity in question sums, with b_j the
  bound it uses for column j,
  E = (1 + 3r)·τ·(u_i + Σ |a_ij| over the continuous columns) + 3r·Σ |a_ij·b_j|,
  summed upward: the row's own tolerance, what the continuous columns may be outside their
  bounds, and the rounding the rule allows on the row and on the columns. An implied upper
  bound of column k with a_ik > 0 is (ru + E − L′)/a_ik, L′ and E taken without k, the
  numerator widened by 2r of its magnitude for k's own term, everything rounded outward;
  the other three cases are its mirrors. Nothing is clamped and nothing is fixed for a
  crossing: a bound that passes the column's other bound is set as it is, and `propagate`
  judges the column. An integer column's working bounds are integers from the start (the
  initializer rounds them inward by rule 6 of §5.3).
  (The first rule set had exact implied bounds, an absolute τ in the row test, and two
  clamps for crossings by rounding, one in the column's units and one in the row's. Its
  verdict depended on the order of the rows: with `1e-3·x ≤ 3e-3 − 5e-8` and `x ≥ 3` it was
  `.infeasible` with the first row first and `.consistent` with the second first. It was
  `.infeasible` on `0.50000015 ≤ x ≤ 0.5`, where x = 0.500000075 is admitted, and on a
  column given as [0.3 + 5e-8, 0.3] with the row `1000·x ≤ 300`, where x = 0.3 is.)
""")
rep("""- `propagate(workLimit:) -> .consistent | .infeasible(row:) | .limit`: processes the queue;
  a row whose sides contradict each other (`rl − ru > τ`, or a side infinite the wrong way),
  a row with `minActivity > ru + τ` or `maxActivity < rl − τ`, or a column whose bounds
  cross, is infeasibility. A row's own sides are judged first, before any bound moves: a
  row with `rl > ru` passes the activity test while its columns have room, and its two
  sides then drive one column from both ends until the rule above fixes it at a point that
  misses the row by the whole contradiction (`1e7 + 0.5 ≤ x ≤ 1e7 + 0.4` ended
  `.consistent` with x fixed and the row missed by 0.1). A row taken from the queue is
  tested before it is tightened, so a crossing that `tighten` sets to a fixed column never
  hides a row that fails by more than τ. Work is counted in nonzeros visited: the row's""",
"""- `propagate(workLimit:) -> .consistent | .infeasible(row:) | .limit`: processes the queue.
  Infeasibility is: a row whose minimum activity, rounded outward, is above ru + E, or whose
  maximum is below rl − E (E over all its entries; an infinite activity decides nothing);
  a row whose sides contradict each other (a side infinite the wrong way, or
  `rl − ru > 2·τ·u_i + 2r·(|rl| + |ru|)`: a point that meets both sides only through
  cancelling terms far larger than the sides is not protected); a column that is crossed:
  `lower − upper > (τ + r·|lower|) + (τ + r·|upper|)` for a continuous column, `lower > upper`
  for an integer one. A continuous column crossed by less is no finding and is used as it
  stands: the incumbent rule admits a value that far outside each bound. A row's own sides
  are judged first, before any bound moves: a row with `rl > ru` passes the activity test
  while its columns have room. A row taken from the queue is tested before it is
  tightened. Work is counted in nonzeros visited: the row's""")
rep("""- `setBounds(column:lower:upper:)` and `fix(column:value:)` queue the column's rows.
""", """- `setBounds(column:lower:upper:)` and `fix(column:value:)` intersect with the working
  bounds and queue the column's rows; bounds given to an integer column are rounded inward,
  and a continuous column whose bounds pass each other is left as given, for `propagate`
  to judge.
""")

# ---- PRP-01.4 ----------------------------------------------------------------------------------
rep("A bound of a continuous column that passes the column's other bound (as it stands at that moment: the lower side of an entry is offered first, then the upper) by no more than τ·max(1, abs(other)), or by no more than τ in the row's units (abs(a) × crossing ≤ τ), is set to the other bound, never past the bound it replaces, and is no change when it was there already: a row that holds with equality at fixed columns implies bounds that cross by rounding (`x + y = 0.3` with x fixed at 0.1 and y at 0.2 implies x ≤ 0.09999999999999998), and that is a fixed column, not an empty one. One helper does this from the exact other bound (not from `old ± range`, which is rounded); PRP-01.6 uses it too. A crossing beyond that is set as it is, for `propagate` to report. The rounded bound of an integer column that crosses the other bound is judged the same way, from its value before rounding (the other bound of an integer column is an integer): within the two measures the column is fixed at the other bound, beyond them the rounded bound is set.",
    "Every implied bound carries the allowance of its row (§8.2): for a = a_ik > 0 the upper bound is (ru + E − L′)/a, with L′ the minimum activity without the entry, rounded outward, and E = (1 + 3r)·τ·(u_i + Σ abs(a_ij) over the row's other continuous columns) + 3r·Σ abs(a_ij·b_j) over its other columns (b_j the bound the minimum uses, u_i = min(1, the row's largest abs(a_ij)), r = `LinearPropagator.roundoff` = 1e4 × ulp(1), the incumbent rule's of §9.5); the numerator N is widened by 2r·abs(N) before the division; every operation rounds outward; the lower bound and a < 0 are the mirrors, with the maximum activity. `rowAllowance(row:atMinimum:without:)` gives E in one pass over the row (`without: nil` for all entries, PRP-01.5). Nothing is clamped and no column is fixed for a crossing: a bound that passes the column's other bound is set as it is, for `propagate` to judge (a row that holds with equality at fixed columns no longer implies a crossing: `x + y = 0.3` with x fixed at 0.1 and y at 0.2 implies x ≤ 0.1000002).")
rep("`aBoundThatCrossesByRoundingFixesTheColumn`: on `x + y = 0.3` with x fixed at 0.1 and y at 0.2 nothing changes and nothing is queued; a continuous column in [0, 1] with an implied upper bound of −1e-12 is fixed at 0; with −1e-3 it is crossed; on `1e-5·x + y = 1000000.3000030001` with x fixed at 0.3 and y at 1000000.3 nothing changes (in exact arithmetic x crosses by 2.3e-6; in doubles the sums are not exact and the outward residual leaves no crossing), and on `2⁻¹⁷·x + y = 1000000.3000022889` with the same fixed columns, where the sums are exact and the implied x ≥ 0.3000030517578125 crosses by 3.1e-6 in x's units and 2.3e-11 in the row's, nothing changes either (the case that needs the row's units); `x + x ≤ 6` leaves the row queued once;",
    "`anImpliedBoundCarriesTheAllowanceOfItsRow`: on `x + y = 0.3` with x fixed at 0.1 and y at 0.2 nothing changes and nothing is queued; on the row `x ≤ −1e-12` with x continuous in [0, 1] the upper bound becomes 1e-7 − 1e-12 to 1e-15 (the row's τ: not crossed, not fixed), and on `x ≤ −1e-3` it becomes −1e-3 + 1e-7 to 1e-12; on `1e-5·x + y = 1000000.3000030001` and on `2⁻¹⁷·x + y = 1000000.3000022889` with x fixed at 0.3 and y at 1000000.3 nothing changes; `x + x ≤ 6` leaves the row queued once;")
rep("a column already crossed is left as it is (the clamp never passes the old bound): continuous in [2³⁰, 2³⁰ − 256] with `2⁻⁴⁰·x ≤ 2⁻⁴⁰·(2³⁰ − 512)`, its mirror in [2³⁰ + 256, 2³⁰] with `2⁻⁴⁰·x ≥ 2⁻⁴⁰·(2³⁰ + 768)`, and an integer in [5, 3] with `2⁻⁴⁰·x ≤ 2⁻³⁹` (bounds of a continuous column that pass each other by 1 at 1e9 are within τ·max(1, abs(lower)) = 100 and are a fixed column since PRP-01.6, so that case can no longer start crossed); an integer x fixed at 2e7 with `x ≤ 2e7 − 1` stays [2e7, 2e7] in `tighten` (before rounding the bound passes by 1, within τ·2e7 = 2) and `propagate` reports the row, which it tests first; x fixed at 100 with `x ≤ 99` gives [100, 99]; `0.01·x ≤ 0.029999985` with x an integer in [3, 10] fixes x at 3, as it does a continuous x (the bound 2.9999985 rounds to 2; before rounding it crosses by 1.5e-8 in the row's units), and `0.01·x ≤ 0.025` leaves the bounds [3, 2];",
    "on a column that is crossed already (an integer in [5, 3] with `x ≤ 2`, a continuous one in [2³⁰ + 256, 2³⁰] with `x ≤ 2³⁰ − 512`) a bound that is tighter is set and none is loosened; an integer x fixed at 2e7 with `x ≤ 2e7 − 1` gives [2e7, 2e7 − 1], and x fixed at 100 with `x ≤ 99` gives [100, 99]; `0.01·x ≤ 0.029999985` with x an integer in [3, 10] gives [3, 2] (x = 3 misses the row by 1.5e-8 and the row's allowance is τ × 0.01 = 1e-9: the incumbent rule does not admit it either), `0.01·x ≤ 0.0299999995` gives [3, 3], and `0.01·x ≤ 0.025` gives [3, 2]; an integer x in [3, 10] with the row `x ≤ 2.9999999` stays at 3 (with its allowance the bound is 3 to within rounding and rounds to 3);")
rep("`aRefusedSideIsOfferedAgainAfterTheOtherMoves`: one call on `0.05 ≤ x ≤ 1` with x continuous in [0, 100] gives [0.05, 1],",
    "`aRefusedSideIsOfferedAgainAfterTheOtherMoves`: one call on `0.05 ≤ x ≤ 1` with x continuous in [0, 100] gives [0.05 − 1e-7, 1 + 1e-7] to 1e-11,")

# ---- PRP-01.5 ----------------------------------------------------------------------------------
rep("FIFO over the queue, each row tested before it is tightened (a crossing that `tighten` sets to a fixed column must not hide a row that fails by more than τ); infeasible when min activity > ru + τ, max activity < rl − τ, a row's sides contradict each other (`rl − ru > τ`, `ru == −∞` or `rl == +∞`: the activity tests cannot see the first while the columns have room, nor the others when the activity is infinite too; asked of every row once, in the initializer, and reported before the queue and before any bound moves; sides that differ by τ or less are left to the rule that fixes a column), or bounds cross (a column with `lower == +∞` or `upper == −∞` counts as crossed);",
    "FIFO over the queue, each row tested before it is tightened; infeasible (§8.2) when the minimum activity, rounded outward, is above ru + E or the maximum below rl − E (E = `rowAllowance` over all the row's entries; an activity that is infinite decides nothing), when a row's sides contradict each other (`ru == −∞`, `rl == +∞`, or `rl − ru > 2·τ·u_i + 2r·(abs(rl) + abs(ru))`: the activity tests cannot see the last while the columns have room, nor the others when the activity is infinite too; asked of every row once, in the initializer, and reported before the queue and before any bound moves), or when a column is crossed: `lower − upper > (τ + r·abs(lower)) + (τ + r·abs(upper))` for a continuous column, `lower > upper` for an integer one, `lower == +∞` or `upper == −∞` for either; a continuous column crossed by less is no finding and is used as it stands;")
rep("`0.50000005 ≤ x ≤ 0.5` with x in [0, 1] (the sides differ by less than τ) is `.consistent` with x fixed at one of the two sides;",
    "`0.50000005 ≤ x ≤ 0.5` and `0.50000015 ≤ x ≤ 0.5` with x in [0, 1] (the sides differ by less than 2τ: x = 0.500000075 is admitted in the second) are `.consistent`, with x in [0.49999995, 0.5000001] and in [0.50000005, 0.5000001] to 1e-11, and `0.5000003 ≤ x ≤ 0.5` is `.infeasible(row: 0)`; `theVerdictDoesNotDependOnTheOrderOfTheRows`: `1e-3·x ≤ 3e-3 − 5e-8` and `x ≥ 3` (a row) with x continuous in [0, 10], and `0.01·x ≤ 0.029999985` and `x ≥ 3` with x an integer in [0, 10], are `.infeasible` in both orders of the two rows; `1000·x ≤ 300` with x continuous given as [0.3 + 5e-8, 0.3] is `.consistent`;")

# ---- PRP-01.6 ----------------------------------------------------------------------------------
rep("intersect with the working bounds (the bounds given to an integer column are rounded inward first, as in the initializer; a continuous bound that passes the other by no more than τ·max(1, abs(other)) is set to it by the helper of PRP-01.4: there is no row here, so only the column's units are tested; the initializer does the same with the problem's own bounds of a continuous column, setting the upper bound to the lower, so that the two ways of giving bounds agree), update the activities,",
    "intersect with the working bounds (the bounds given to an integer column are rounded inward first, as in the initializer; nothing is clamped: a continuous column whose bounds pass each other is left as given, by the initializer too, and `propagate` judges it by the rule of PRP-01.5), update the activities,")
rep("`boundsThatCrossByRoundingAreAFixedColumn`: a continuous column given as [0.30000000000000004, 0.3] is fixed at 0.30000000000000004 by the initializer and `propagate` is `.consistent`, and the same bounds through `setBounds` on a column in [0, 1] give the same; [0.4, 0.3] is left crossed either way and `propagate` is `.infeasible`.",
    "`boundsWithinTheAllowanceAreNotACrossing`: a continuous column given as [0.30000000000000004, 0.3], or as [0.3 + 5e-8, 0.3] with the row `1000·x ≤ 300`, keeps its bounds as given and `propagate` is `.consistent`, by the initializer and through `setBounds` on a column in [0, 1] in either order of the two sides; [0.4, 0.3] is left crossed either way and `propagate` is `.infeasible`.")

# ---- PRP-01.8 ----------------------------------------------------------------------------------
rep("two runs give equal bounds. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |",
    "two runs give equal bounds; `noAdmittedPointIsExcluded`: on 200 small mixed models (debug 40; at most 4 columns, integer and continuous, the sides and the bounds moved by up to 2τ off a grid of step 0.25), every grid point that the incumbent rule admits (the rule of §9.5 written again in the test: it lives in another module) lies within the propagated bounds, a continuous coordinate within τ + r·abs(bound), and the result is not `.infeasible` when such a point exists, in the given order of the rows and in the reverse. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |")

io.open(P, "w", encoding="utf-8").write(src)
line = {"step": "PRP-01.6", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Review of PRP-01.6 with the fix pass of PRP-01.5 (Opus 5.5 · high): 8 findings. 1 (high): the verdict depends on the order of the rows (1e-3·x ≤ 3e-3 − 5e-8 and x ≥ 3: infeasible with the first row first, consistent with the second first). 2 (high): rows whose sides differ by τ to 2τ are reported infeasible (0.50000015 ≤ x ≤ 0.5, where x = 0.500000075 misses each side by less than τ). 3: the tolerances of the verdict disagree with the rest of the package. 4: which bound a clamp keeps decides the verdict (a column given as [0.3 + 5e-8, 0.3] with 1000·x ≤ 300). 5: three surviving mutants. 6 to 8: low. Decision: the propagator answers to the incumbent rule of §9.5 (IncumbentRule.admits: rows within τ·min(1, largest coefficient) plus 1e4 ulp of the terms, continuous columns within τ plus 1e4 ulp of the bound, integers exact). §8.2 and rows PRP-01.4, 01.5, 01.6 and 01.8 are amended: every implied bound and every row test carries the allowance of its row, nothing is clamped, a continuous column crossed within the two allowances of its bounds is no finding, sides contradict beyond 2τ·u plus rounding, and PRP-01.8 gains noAdmittedPointIsExcluded. Under that rule the reviewer's first instance is infeasible in both orders (x = 3 is not admitted: it misses a row of unit 1e-3 by 5e-8), and the instances of findings 2 and 4 are consistent. Reviewer's answers to the author's three questions: the deciding cases of PRP-01.4 decide; no instance in 1,000,000 where the integer clamp hides an infeasibility; no call sequence with a wrong answer. Lint exit 0."}
with io.open("/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl", "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
