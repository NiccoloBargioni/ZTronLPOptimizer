#!/usr/bin/env python3 -I
"""Rule P7 where the ends of two parallel rows cross: the rule as repaired, in doubles, against
exact arithmetic (fractions over the stored doubles) and against the HiGHS runs.

The rule (kept row a, removed row b = ratio·a up to residuals, working box M_j = max(|xl_j|, |xu_j|)):
  residual r_j = |fl(ratio·a_j − b_j)| (one rounding), rounded multiple: every r_j ≤ 4·2⁻⁵³·|b_j|,
  E = Σ r_j·M_j in doubles.
  merge test: a rounded multiple, or 2·E ≤ removalTolerance(removed).
  ends of the removed row in the kept row's units: the plain quotients for a rounded multiple;
  for a near multiple each end is moved out by E/|ratio| (rounded outward).
  where the ends cross by g:
    move onto the kept end   when g ≤ removalTolerance(kept) and |ratio|·g + (near multiple: 2E) ≤ removalTolerance(removed);
    infeasible               when g > max(magnitudeTolerance(kept), magnitudeTolerance(removed)/|ratio|) + (rounded multiple: E/|ratio|)
                             + what the quotient of the end rounded away, the sum rounded up and g one step down;
    otherwise both rows are left.
Usage: python3 -I exact-crossed-ends.py <table.tsv of run-parallel-rows.py>
"""
import math, random, sys, collections
from fractions import Fraction as F

FEAS = 1e-7
UNITS = 4.0
INF = math.inf
up = lambda v: math.nextafter(v, INF)
down = lambda v: math.nextafter(v, -INF)

def removal_tolerance(entries): return FEAS * min(1.0, max(abs(v) for v in entries))
def magnitude_tolerance(lo, hi):
    m = 1.0
    if math.isfinite(lo): m = max(m, abs(lo))
    if math.isfinite(hi): m = max(m, abs(hi))
    return FEAS * m

def rule(a, kl, ku, b, rl, ru, ratio, box):
    """Returns (outcome, lower, upper, lowerFromRemoved, upperFromRemoved, gap, E, rounded)."""
    rounded, E = True, 0.0
    for aj, bj, mj in zip(a, b, box):
        r = abs(float(F(ratio) * F(aj) - F(bj)))          # one rounding, as a fused product gives
        if r == 0: continue
        if not (r <= UNITS * 2.0 ** -53 * abs(bj)): rounded = False
        E += r * mj
    tol_k, tol_r = removal_tolerance(a), removal_tolerance(b)
    if not (rounded or 2 * E <= tol_r): return ("not a multiple", kl, ku, False, False, 0.0, E, rounded)
    if not (kl <= ku and rl <= ru): return ("crossed in itself", kl, ku, False, False, 0.0, E, rounded)
    scale = abs(ratio)
    from_lower, from_upper = rl / ratio, ru / ratio
    r_lower, r_upper = (from_lower, from_upper) if ratio > 0 else (from_upper, from_lower)
    if not rounded and E > 0:
        out = (E / scale) * (1 + 2.0 ** -30)
        if math.isfinite(r_lower): r_lower = down(down(r_lower) - out)
        if math.isfinite(r_upper): r_upper = up(up(r_upper) + out)
    lfr, ufr = r_lower > kl, r_upper < ku
    lower, upper = (r_lower if lfr else kl), (r_upper if ufr else ku)
    if (lfr and not math.isfinite(lower)) or (ufr and not math.isfinite(upper)):
        return ("end not finite", kl, ku, False, False, 0.0, E, rounded)
    gap = lower - upper if lower > upper else 0.0
    if gap > 0:
        damage = scale * gap + (0.0 if rounded else 2 * E)
        if gap <= tol_k and damage <= tol_r:
            if lfr != ufr:
                if lfr: lower = upper
                else: upper = lower
            return ("moved", lower, upper, lfr, ufr, gap, E, rounded)
        soft = E / scale if rounded else 0.0
        allowed = max(magnitude_tolerance(kl, ku), magnitude_tolerance(rl, ru) / scale)
        # what the quotient of each end taken from the removed row rounded away, in the kept row's units, rounded up
        carried = 0.0
        for flag, bound in ((lfr, rl if ratio > 0 else ru), (ufr, ru if ratio > 0 else rl)):
            if flag:
                remainder = abs(F(bound / ratio) * F(ratio) - F(bound))
                if remainder != 0: carried = up(carried + up(up(float(remainder)) / scale))
        threshold = up(up(allowed + soft) + carried)
        if math.isfinite(threshold) and down(gap) > threshold:
            return ("infeasible", lower, upper, lfr, ufr, gap, E, rounded)
        return ("left", kl, ku, False, False, gap, E, rounded)
    return ("merged", lower, upper, lfr, ufr, 0.0, E, rounded)

def old_rule(a, kl, ku, b, rl, ru, ratio, box):
    """The rule as it was: the verdict and the move in the kept row's units, the wide tolerance."""
    rounded, E = True, 0.0
    for aj, bj, mj in zip(a, b, box):
        r = abs(float(F(ratio) * F(aj) - F(bj)))
        if r == 0: continue
        if not (r <= UNITS * 2.0 ** -53 * abs(bj)): rounded = False
        E += r * mj
    if not (rounded or E <= removal_tolerance(b)): return "not a multiple"
    from_lower, from_upper = rl / ratio, ru / ratio
    r_lower, r_upper = (from_lower, from_upper) if ratio > 0 else (from_upper, from_lower)
    lower, upper = max(kl, r_lower), min(ku, r_upper)
    if lower > upper:
        gap, tol = lower - upper, magnitude_tolerance(kl, ku)
        if gap <= tol: return "moved"
        return "infeasible" if math.isfinite(E) and gap > tol + E / abs(ratio) else "left"
    return "merged"

# ---------------------------------------------------------------- part 1: the HiGHS runs
print("Part 1. The 1,056 HiGHS models with the ends at 0 (family A of run-parallel-rows.py)")
import csv
rows = [r for r in list(csv.reader(open(sys.argv[1]), delimiter="\t"))[1:] if r[0] == "A" and float(r[4]) == 0.0]
tally = collections.Counter(); old_tally = collections.Counter()
equal = collections.Counter()
for r in rows:
    p = [float(v) for v in r[1].split(",")]
    sa, sb, g = float(r[2]), float(r[3]), float(r[5])
    upper_row = ([sa * p[0], sa * p[1]], -INF, sa * 0.0)
    lower_row = ([sb * p[0], sb * p[1]], sb * (0.0 + g), INF)
    kept, removed = (upper_row, lower_row) if r[6] == "upper first" else (lower_row, upper_row)
    ratio = removed[0][0] / kept[0][0]
    box = [10.0, 10.0]
    new = rule(kept[0], kept[1], kept[2], removed[0], removed[1], removed[2], ratio, box)[0]
    old = old_rule(kept[0], kept[1], kept[2], removed[0], removed[1], removed[2], ratio, box)
    highs_presolve = "infeasible" if (r[12] == "Infeasible" and r[13] == "presolve") else "no verdict"
    highs_off = "infeasible" if r[15] == "Infeasible" else "optimal"
    same_scale = "equal scales" if sa == sb else "unequal scales"
    tally[(same_scale, "rule: " + new, "HiGHS presolve: " + highs_presolve, "HiGHS without presolve: " + highs_off)] += 1
    old_tally[(same_scale, "as it was: " + old, "HiGHS without presolve: " + highs_off)] += 1
    if sa == sb: equal[(new == "infeasible") == (highs_presolve == "infeasible")] += 1
for k in sorted(tally): print("  ", tally[k], *k, sep=" | ")
print("   equal scales: the rule says infeasible exactly where HiGHS's presolve does on", equal[True], "of", equal[True] + equal[False])
wrong_new = sum(v for k, v in tally.items() if k[1] == "rule: infeasible" and k[3].endswith("optimal"))
wrong_old = sum(v for k, v in old_tally.items() if k[1] == "as it was: infeasible" and k[2].endswith("optimal"))
moved_old_inf = sum(v for k, v in old_tally.items() if k[1] == "as it was: moved")
print("   'infeasible' by the rule where HiGHS without its presolve answers optimal: as repaired", wrong_new, "| as it was", wrong_old)
print("   the rule as it was:"); [print("     ", old_tally[k], *k, sep=" | ") for k in sorted(old_tally)]

# ---------------------------------------------------------------- part 2: random pairs, exact
print("Part 2. Random pairs against exact arithmetic")
random.seed(20261214)
def rand_entry(): return random.choice([1.0, 3.0, 0.1, 0.7, 2.5, 1e3, 1e-3, 1e6, 7.0, 0.3]) * random.choice([1, -1]) * random.choice([1.0, 1.0, 1.0 + 2.0 ** -40])
RATIOS = [1.0, -1.0, 2.0, 3.0, -3.0, 0.5, 1e-3, 1e3, 1e-6, 1e6, 0.1, -0.1, 7.0]
stats = collections.Counter()
worst = dict(point=F(0), moved=F(0))
N = 200000
for trial in range(N):
    n = random.choice([2, 2, 3, 4])
    a = [rand_entry() for _ in range(n)]
    ratio = random.choice(RATIOS)
    kind = random.choice(["exact", "rounded", "near", "near", "near"])
    b = []
    for aj in a:
        v = ratio * aj                                               # a rounded multiple
        if kind == "near": v = v * (1 + random.choice([1, -1]) * random.choice([1e-10, 5e-11, 1e-12, 1e-13, 1e-9]) * random.random())
        b.append(v)
    box = [random.choice([1.0, 10.0, 0.5, 1e3, 1e-2, 1e6]) for _ in range(n)]
    xl = [-m if random.random() < 0.6 else 0.0 for m in box]; xu = box[:]
    # a point of the box and the rows' ends around it (a healthy pair), or ends that cross
    x = [random.uniform(l, u) for l, u in zip(xl, xu)]
    t = float(sum(F(aj) * F(xj) for aj, xj in zip(a, x))); s = float(sum(F(bj) * F(xj) for bj, xj in zip(b, x)))
    healthy = random.random() < 0.5
    width = lambda: random.choice([0.0, 1e-9, 1e-7, 1e-3, 1.0, INF])
    kl, ku = t - width(), t + width()
    rl, ru = s - width() * abs(ratio), s + width() * abs(ratio)
    if not healthy:                                                   # push one end of the removed row across the kept row
        push = random.choice([1e-9, 5e-8, 1.5e-7, 1e-6, 1e-4, 1e-2]) * random.choice([1.0, abs(ratio), 1 / abs(ratio)])
        if random.random() < 0.5:
            if not math.isfinite(ku): ku = t
            if ratio > 0: rl, ru = ratio * (ku + push), INF
            else: ru, rl = ratio * (ku + push), -INF
        else:
            if not math.isfinite(kl): kl = t
            if ratio > 0: ru, rl = ratio * (kl - push), -INF
            else: rl, ru = ratio * (kl - push), INF
    # exact: does the true point x satisfy both rows as the doubles say them?
    tx = sum(F(aj) * F(xj) for aj, xj in zip(a, x)); sx = sum(F(bj) * F(xj) for bj, xj in zip(b, x))
    has_point = healthy and (kl == -INF or F(kl) <= tx) and (ku == INF or tx <= F(ku)) and (rl == -INF or F(rl) <= sx) and (ru == INF or sx <= F(ru))
    outcome, lower, upper, lfr, ufr, gap, E, rounded = rule(a, kl, ku, b, rl, ru, ratio, box)
    stats[outcome] += 1
    Ex = sum(abs(F(ratio) * F(aj) - F(bj)) * F(mj) for aj, bj, mj in zip(a, b, box))
    lam = F(ratio); scale = abs(lam)
    tol_r = F(removal_tolerance(b)); tol_k = F(removal_tolerance(a))
    if outcome == "infeasible":
        if has_point: stats["REFUSED a pair with a point"] += 1
        # exact form of the verdict's claim, with the exact ends of the removed row (not moved out) and the exact E
        lo_ends = [F(kl)] if math.isfinite(kl) else []; hi_ends = [F(ku)] if math.isfinite(ku) else []
        r_lo = (F(rl) / lam if ratio > 0 else F(ru) / lam) if math.isfinite(rl if ratio > 0 else ru) else None
        r_hi = (F(ru) / lam if ratio > 0 else F(rl) / lam) if math.isfinite(ru if ratio > 0 else rl) else None
        tk, tr = F(magnitude_tolerance(kl, ku)), F(magnitude_tolerance(rl, ru))
        ok = False
        if r_lo is not None and hi_ends and r_lo - hi_ends[0] > 0:
            g0 = r_lo - hi_ends[0]; ok = scale * g0 > tr + Ex and g0 > tk + Ex / scale
        if r_hi is not None and lo_ends and lo_ends[0] - r_hi > 0:
            g0 = lo_ends[0] - r_hi; ok = ok or (scale * g0 > tr + Ex and g0 > tk + Ex / scale)
        if not ok: stats["VERDICT without its exact claim"] += 1
    if outcome in ("merged", "moved") and not rounded:
        # the end moved out is implied by the removed row over the box, exactly
        for side, flag, end in (("lower", lfr, lower), ("upper", ufr, upper)):
            if not flag or outcome == "moved": continue
            bound = (rl if (side == "lower") == (ratio > 0) else ru)
            exact = (F(bound) - Ex) / lam if (side == "lower") == (ratio > 0) else (F(bound) + Ex) / lam
            if (side == "lower" and F(end) > exact) or (side == "upper" and F(end) < exact): stats["END not implied"] += 1
    if outcome in ("merged", "moved"):
        # how far a point of the merged row can be from the removed row: exact bound λ·end ∓ Ex against the removed row's end
        viol = F(0)
        if math.isfinite(lower):                      # t ≥ lower: s ≥ λ·lower − Ex (λ > 0), s ≤ λ·lower + Ex (λ < 0)
            if ratio > 0 and math.isfinite(rl): viol = max(viol, F(rl) - (lam * F(lower) - Ex))
            if ratio < 0 and math.isfinite(ru): viol = max(viol, (lam * F(lower) + Ex) - F(ru))
        if math.isfinite(upper):                      # t ≤ upper: s ≤ λ·upper + Ex (λ > 0), s ≥ λ·upper − Ex (λ < 0)
            if ratio > 0 and math.isfinite(ru): viol = max(viol, (lam * F(upper) + Ex) - F(ru))
            if ratio < 0 and math.isfinite(rl): viol = max(viol, F(rl) - (lam * F(upper) - Ex))
        if not rounded:
            key = "moved" if outcome == "moved" else "point"
            worst[key] = max(worst[key], viol / tol_r)
            if viol > tol_r * (1 + F(1, 10 ** 6)) + scale * F(8 * math.ulp(max(abs(lower) if math.isfinite(lower) else 0.0, abs(upper) if math.isfinite(upper) else 0.0, 1e-300))):
                stats["POINT beyond the removed row's tolerance (near multiple)"] += 1
        if outcome == "moved":
            if F(gap) > tol_k: stats["MOVE beyond the kept row's tolerance"] += 1
            if rounded and scale * F(gap) > tol_r: stats["MOVE beyond the removed row's tolerance (rounded multiple, without E)"] += 1
for k in sorted(stats): print("  ", stats[k], k)
print("   near multiples: the largest exact distance of a merged point from the removed row, in units of its removal tolerance:", float(worst["point"]), "| after a move:", float(worst["moved"]))
for bad in ("REFUSED a pair with a point", "VERDICT without its exact claim", "END not implied", "POINT beyond the removed row's tolerance (near multiple)", "MOVE beyond the kept row's tolerance", "MOVE beyond the removed row's tolerance (rounded multiple, without E)"):
    print("   ", bad + ":", stats[bad], "of", N)

# ---------------------------------------------------------------- part 3: the findings' models
print("Part 3. The models of the findings")
def show(name, *args): print("  ", name, "| as it was:", old_rule(*args), "| as repaired:", rule(*args)[:3])
show("gap 0.09 under a far end of -1e6", [1.0, 1.0], -1e6, 0.0, [1.0, 1.0], 0.09, INF, 1.0, [1.0, 1.0])
show("ratio 1000, gap 9e-8 in the kept row's units", [1.0, 1.0], -INF, 0.0, [1000.0, 1000.0], 9e-5, INF, 1000.0, [1.0, 1.0])
show("the same two rows in the other order", [1000.0, 1000.0], 9e-5, INF, [1.0, 1.0], -INF, 0.0, 0.001, [1.0, 1.0])
show("equal scales, gap 2e-7", [1.0, 1.0], -1.0, 0.0, [1.0, 1.0], 2e-7, INF, 1.0, [1.0, 1.0])
show("equal scales, gap 5e-8", [1.0, 1.0], -1.0, 0.0, [1.0, 1.0], 5e-8, INF, 1.0, [1.0, 1.0])
c = 1 - 5e-11
first = rule([1e6, 1e6], -1.0, 1.0, [1.0, c], -INF, 5e-7, 1e-6, [1.0, 1.0])
print("   chain, first merge (the near multiple):", first[:3], "E =", first[6], "| as it was:", old_rule([1e6, 1e6], -1.0, 1.0, [1.0, c], -INF, 5e-7, 1e-6, [1.0, 1.0]), "with the end 0.5")
print("   chain, second merge against the end as it was (0.5):", old_rule([1e6, 1e6], -1.0, 0.5, [2e6, 2e6], 1.000002, INF, 2.0, [1.0, 1.0]),
      "| against the end as repaired:", rule([1e6, 1e6], first[1], first[2], [2e6, 2e6], 1.000002, INF, 2.0, [1.0, 1.0])[:3])
