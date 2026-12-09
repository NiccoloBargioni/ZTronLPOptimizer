# Amendment after the check of the PRP-01 fix-pass rule (DECISIONS-PRP-01-fix-pass.md, D-A ... D-K).
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §8.2, tighten bullet: the requeue reads the implied value with its allowance (D-I) ---------
rep("""  then moves (the threshold depends on the range), and the row is queued again when an
  integer bound was taken strictly inside its unrounded implied value (the rounding moved
  the activities the row's other columns are measured against).
""", """  then moves (the threshold depends on the range), and the row is queued again when an
  integer bound was taken strictly inside its unrounded implied value (the rounding moved
  the activities the row's other columns are measured against). That value carries the
  allowance (below), so most integer bounds taken lie strictly inside it and queue the row
  once more, often for a second `tighten` that finds nothing; a bound rounded outward, to
  the integer it is within the tolerance of, does not. Comparing with the value without
  the allowance would keep the old queues, but can miss a fixed point when E is large.
""")

# ---- §8.2, what the propagator promises (D-K, D-A, D-C, D-D, D-B, D-E, D-H, D-F) ----------------
rep("""  **What the propagator promises.** It never excludes a point that the incumbent rule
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
""", """  **What the propagator promises.** It never excludes a point that the incumbent rule
  admits (§9.5), the rule as `IncumbentRule.admits` computes it in doubles: every column
  within τ + r·|bound| of its bounds, every integer column integral, every row within
  τ·u_i + r·Σ_j |a_ij·x_j| of its sides, a row's sums added term by term in column order.
  Here r = 1e4 units in the last place (`LinearPropagator.roundoff`), and u_i = min(1, the
  largest |a_ij| over the row's stored entries) when that is above 0, else 1. A bound it
  sets holds at every such point, and `.infeasible` says there is none. So every implied
  bound and every test carries the **allowance** of its row: over the stored entries the
  activity in question sums (a column held twice is two entries), with b_j the bound it
  uses for the entry's column, n_i the number of the row's stored entries and
  γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up,
  E = (1 + 3r + γ_i)·τ·(u_i + Σ |a_ij| over the entries of continuous columns) +
  (3r + γ_i)·Σ |a_ij·b_j|,
  summed upward, infinite when a b_j is: the row's own tolerance, what the continuous
  columns may be outside their bounds, the rounding the rule allows on the row and on the
  columns, and the rounding of the rule's own sums (γ_i, below r up to about 2·10⁴
  entries). An implied upper bound of column k with a_ik > 0 is (ru + E′ − L′)/a_ik, L′ and
  E′ taken without that one entry (a second entry of k stays in both, at the bound the
  activity uses; γ_i still counts all n_i entries), the numerator N widened by
  (2r + γ_i)·|N| for k's own term, everything rounded outward; the other three cases are
  its mirrors. Nothing is clamped and nothing is fixed for a crossing: a bound that passes
  the column's other bound is set as it is, and `propagate` judges the column.
  The initializer reads a finite bound of an integer column as the rule reads it: lower
  ceil(min(l − (τ + r·|l|), l − t)), upper floor(max(u + (τ + r·|u|), u + t)), each
  evaluated in doubles as written (the first in the order of the rule's own column test),
  with t = `Tolerances.integrality` when it is finite and 0 ≤ t < 0.5, the second term left
  out otherwise. A result of 0 is +0; a result that is not finite keeps the bound as given.
  With t ≥ 1e-6 and |b| below 4·10⁵ this is rule 6 of §5.3; from about 4.05·10⁵ the rule's
  τ + r·|b| is the wider, and from 4.5·10¹¹ it passes a whole unit, even for an integral
  bound. The working bounds the initializer gives an integer column are integers.
  Outside the promise: a point that meets a row's two sides only through terms larger
  than the sides (the sides test of `propagate` protects a point only while
  Σ_j |a_ij·x_j| ≤ |rl| + |ru|); a point at which a row's Σ_j |a_ij·x_j| overflows (its slack
  is infinite, and the rule admits it); a column whose lower bound is +∞ or upper bound −∞
  (it has no value, `CompiledLP.boundsCross`; the rule computes ∞ − ∞ there and admits
  every value).
""")

# ---- §8.2, propagate bullet: stored entries (D-C), sides threshold (D-F), crossing test (D-G) ---
rep("""  maximum is below rl − E (E over all its entries; an infinite activity decides nothing);
  a row whose sides contradict each other (a side infinite the wrong way, or
  `rl − ru > 2·τ·u_i + 2r·(|rl| + |ru|)`: a point that meets both sides only through
  cancelling terms far larger than the sides is not protected); a column that is crossed:
  `lower − upper > (τ + r·|lower|) + (τ + r·|upper|)` for a continuous column, `lower > upper`
  for an integer one. A continuous column crossed by less is no finding and is used as it
  stands: the incumbent rule admits a value that far outside each bound. A row's own sides
  are judged first, before any bound moves: a row with `rl > ru` passes the activity test
  while its columns have room. A row taken from the queue is tested before it is
  tightened.""",
"""  maximum is below rl − E (E over all its stored entries; an infinite activity decides
  nothing); a row whose sides contradict each other (a side infinite the wrong way, or
  `rl − ru > 2·τ·u_i + 2r·(|rl| + |ru|) + 2·ulp(max(|rl|, |ru|))`, the last term for the
  rounding of the rule's own `rl − slack` and `ru + slack`; a point is protected from this
  test only while Σ_j |a_ij·x_j| ≤ |rl| + |ru|); a column that is crossed: for a continuous
  column `lower − (τ + r·|lower|) > upper + (τ + r·|upper|)`, evaluated in doubles in that
  order (the rule's two bound tests), for an integer one `lower > upper`, for either
  `lower == +∞` or `upper == −∞`. A continuous column crossed by less is no finding and is
  used as it stands: the incumbent rule admits a value that far outside each bound. A row's
  own sides are judged first, before any bound moves: a row with `rl > ru` passes the
  activity test while its columns have room. A row taken from the queue is tested before it
  is tightened.""")

# ---- §8.2, setBounds bullet: the caller's bounds are a region (D-B) ----------------------------
rep("""- `setBounds(column:lower:upper:)` and `fix(column:value:)` intersect with the working
  bounds and queue the column's rows; bounds given to an integer column are rounded inward,
  and a continuous column whose bounds pass each other is left as given, for `propagate`
  to judge.
""", """- `setBounds(column:lower:upper:)` and `fix(column:value:)` intersect with the working
  bounds and queue the column's rows. The caller's bounds are a region, not data the rule
  measures: the promise covers the admitted points inside it. Bounds given to an integer
  column are rounded inward with `Tolerances.integrality` (rule 6 of §5.3), and kept as
  given when that tolerance is negative, not finite, or 0.5 or more; a continuous column
  whose bounds pass each other is left as given, for `propagate` to judge.
""")

# ---- PRP-01.1: the initializer reads integer bounds as the rule does (D-B) ---------------------
rep("(copies of `xl`/`xu`, except that the bounds of an integer column are rounded inward by rule 6 of §5.3 with `Tolerances.integrality`, the rounding `accepted` uses: a bound within the tolerance of an integer is that integer; an integer column whose rounded bounds cross is left crossed for `propagate` to report)",
    "(copies of `xl`/`xu`, except that a finite bound of an integer column is read as the incumbent rule reads it (§8.2): lower ceil(min(l − (τ + r·abs(l)), l − t)), upper floor(max(u + (τ + r·abs(u)), u + t)), each evaluated in doubles as written, the first in the order of the rule's own column test, t = `Tolerances.integrality` when it is finite and 0 ≤ t < 0.5, the second term left out otherwise; a result of 0 is +0, one that is not finite keeps the bound as given; with t ≥ 1e-6 and abs(b) below 4·10⁵ this is rule 6 of §5.3, the rounding `accepted` uses; an integer column whose rounded bounds cross is left crossed for `propagate` to report)")
rep("one in [3.2, 3.8] starts crossed at [4, 3],",
    "one in [3.2, 3.8] starts crossed at [4, 3], one in [0, 1e6 − 2e-6] starts at [0, 1000000] (the rule's τ + r·1e6 = 2.32e-6 is above the integrality tolerance), with an integrality tolerance of 1.5 one in [0.2, 3.2] starts at [1, 3] (that tolerance is left out),")

# ---- PRP-01.3: an integrality tolerance of 0.5 or more takes no integer bound (D-B) ------------
rep("An integrality tolerance that is negative or not finite takes no integer bound.",
    "An integrality tolerance that is negative, not finite, or 0.5 or more takes no integer bound (from 0.5 on, the rounding can loosen a bound).")
rep("an upper bound of 5000000 is taken (it fixes).",
    "an upper bound of 5000000 is taken (it fixes); with an integrality tolerance of 0.5, and of 1.5, an integer upper bound of 2.4 on [0, 10] is not taken.")

# ---- PRP-01.4: E with γ_i over stored entries, u_i, the widening, the requeue (D-A, D-C, D-D, D-I)
rep("Every implied bound carries the allowance of its row (§8.2): for a = a_ik > 0 the upper bound is (ru + E − L′)/a, with L′ the minimum activity without the entry, rounded outward, and E = (1 + 3r)·τ·(u_i + Σ abs(a_ij) over the row's other continuous columns) + 3r·Σ abs(a_ij·b_j) over its other columns (b_j the bound the minimum uses, u_i = min(1, the row's largest abs(a_ij)), r = `LinearPropagator.roundoff` = 1e4 × ulp(1), the incumbent rule's of §9.5); the numerator N is widened by 2r·abs(N) before the division; every operation rounds outward; the lower bound and a < 0 are the mirrors, with the maximum activity. `rowAllowance(row:atMinimum:without:)` gives E in one pass over the row (`without: nil` for all entries, PRP-01.5).",
    "Every implied bound carries the allowance of its row (§8.2): for a = a_ik > 0 the upper bound is (ru + E′ − L′)/a, with L′ the minimum activity without the entry, rounded outward, and E′ = (1 + 3r + γ_i)·τ·(u_i + Σ abs(a_ij) over the row's other stored entries of continuous columns) + (3r + γ_i)·Σ abs(a_ij·b_j) over its other stored entries, summed upward, infinite when a b_j is (b_j the bound the minimum uses for the entry's column; a second entry of the same column stays in L′ and E′; n_i the number of the row's stored entries, the one left out included; γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up, for the rule's own sums in doubles; u_i = min(1, the largest abs(a_ij) over the row's stored entries) when that is above 0, else 1; r = `LinearPropagator.roundoff` = 1e4 × ulp(1), the incumbent rule's of §9.5); the numerator N is widened by (2r + γ_i)·abs(N) before the division; every operation rounds outward; the lower bound and a < 0 are the mirrors, with the maximum activity. `rowAllowance(row:atMinimum:without:)` gives E in one pass over the row's stored entries (`without:` leaves one entry out; `nil` sums all, PRP-01.5).")
rep("When an integer bound was taken strictly inside its unrounded implied value, the row itself is queued again after the loop (the rounding moved what the row's other columns are measured against; `enqueue` of a queued row is no change).",
    "When an integer bound was taken strictly inside its unrounded implied value, the row itself is queued again after the loop (the rounding moved what the row's other columns are measured against; `enqueue` of a queued row is no change). That value is the one with the allowance and the widening, so most integer bounds taken queue the row once more; a bound rounded outward, to the integer it is within the tolerance of, does not.")
rep("`tighteningARowQueuesItsNeighbours`: `2x + 3y ≤ 6` over integers in [0, 10] gives x ≤ 3 and y ≤ 2, and a second row holding x is queued;",
    "`tighteningARowQueuesItsNeighbours`: `2x + 3y ≤ 6` over integers in [0, 10] gives x ≤ 3 and y ≤ 2, and the queue is [1, 0]: a second row holding x, then the row itself (3 and 2 lie strictly inside their implied values, which carry the allowance);")
rep("`x + x ≤ 6` leaves the row queued once;",
    "`x + x ≤ 6` leaves the row queued once; `1·x + 5·x ≤ 5.9999993`, stored as two entries of one continuous x in [1, 10], keeps x = 0.9999999 within τ + r·abs(bound) of the bounds (the rule admits it; each entry's E′ keeps the other entry);")
rep("`aRefusedSideIsOfferedAgainAfterTheOtherMoves`:",
    "`theAllowanceCoversTheRulesOwnSums`: on `x0 + 0.0625·(x1 + … + x24000) ≤ 2⁴⁹ − 1250`, x0 the first column and an integer in [0, 2⁵⁰], x1 … x24000 integers in [1, 2], the point (2⁴⁹, 1, …, 1) is admitted (each + 0.0625 is a tie that rounds back to 2⁴⁹) and the upper bound of x0 stays at least 2⁴⁹ (without γ_i it is below); on `2⁴⁰·x0 + 2⁻¹³·(x1 + … + x41000) ≤ 0x1.fffffffffb1e0p+39` with every column an integer in [1, 2], `propagate` is not `.infeasible` (the point of ones is admitted; without γ_i the row test reports it); `aRefusedSideIsOfferedAgainAfterTheOtherMoves`:")
rep("the third changes nothing and does not queue it.",
    "the third changes nothing and does not queue it; a bound rounded outward, to the integer it is within the tolerance of, does not queue the row: `x ≤ 2.9999995` and `x ≥ 3.0000005` on an integer x in [0, 10] give 3 and leave the queue empty (their implied values with the allowance, 2.9999996 and 3.0000004, lie outside 3), while `x ≥ 3.0000001` gives 3 and queues the row (its implied value with the allowance is 2.99999999998, inside which 3 lies).")

# ---- PRP-01.5: stored entries, sides threshold (D-F), crossing test (D-G), tests (D-J, H-F, H-G, K4, K5)
rep("E = `rowAllowance` over all the row's entries;",
    "E = `rowAllowance` over all the row's stored entries;")
rep("or `rl − ru > 2·τ·u_i + 2r·(abs(rl) + abs(ru))`: the activity tests cannot see the last while the columns have room, nor the others when the activity is infinite too; asked of every row once, in the initializer, and reported before the queue and before any bound moves), or when a column is crossed: `lower − upper > (τ + r·abs(lower)) + (τ + r·abs(upper))` for a continuous column,",
    "or `rl − ru > 2·τ·u_i + 2r·(abs(rl) + abs(ru)) + 2·ulp(max(abs(rl), abs(ru)))`, its last term for the rule's own rounding of rl − slack and ru + slack: the activity tests cannot see the third while the columns have room, nor the first two when the activity is infinite too; a point is protected from the third only while Σ_j abs(a_ij·x_j) ≤ abs(rl) + abs(ru); asked of every row once, in the initializer, and reported before the queue and before any bound moves), or when a column is crossed: `lower − (τ + r·abs(lower)) > upper + (τ + r·abs(upper))`, evaluated in doubles in that order (the rule's two bound tests), for a continuous column,")
rep("`0.5000003 ≤ x ≤ 0.5` is `.infeasible(row: 0)`;",
    "`0.5000003 ≤ x ≤ 0.5` is `.infeasible(row: 0)`; the row `0.5·x1 − 0.25·x2` with rl = 0.5000000505022205 and ru = 0.4999999504977796, x1 continuous in [−1.499999999, ∞) and x2 an integer in [−3, −2], is not `.infeasible` (the point (−0.499999999, −3) is admitted; without the term 2·ulp the sides test reports it);")
rep("`theRowTestReadsOutwardActivities`: the lossy row of `anImpliedBoundKeepsEveryFeasiblePointOfALargeRow` with `ru` at the stored sum and a feasibility tolerance of 0 is `.consistent` with x fixed at 0;",
    "`theRowTestReadsOutwardActivities`: the lossy row of `anImpliedBoundKeepsEveryFeasiblePointOfALargeRow` with `ru` at the stored sum and a feasibility tolerance of 0 is `.consistent`, and x keeps [0, 10] (3r·Σ abs(a_ij·b_j) is about 1.3·10⁴ there); one row `1e-12·x + 1e-12·y ≤ 8e-12` with x an integer in [−9e26, 0] and y an integer in [8, 8] is `.consistent` after `fix(x, 0)` (the point (0, 8) is admitted; read at the nearest activities the row test gives `.infeasible(row: 0)`, through the double-double's history: it took out the term −9e14, and the nearest minimum is above ru + E by 33 times E); at a feasibility tolerance of 0, `0.6063151133477824·y + z ≤ 4e-9` with y continuous in [−1644299513976797, 0] and z fixed at 4e-9 is `.consistent` after `fix(y, 0)` (read at the nearest activities, `.infeasible(row: 0)`); `theVerdictsFollowTheRuleAsComputed`: x continuous given as [0.3, 0.2999997999986677] with the row 0 ≤ x ≤ 1e12 is not `.infeasible` (x = 0.29999989999933385 is admitted: the rule's two rounded bound tests meet there, and a test of the bounds' difference calls the column crossed); `0·x ≤ −5e-8` with one stored entry of value 0 and x continuous in [0, 1] is `.consistent` (u_i is 1, as in the rule);")

# ---- PRP-01.6: the caller's bounds are a region (D-B) ------------------------------------------
rep("intersect with the working bounds (the bounds given to an integer column are rounded inward first, as in the initializer; nothing is clamped:",
    "intersect with the working bounds (the caller's bounds are a region, not data the incumbent rule measures (§8.2): the bounds given to an integer column are rounded inward first by rule 6 of §5.3 with `Tolerances.integrality`, not read with the rule's allowance as in the initializer, and kept as given when that tolerance is negative, not finite, or 0.5 or more; nothing is clamped:")
rep("[0.4, 0.3] is left crossed either way and `propagate` is `.infeasible`.",
    "[0.4, 0.3] is left crossed either way and `propagate` is `.infeasible`; with an integrality tolerance of 1.5, `setBounds` of [0.2, 3.2] on an integer column in [0, 10] leaves [0.2, 3.2].")

io.open(P, "w", encoding="utf-8").write(src)
line = {"step": "PRP-01.6", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Check of the rule of the PRP-01 fix pass before building it, as the brief asked (\"If you find a hole in this, stop and tell me before building\"). Owner, 2026-12-03: \"Run and verify the PRP-01 fix, prove everything you find with a test case\", then \"before running the fixes, write test cases that demonstrate the defect; they must fail before the fix and pass after\", then \"continue with Opus 5.5\". 41 agents, all on Opus 5.5 at the owner's request, 0 errors: four hole hunters (implied bounds, the verdicts of propagate, integer columns, the incumbent rule as computed in doubles), a Python prototype of the brief's rule that computed every hand value of the rows, and two skeptics per hole. Every hand value of the brief and of the test columns of PRP-01.4 and 01.6 comes out; theRowTestReadsOutwardActivities does not (x keeps [0, 10]). Holes and decisions (DECISIONS-PRP-01-fix-pass.md): D-A: IncumbentRule.admits adds a row term by term in doubles, and on rows of about 2·10⁴ crafted entries its error passes what E keeps spare, so E and the widening of N gain γ_i = (n_i + 3)·2⁻⁵³/(1 − (n_i + 3)·2⁻⁵³). D-B: rounding a given integer bound inward with the integrality tolerance drops integers the rule admits from abs(b) ≈ 4.05·10⁵ (a whole unit from 4.5·10¹¹), so the initializer reads integer bounds as the rule does, setBounds and fix read theirs as a region, and an integrality tolerance of 0.5 or more takes no integer bound. D-C: E′ over the row's other columns dropped a second entry of the same column that L′ keeps, so every sum and u_i go over stored entries. D-D: a row of stored zeros had u_i = min(1, 0) = 0 where the rule uses 1, so u_i is 1 then. D-E: the rule admits a point at which a row's Σ abs(a_ij·x_j) overflows, which is outside the promise, with no code change. D-F: the sides test missed the ulp that the rule's rl − slack and ru + slack round, so its threshold gains 2·ulp(max(abs(rl), abs(ru))) and a point is protected only while Σ abs(a_ij·x_j) ≤ abs(rl) + abs(ru). D-G: the continuous crossing test missed the half ulp of the rule's two bound tests, so it is evaluated in the rule's own arithmetic. D-H: a bound infinite the wrong way makes the rule compute ∞ − ∞ and admit every value, which is outside the promise, with no code change. D-I: the requeue rule stays, measured against the implied value with its allowance, so most integer bounds taken queue the row once more and the outward-rounding tests use x ≤ 2.9999995 and x ≥ 3.0000005. D-J: theRowTestReadsOutwardActivities keeps .consistent with x in [0, 10], and two new instances still kill the nearest-activity mutant. D-K: the promise is worded as the rule is computed, with three things outside it (the sides test, overflow, bounds infinite the wrong way). §8.2 and rows PRP-01.1, 01.3, 01.4, 01.5 and 01.6 amended; the defect tests (R1–R6, H-A to H-G, K1–K5, suite PropagationTestsDefects) come next, red before the fix; nothing in Sources changed. Lint exit 0."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
