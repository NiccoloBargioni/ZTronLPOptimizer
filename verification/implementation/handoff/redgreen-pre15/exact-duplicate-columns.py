"""Exact arithmetic for group PRE-15 (rule P8, duplicate columns: detection and domination),
run before anything is built. Rationals are `fractions.Fraction`; a double is the Fraction of
its bits, and fl(q) = float(q) is the correctly rounded double of a rational q.

Columns j and k with a_k = lam * a_j (exactly, or only as the detection of PRE-13 accepts:
each normalized entry within 1e-10 relative). z = x_j + lam * x_k. Row 15.3: the cheaper column
is the one with the lower cost per unit of z, c_j against c_k / lam. Row 15.4: if the cheaper
column is unbounded in the direction that grows its share of z, the other is fixed at the bound
it is pushed to, if finite.

Usage: python3 -I exact-duplicate-columns.py
"""
from fractions import Fraction as F
import random, math

U = F(1, 2 ** 53)
EPS = F(1, 10 ** 10)            # the detection's tolerance
TAU = F(1, 10 ** 7)             # the feasibility tolerance
INF = None                      # an absent bound


def fl(q):
    return float(q)


def dot(a, x):
    return sum((p * q for p, q in zip(a, x)), F(0))


def rule(cj, ck, lam, lj, uj, lk, uk):
    """The row's reading over the rationals. Returns (fixed, bound) or None.
    fixed is 'j' or 'k'; bound the value it is fixed at."""
    if ck == lam * cj:
        return None                                   # proportional: PRE-16
    if ck / lam < cj:                                 # k is the cheaper way to make z
        grows_free = (uk is INF) if lam > 0 else (lk is INF)
        if grows_free and lj is not INF:
            return ('j', lj)
        return None
    grows_free = uj is INF                            # j is cheaper: its share grows upward
    pushed = lk if lam > 0 else uk
    if grows_free and pushed is not INF:
        return ('k', pushed)
    return None


def moved(xj, xk, lam, fixed, bound):
    """The point with the fixed column at its bound and z unchanged."""
    if fixed == 'j':
        return bound, xk + (xj - bound) / lam
    return xj + lam * (xk - bound), bound


def inside(x, lo, hi):
    return (lo is INF or lo <= x) and (hi is INF or x <= hi)


def rand_q(rng, lo=-9, hi=9, den=7):
    while True:
        q = F(rng.randint(lo * den, hi * den), rng.randint(1, den))
        if q != 0:
            return q


def rand_point(rng, lo, hi):
    if lo is INF and hi is INF:
        return rand_q(rng, -40, 40)
    if lo is INF:
        return hi - abs(rand_q(rng, 0, 40)) * rng.randint(0, 1)
    if hi is INF:
        return lo + abs(rand_q(rng, 0, 40)) * rng.randint(0, 1)
    t = F(rng.randint(0, 8), 8)
    return lo + t * (hi - lo)


LAMBDAS = [F(2), F(1, 2), F(3), F(-7), F(-1, 3), F(5, 7), F(-1), F(1)]


def part1():
    print("== Part 1. Exact multiples: the fixing keeps every row and does not raise the cost ==")
    rng = random.Random(1501)
    fired = {('j', 1): 0, ('j', -1): 0, ('k', 1): 0, ('k', -1): 0}
    points = bad_rows = bad_bounds = bad_cost = strict = 0
    wrong_reading = wrong_reading_fails = 0
    needs_hypothesis = 0
    for _ in range(6000):
        m = rng.randint(1, 4)
        lam = rng.choice(LAMBDAS)
        aj = [rand_q(rng) for _ in range(m)]
        ak = [lam * v for v in aj]
        cj, ck = rand_q(rng), rand_q(rng)
        if rng.random() < 0.15:
            cj = F(0)
        if ck == lam * cj:
            continue
        k_cheaper = ck / lam < cj
        # bounds under which the rule applies
        lj = rand_q(rng); uj = lj + abs(rand_q(rng))
        lk = rand_q(rng); uk = lk + abs(rand_q(rng))
        if k_cheaper:
            if lam > 0: uk = INF
            else: lk = INF
            if rng.random() < 0.5: uj = INF
            if rng.random() < 0.3:
                if lam > 0: lk = INF
                else: uk = INF
        else:
            uj = INF
            if rng.random() < 0.3: lj = INF
            if rng.random() < 0.5:
                if lam > 0: uk = INF
                else: lk = INF
        got = rule(cj, ck, lam, lj, uj, lk, uk)
        assert got is not None
        fixed, bound = got
        fired[(fixed, 1 if lam > 0 else -1)] += 1
        for _ in range(6):
            xj, xk = rand_point(rng, lj, uj), rand_point(rng, lk, uk)
            assert inside(xj, lj, uj) and inside(xk, lk, uk)
            yj, yk = moved(xj, xk, lam, fixed, bound)
            points += 1
            if any(a * xj + b * xk != a * yj + b * yk for a, b in zip(aj, ak)):
                bad_rows += 1
            if not (inside(yj, lj, uj) and inside(yk, lk, uk)):
                bad_bounds += 1
            before, after = cj * xj + ck * xk, cj * yj + ck * yk
            if after > before:
                bad_cost += 1
            if after < before:
                strict += 1
            # the reading that compares c_k with lam*c_j and forgets the sign of lam
            naive_k_cheaper = ck < lam * cj
            if naive_k_cheaper != k_cheaper:
                wrong_reading += 1
                # the naive reading would fix the other column: is that a loss somewhere?
                other = 'k' if fixed == 'j' else 'j'
                b2 = (lk if lam > 0 else uk) if other == 'k' else lj
                if b2 is not INF:
                    zj, zk = moved(xj, xk, lam, other, b2)
                    if cj * zj + ck * zk > before or not (inside(zj, lj, uj) and inside(zk, lk, uk)):
                        wrong_reading_fails += 1
    print(f"instances by (fixed column, sign of lam): {fired}")
    print(f"points moved: {points}; a row activity changed: {bad_rows}; a bound left: {bad_bounds}; "
          f"cost raised: {bad_cost}; cost lowered strictly: {strict}")
    print(f"points where 'c_k < lam*c_j' (no division, sign of lam forgotten) names the other column: "
          f"{wrong_reading}; of those the other fixing raises the cost or leaves a bound: {wrong_reading_fails}")
    # the hypothesis is needed: bound the cheaper column and look for a point that cannot move
    rng = random.Random(1502)
    tried = stuck = 0
    for _ in range(2000):
        lam = rng.choice(LAMBDAS)
        cj, ck = rand_q(rng), rand_q(rng)
        if ck == lam * cj:
            continue
        lj = rand_q(rng); uj = lj + abs(rand_q(rng))
        lk = rand_q(rng); uk = lk + abs(rand_q(rng))
        k_cheaper = ck / lam < cj
        fixed, bound = ('j', lj) if k_cheaper else ('k', lk if lam > 0 else uk)
        tried += 1
        xj, xk = uj, (uk if lam > 0 else lk)      # the corner that asks most of the staying column
        yj, yk = moved(xj, xk, lam, fixed, bound)
        if not (inside(yj, lj, uj) and inside(yk, lk, uk)):
            stuck += 1
    print(f"with the cheaper column bounded on the growing side: {stuck} of {tried} boxes have a corner whose "
          f"moved point leaves the box (the hypothesis is needed)")
    # both bounds infinite: the pair improves forever
    lam, cj, ck = F(3), F(1), F(2)                    # c_k/lam = 2/3 < 1: k cheaper
    costs = []
    for t in (0, 1, 10, 100):
        xj, xk = F(-t), F(t) / lam
        costs.append(cj * xj + ck * xk)
    print(f"x_j free below, x_k free above, lam = 3, c = (1, 2): along (-t, t/3) z stays 0 and the cost is {[str(c) for c in costs]}")


def part2():
    print("\n== Part 2. The reduced cost of the fixed column has the sign of its bound ==")
    rng = random.Random(1503)
    cases = bad = worst_margin_n = 0
    smallest = None
    for _ in range(40000):
        m = rng.randint(1, 4)
        lam = rng.choice(LAMBDAS)
        aj = [rand_q(rng) for _ in range(m)]
        ak = [lam * v for v in aj]
        cj, ck = rand_q(rng), rand_q(rng)
        if ck == lam * cj:
            continue
        y = [rand_q(rng, -5, 5) if rng.random() < 0.8 else F(0) for _ in range(m)]
        dj, dk = cj - dot(y, aj), ck - dot(y, ak)
        k_cheaper = ck / lam < cj
        if k_cheaper:
            # k stays, unbounded above (lam > 0) or below (lam < 0); j fixed at its lower bound
            ok_stay = dk >= 0 if lam > 0 else dk <= 0
            if not ok_stay:
                continue
            cases += 1
            margin = dj - (cj - ck / lam)
            if not (dj > 0 and margin >= 0):
                bad += 1
        else:
            # j stays, unbounded above; k fixed at its lower bound (lam > 0) or upper (lam < 0)
            if not dj >= 0:
                continue
            cases += 1
            if lam > 0:
                if not (dk > 0 and dk >= ck - lam * cj):
                    bad += 1
            else:
                if not (dk < 0 and dk <= ck - lam * cj):
                    bad += 1
    print(f"dual vectors that are feasible for the staying column: {cases}; fixed column with the wrong sign "
          f"or inside the cost gap: {bad}")


def accepted(colj, colk):
    """The detection's test of PRE-13.3 on two columns of doubles (same rows), as built for rows:
    normalized by the first entry, |p - q| <= 1e-10 * min(|p|, |q|) in doubles."""
    pj = [v / colj[0] for v in colj]
    pk = [v / colk[0] for v in colk]
    for p, q in zip(pj, pk):
        if not abs(p - q) <= 1e-10 * min(abs(p), abs(q)):
            return None
    return colk[0] / colj[0]


def part3():
    print("\n== Part 3. A pair that is a multiple only to 1e-10: the row's reading loses a feasible problem ==")
    colj = [1.0, 1.0]
    colk = [1.0, 1.0 + 9e-11]
    lam = accepted(colj, colk)
    print(f"columns {colj} and {colk}: the detection's test answers ratio {lam}")
    # rows: x_j + x_k = 1 ; x_j + (1+9e-11) x_k >= 1 + 5e-5 ; x_j free, 0 <= x_k <= 1e6 ; min x_k
    cj, ck = F(0), F(1)
    lj, uj, lk, uk = INF, INF, F(0), F(10 ** 6)
    got = rule(cj, ck, F(lam), lj, uj, lk, uk)
    print(f"costs (0, 1), x_j free, x_k in [0, 1e6]: the row's reading fixes {got[0]} at {got[1]}")
    a1 = [F(colj[0]), F(colk[0])]
    a2 = [F(colj[1]), F(colk[1])]
    rhs1, rhs2 = F(1), F(1) + F(5, 10 ** 5)
    r2 = a2[1] - F(lam) * a2[0]
    xk = (rhs2 - rhs1) / r2
    xj = rhs1 - xk
    print(f"the problem has the point x_k = {float(xk):.6f}, x_j = {float(xj):.6f}: row 1 {a1[0]*xj + a1[1]*xk == rhs1}, "
          f"row 2 slack {float(a2[0]*xj + a2[1]*xk - rhs2)}, x_k <= 1e6 {xk <= uk}; its optimum is x_k = {float(xk):.6f}")
    print(f"with x_k fixed at 0: row 1 says x_j = 1, row 2 says x_j >= 1 + 5e-5: infeasible by {float(rhs2 - rhs1)} "
          f"({float((rhs2 - rhs1) / TAU):.0f} times the feasibility tolerance)")
    dev = abs(r2) * (uk - lk)
    print(f"residual of row 2: {float(r2):.3e}; residual times the range of x_k: {float(dev):.3e} "
          f"(the removal tolerance of the row is {float(TAU)}): the check refuses the fixing")
    uk2 = F(100)
    print(f"the same pair with x_k in [0, 100]: residual times range {float(abs(r2) * uk2):.3e} <= {float(TAU)}: "
          f"fixed, and every point of the problem moves onto one that misses row 2 by at most that")

    # a family: near multiples with random residuals, random points of the box
    rng = random.Random(1504)
    by_range = {}
    for width in (1.0, 1e2, 1e4, 1e6, None):
        lost = total = checked_ok = refused = 0
        worst = F(0)
        for _ in range(1000):
            m = rng.randint(2, 4)
            lam0 = rng.choice([2.0, 0.5, 3.0, -7.0])
            colj = [rng.uniform(0.5, 4) * rng.choice([-1, 1]) for _ in range(m)]
            colk = [colj[0] * lam0] + [v * lam0 * (1 + rng.uniform(-9.5e-11, 9.5e-11)) for v in colj[1:]]
            lam = accepted(colj, colk)
            if lam is None:
                continue
            total += 1
            # k is fixed at its lower bound 0 (lam > 0) or its upper bound 0 (lam < 0); j free
            hi = F(width) if width is not None else F(10 ** 9)   # 'None': no bound; a far point at 1e9
            xk = hi * F(rng.randint(1, 8), 8) * (1 if lam > 0 else -1)
            res = [F(b) - F(lam) * F(a) for a, b in zip(colj, colk)]
            dev_at_point = max(abs(r) * abs(xk) for r in res)
            worst = max(worst, dev_at_point)
            if dev_at_point > TAU:
                lost += 1
            # the check: every |r_i| <= 4u|a_ik|, or |r_i| * range <= tau * min(1, max|a_i.|)
            rounded = all(abs(r) <= 4 * U * abs(F(b)) for r, b in zip(res, colk))
            if width is None:
                within = False
            else:
                within = all(abs(r) * F(width) <= TAU * min(F(1), max(abs(F(a)), abs(F(b))))
                             for r, a, b in zip(res, colj, colk))
            if rounded or within:
                checked_ok += 1
                assert dev_at_point <= TAU or rounded
            else:
                refused += 1
        by_range[width] = (total, lost, float(worst), checked_ok, refused)
    for width, (total, lost, worst, ok, refused) in by_range.items():
        label = "no bound (point at 1e9)" if width is None else f"range {width:g}"
        print(f"  {label}: {total} accepted near pairs; a row moved by more than the tolerance at a point of the box: "
              f"{lost} (worst {worst:.3e}); the check fixes {ok}, leaves {refused}")


def part4():
    print("\n== Part 4. A column times a factor in doubles: how far from a multiple ==")
    rng = random.Random(1505)
    for lam0 in (2.0, 0.5, 3.0, -7.0):
        worst = F(0)
        entries = exact = fused_zero_mismatch = lam_off = cols = 0
        worst_fused = 0.0
        for _ in range(20000):
            n = rng.randint(2, 6)
            col = [rng.uniform(0.5, 4) * 10.0 ** rng.randint(-3, 3) * rng.choice([-1, 1]) for _ in range(n)]
            mult = [lam0 * v for v in col]
            lam = mult[0] / col[0]
            cols += 1
            if lam != lam0:
                lam_off += 1
            for a, b in zip(col, mult):
                r = F(b) - F(lam) * F(a)
                units = abs(r) / (U * abs(F(b)))
                worst = max(worst, units)
                entries += 1
                if r == 0:
                    exact += 1
                fused = abs(fl(r))                     # a fused product rounds the exact residual once
                if (fused == 0) != (r == 0):
                    fused_zero_mismatch += 1
                if b != 0:
                    worst_fused = max(worst_fused, fused / (float(U) * abs(b)))
        print(f"factor {lam0}: {cols} columns, {entries} entries; the quotient of the first entries is not the factor in "
              f"{lam_off}; residual 0 in {exact}; worst residual {float(worst):.3f} rounding units of the entry "
              f"(as a fused double {worst_fused:.3f}); fused 0 where the residual is not, or the reverse: {fused_zero_mismatch}")


def part5():
    print("\n== Part 5. The classification in doubles ==")
    rng = random.Random(1506)

    def classify(cj, ck, lam):
        """In doubles: 'proportional', 'j' (j cheaper) or 'k' (k cheaper)."""
        prod = lam * cj
        if abs(ck - prod) <= 1e-10 * max(abs(ck), abs(prod)):
            return 'proportional'
        return 'k' if ck / lam < cj else 'j'

    planted_p = planted_d = wrong_p = wrong_d = 0
    for _ in range(40000):
        lam0 = rng.choice([2.0, 0.5, 3.0])
        a = rng.uniform(0.5, 4) * rng.choice([-1, 1])
        lam = (lam0 * a) / a
        cj = rng.uniform(-5, 5) if rng.random() < 0.9 else 0.0
        ck = lam0 * cj
        planted_p += 1
        if classify(cj, ck, lam) != 'proportional':
            wrong_p += 1
        ck = lam0 * cj + rng.uniform(0.2, 3)
        planted_d += 1
        if classify(cj, ck, lam) != 'j':
            wrong_d += 1
    print(f"planted proportional copies (c_k = fl(lam0*c_j)): {planted_p}, not classified proportional: {wrong_p}")
    print(f"planted dominated copies (c_k = fl(lam0*c_j) + surcharge in [0.2, 3]): {planted_d}, not 'j cheaper': {wrong_d}")
    # thin gaps: does the answer in doubles have the sign of the exact comparison?
    outside = sign_wrong = inside_band = inside_not_exact = 0
    for _ in range(200000):
        lam = rng.choice([2.0, 0.5, 3.0, -7.0, 1.0 / 3.0, -0.3]) * (1 + rng.uniform(-1e-3, 1e-3))
        cj = rng.uniform(-5, 5)
        gap = rng.choice([-1, 1]) * 10.0 ** rng.uniform(-13, -8)
        ck = lam * cj * (1 + gap)
        got = classify(cj, ck, lam)
        exact_k_cheaper = F(ck) / F(lam) < F(cj)
        exact_equal = F(ck) == F(lam) * F(cj)
        if got == 'proportional':
            inside_band += 1
            if not exact_equal:
                inside_not_exact += 1
        else:
            outside += 1
            if (got == 'k') != exact_k_cheaper or exact_equal:
                sign_wrong += 1
    print(f"costs with a relative gap between 1e-13 and 1e-8: classified dominated {outside}, of those with the wrong "
          f"column named: {sign_wrong}; classified proportional {inside_band}, of those not exactly proportional: {inside_not_exact}")
    # the comparison 'c_k/lam < c_j' in doubles against the exact one, without the band
    flips = n = 0
    for _ in range(200000):
        lam = rng.choice([3.0, -7.0, 1.0 / 3.0, -0.3, 0.1])
        cj = rng.uniform(-5, 5)
        ck = float(F(lam) * F(cj)) * (1 + rng.choice([-1, 0, 1]) * 2.0 ** -52 * rng.randint(0, 3))
        n += 1
        if (ck / lam < cj) != (F(ck) / F(lam) < F(cj)):
            flips += 1
    print(f"without the band, costs within 3 units in the last place of lam*c_j: 'c_k/lam < c_j' in doubles differs from "
          f"the exact comparison in {flips} of {n}")


def part6():
    print("\n== Part 6. A rounded multiple far out: what the residual test leaves open ==")
    a1j, a2j = 0.1, 1.0
    a1k, a2k = 3 * 0.1, 3.0
    lam = a1k / a1j
    r1 = F(a1k) - F(lam) * F(a1j)
    r2 = F(a2k) - F(lam) * F(a2j)
    print(f"columns ({a1j}, {a2j}) and ({a1k!r}, {a2k}): quotient of the first entries {lam!r}; residuals "
          f"{float(r1):.3e} ({float(abs(r1) / (U * abs(F(a1k)))):.2f} units) and {float(r2):.3e} "
          f"({float(abs(r2) / (U * abs(F(a2k)))):.2f} units): a rounded multiple")
    xk = F(10 ** 10)
    xj = -F(a2k) * xk / F(a2j)
    b1 = float(F(a1j) * xj + F(a1k) * xk)
    print(f"rows 0.1*x_j + {a1k!r}*x_k = {b1!r} and x_j + 3*x_k = 0: the point x_j = {float(xj)}, x_k = {float(xk)} "
          f"meets row 1 with the difference {float(F(a1j) * xj + F(a1k) * xk - F(b1))} and row 2 with {float(F(a2j) * xj + F(a2k) * xk)}")
    det = F(a1j) * F(a2k) - F(a1k) * F(a2j)
    print(f"the determinant of the two rows is {float(det):.3e}, not 0: it is the only point")
    print(f"with x_k fixed at 0: row 2 says x_j = 0, row 1 says x_j = {b1 / a1j:.4e}; row 1 at x_j = 0 is missed by {b1:.4e} "
          f"({b1 / float(TAU):.2f} times the feasibility tolerance)")
    moved = xj + F(lam) * xk
    print(f"the proof's moved point x_j = {float(moved):.4e}, x_k = 0 misses row 2 by {float(abs(F(a2j) * moved)):.3e} and row 1 by "
          f"{float(abs(F(a1j) * moved - F(b1))):.3e}")
    print(f"one unit in the last place of the largest term of row 1 at the point ({float(F(a1k) * xk):.1f}): {math.ulp(float(F(a1k) * xk)):.3e}")


if __name__ == "__main__":
    part1(); part2(); part3(); part4(); part5(); part6()
