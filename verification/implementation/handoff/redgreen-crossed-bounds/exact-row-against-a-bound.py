#!/usr/bin/env python3 -I
"""A row with one column against a bound that is not a fixed value: the reading of HiGHS.

2026-12-14, on the owner's word ("Yes, make the same pick as HiGHS there too"). Exact
arithmetic (fractions) on the doubles of each model, beside the rule as the code evaluates it
in doubles, beside what HiGHS 1.16.1 answered (`highs/between/models/table.tsv`, written by
`highs/between/run-between.py`; `highs/between/run-large.py` for the large magnitudes).

The rule, for a column that is not fixed (xl < xu) and a row that asks for a value outside
its bounds:

    gap = the row's value minus the bound (above), the bound minus the row's value (below)
    gap <= feasibility: the column takes the row's value
    otherwise, gap <= 4 units in the last place of the bound and the row holds with the
        column at the end of its bounds (within the rounding floor of a row with no column
        left): the rounding of the data; the column is fixed at that end
    otherwise infeasible

Usage: python3 -I exact-row-against-a-bound.py
"""
import csv
import math
import os
import random
from fractions import Fraction as F

HERE = os.path.dirname(os.path.abspath(__file__))
TOL = 1e-7
FLOOR_UNITS = 4.0
INF = math.inf


def allowance(end):
    return max(TOL, FLOOR_UNITS * math.ulp(end))


def rule(a, lo, hi, xl, xu):
    """The rule as the code evaluates it in doubles. Returns ("infeasible", gap), ("one value", value) or ("bound", None)."""
    il, iu = (lo / a, hi / a) if a > 0 else (hi / a, lo / a)
    above, below = il > xu, iu < xl
    if not (above or below):
        return ("bound", None)
    end = xu if above else xl
    asked = il if above else iu
    gap = asked - end if above else end - asked
    if gap <= TOL:
        return ("one value", asked)
    # Beyond the tolerance: only the rounding of the data keeps the row. At most four units
    # in the last place of the bound, and the row holds at the end of the bounds as a row
    # with no column left (modelled without the accounted rounding of the presolve).
    at_end = F(a) * F(end)
    miss = max(F(lo) - at_end if lo > -INF else F(0), at_end - F(hi) if hi < INF else F(0))
    holds = miss <= max(TOL, FLOOR_UNITS * math.ulp(float(abs(at_end))))
    return ("one value", end) if gap <= FLOOR_UNITS * math.ulp(end) and holds else ("infeasible", gap)


def as_built(a, lo, hi, xl, xu):
    """The reading built on 2026-12-14 before this change: the row judged with the column at
    the end of its bounds, in the row's own units (modelled without the accounted rounding)."""
    il, iu = (lo / a, hi / a) if a > 0 else (hi / a, lo / a)
    above, below = il > xu, iu < xl
    if not (above or below):
        return "bound"
    end = xu if above else xl
    at_end = F(a) * F(end)
    miss = max(F(lo) - at_end if lo > -INF else F(0), at_end - F(hi) if hi < INF else F(0))
    return "infeasible" if miss > max(TOL, FLOOR_UNITS * math.ulp(float(abs(at_end)))) else "one value"


def sides(family, coefficient, rhs):
    """The row's two bounds for a family of `run-between.py`."""
    if family in ("ge_upper", "after_inequality"):
        return rhs, INF
    if family in ("le_lower", "neg_upper"):
        return -INF, rhs
    if family == "eq_upper":
        return rhs, rhs
    raise ValueError(family)


def column_bounds(family, bound):
    if family == "le_lower":
        return bound, bound + 1
    return 0.0, bound  # after_inequality: the first row has made the upper bound


print("Part 1. The claim on random rationals: with u < p <= q and l < u, a point within t of the")
print("        bounds that holds the row exists exactly where p - u <= t; p is such a point.")
random.seed(20261214)
bad = 0
for _ in range(20000):
    l = F(random.randint(-1000, 1000), random.randint(1, 50))
    u = l + F(random.randint(1, 1000), random.randint(1, 50))
    p = u + F(random.randint(1, 1000), random.randint(1, 10**random.randint(1, 9)))
    q = p + F(random.randint(0, 1000), random.randint(1, 50))
    t = F(random.randint(0, 1000), random.randint(1, 10**random.randint(1, 9)))
    # The points of the row within t of the bounds are those of [max(p, l - t), min(q, u + t)].
    exists = max(p, l - t) <= min(q, u + t)
    if exists != (p - u <= t):
        bad += 1
    if exists and not (l - t <= p <= u + t and p <= q):
        bad += 1
print(f"  20000 cases: the claim fails on {bad}")

print("Part 2. The grid of models run on HiGHS 1.16.1, the five families with a column that is not fixed")
table = list(csv.reader(open(os.path.join(HERE, "highs", "between", "models", "table.tsv")), delimiter="\t"))[1:]
families = ["ge_upper", "le_lower", "eq_upper", "neg_upper", "after_inequality"]
total = same_presolve = same_on = same_off = old_same_presolve = 0
differences = []
old_refuses = old_accepts = 0
for row in table:
    family = row[0]
    if family not in families:
        continue
    on, off, where = row[7], row[9], row[11]
    coefficient, rhs, bound = float(row[12]), float(row[13]), float(row[14])
    lo, hi = sides(family, coefficient, rhs)
    xl, xu = column_bounds(family, bound)
    verdict, _ = rule(coefficient, lo, hi, xl, xu)
    old = as_built(coefficient, lo, hi, xl, xu)
    highs_presolve = "infeasible" if (on == "Infeasible" and where == "presolve") else "one value"
    total += 1
    same_presolve += verdict == highs_presolve
    old_same_presolve += old == highs_presolve
    old_refuses += old == "infeasible" and highs_presolve == "one value"
    old_accepts += old == "one value" and highs_presolve == "infeasible"
    same_on += (verdict == "infeasible") == (on == "Infeasible")
    same_off += (verdict == "infeasible") == (off == "Infeasible")
    if (verdict == "infeasible") != (on == "Infeasible"):
        differences.append((family, bound, abs(coefficient), float(row[5]), float(row[6]), verdict, on, where, off))
print(f"  {total} models")
print(f"  the rule and HiGHS's presolve give the same verdict on {same_presolve}")
print(f"  the reading built before (row units at the end of the bounds) and HiGHS's presolve: {old_same_presolve};")
print(f"    it refused {old_refuses} that HiGHS's presolve reads as one value, and read {old_accepts} as one value that HiGHS's presolve refuses")
print(f"  the rule and HiGHS's answer with its presolve: {same_on}; without its presolve: {same_off}")
print(f"  the {len(differences)} where HiGHS's answer with its presolve is another one (all in one family, the verdict there is its simplex's):")
for d in differences:
    print(f"    {d[0]:9s} bound {d[1]:g} coefficient {d[2]:g}: gap {d[3]:.2e} in column units, {d[4]:.2e} in row units;"
          f" the rule: {d[5]}; HiGHS: {d[6]} (from the {d[7]}), without presolve {d[8]}")

print("Part 3. Large magnitudes (highs/between/run-large.py)")
shown = []
for U in (1e8, 1e9, 1e10, 1e12):
    for a in (0.7, 0.1, 0.3, 3.0, 7.0, 1e-3):
        rhs = a * U
        verdict, extra = rule(a, rhs, INF, 0.0, U)
        if verdict != "bound":
            shown.append(f"  feasible in intent, {a:g} z >= fl({a:g}·{U:g}), z <= {U:g}: the rule: {verdict}"
                         f" (gap {(rhs / a - U) / math.ulp(U):+.0f} units in the last place)")
print("\n".join(shown) if shown else "  no model of part A asks for a value outside the bounds")
for U in (1e6, 1e8, 1e9, 1e12):
    answers = []
    for k in (1, 2, 4, 5, 8):
        up = U + k * math.ulp(U)
        answers.append(f"{k}: {rule(1.0, up, INF, 0.0, U)[0]}")
    print(f"  z >= {U:g} + k units in the last place, z <= {U:g} (one unit is {math.ulp(U):.3e}): " + "; ".join(answers))

print("Part 4. The rule in doubles against the rule in exact arithmetic, near the tolerance")
random.seed(7)
cases = disagreements = 0
worst = F(0)
for _ in range(200000):
    a = random.choice([-1, 1]) * 10 ** random.uniform(-4, 6)
    u = random.choice([0.0, 10 ** random.uniform(-3, 12), -(10 ** random.uniform(-3, 12))])
    g = allowance(u) * random.uniform(0.5, 1.5)
    rhs = a * (u + g)
    if a > 0:
        lo, hi = rhs, INF
    else:
        lo, hi = -INF, rhs
    verdict, _ = rule(a, lo, hi, u - 1.0 - abs(u), u)
    if verdict == "bound":
        continue
    cases += 1
    exact_gap = F(rhs) / F(a) - F(u)
    exact = "infeasible" if exact_gap > F(allowance(u)) else "one value"
    if exact != verdict:
        disagreements += 1
        worst = max(worst, abs(exact_gap - F(allowance(u))) / F(math.ulp(max(abs(u), abs(rhs / a)))))
print(f"  {cases} cases with the gap between half and one and a half times the allowance:")
print(f"  the doubles and the exact rule disagree on {disagreements}; the exact gap is then within"
      f" {float(worst):.2f} units in the last place of the allowance")

print("Part 5. Data that is feasible in intent is not refused: a z >= fl(a U) with z <= U, and the mirror")
random.seed(11)
refused = refused_plain = refused_highs_form = asks = 0
largest = 0.0
for _ in range(200000):
    a = random.choice([-1, 1]) * random.choice([round(random.uniform(0.001, 999), random.randint(1, 3)), 10 ** random.uniform(-4, 4)])
    if a == 0:
        continue
    U = random.choice([float(random.randint(1, 9999)) * 10.0 ** random.randint(0, 12), 10 ** random.uniform(0, 15)])
    rhs = a * U
    if a > 0:
        verdict, extra = rule(a, rhs, INF, 0.0, U)
    else:
        verdict, extra = rule(a, -INF, rhs, 0.0, U)
    if verdict == "bound":
        continue
    asks += 1
    gap = rhs / a - U
    largest = max(largest, gap / math.ulp(U))
    refused += verdict == "infeasible"
    refused_plain += gap > TOL
    refused_highs_form += (rhs / a) > (U + TOL)
print(f"  200000 rows; {asks} ask for a value outside the bounds by rounding (at most {largest:.0f} units in the last place)")
print(f"  refused by the rule: {refused}")
print(f"  refused with the plain tolerance and no floor (gap > 1e-7): {refused_plain}")
print(f"  refused in the form HiGHS evaluates (value > fl(bound + 1e-7)): {refused_highs_form}")
