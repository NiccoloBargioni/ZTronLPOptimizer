# Fuzz of the real chain Tableau.row -> shifted -> gomoryRow (through the Swift harness) against exact
# rational arithmetic. Every basic column has finite bounds here: the documented guarantee is what is tested.
#
# Checks, all exact:
#  (a) every shifted entry is within its `error` of the exact coefficient rho*a_j for the injected rho;
#      a column left out has the exact coefficient 0;
#  (b) valueError >= |xbar* - value| + sum_k |d*_k| * max|x_k| over the bounds (+ 2^-54 when the fraction rounds);
#  (c) every raised gamma >= gamma_exact(a*_j, f0) * (1 - 3*2^-53), and a dropped term has gamma_exact(a*) = 0;
#  (d) f0 is the fraction of `value` (within 2^-54 in (-0.5, 0));
#  (e) end to end: sum gamma_j t_j(x) >= 1 - valueError/room - 8 ulp at feasible integer points, among them
#      points built to be tight (x_B an integer reached by moving one continuous nonbasic column).
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import random
from fractions import Fraction as F
from lib import *

U = F(1, 2 ** 53)


def inverse(B):
    m = len(B)
    M = [[F(B[i][k]) for k in range(m)] + [F(int(i == k)) for k in range(m)] for i in range(m)]
    for k in range(m):
        p = next((i for i in range(k, m) if M[i][k] != 0), None)
        if p is None:
            return None
        M[k], M[p] = M[p], M[k]
        piv = M[k][k]
        M[k] = [v / piv for v in M[k]]
        for i in range(m):
            if i != k and M[i][k] != 0:
                f = M[i][k]
                M[i] = [a - f * b for a, b in zip(M[i], M[k])]
    return [row[m:] for row in M]


POOL = [0, 0, 0, 1, -1, 1, 2, 3, -2, 5, 0.5, 0.25, 1.5, 0.1, 0.3, 0.7, 1.1, -2.3, 1e3, 12345.678, 1 / 3]


def column(case, j):
    m, n = case["m"], case["n"]
    if j < n:
        return [F(case["A"][i][j]) for i in range(m)]
    return [F(-1) if i == j - n else F(0) for i in range(m)]


def gen(rng):
    m = rng.choice([1, 2, 2, 3])
    n = m + rng.choice([1, 2, 3, 4])
    A = [[rng.choice(POOL) if rng.random() < 0.8 else rng.uniform(-3, 3) for _ in range(n)] for _ in range(m)]
    integer = [1 if rng.random() < 0.6 else 0 for _ in range(n)]
    case = dict(m=m, n=n, A=A, integer=integer)
    for _ in range(50):
        basic = sorted(rng.sample(range(n + m), m))
        own = [j for j in basic if j < n]
        if not own:
            continue
        B = [[column(case, j)[i] for j in basic] for i in range(m)]
        Binv = inverse(B)
        if Binv is not None:
            break
    else:
        return None
    j = rng.choice(own)
    integer[j] = 1
    # every other basic structural column continuous, so that a point is integral once x_j is
    for k in basic:
        if k < n and k != j:
            integer[k] = 0
    status = [BASIC if k in basic else None for k in range(n + m)]
    xl, xu, rl, ru = [0.0] * n, [0.0] * n, [0.0] * m, [0.0] * m
    W = rng.choice([10.0, 100.0, 1e4, 1e6, 1e9])
    for k in range(n + m):
        lo_hi = None
        if status[k] == BASIC:
            lo_hi = (-W, W)
        elif k < n and integer[k]:
            lo = rng.choice([0.0, 0.0, -2.0, 1.0, 0.5, 100.0])
            lo_hi = (lo, lo + rng.choice([1.0, 2.0, 3.0, 10.0]))
        else:
            lo = rng.choice([0.0, 0.0, -1.5, 0.1, 2.25, 1000.0])
            lo_hi = (lo, lo + rng.choice([1.0, 2.5, 10.0, 1000.0]))
        if status[k] != BASIC:
            r = rng.random()
            if r < 0.08:
                lo_hi = (lo_hi[0], lo_hi[0]); status[k] = FIXED
            else:
                status[k] = AT_LOWER if r < 0.55 else AT_UPPER
                # the bound the status does not name is sometimes infinite
                if rng.random() < 0.2:
                    lo_hi = (lo_hi[0], INF) if status[k] == AT_LOWER else (-INF, lo_hi[1])
        if k < n:
            xl[k], xu[k] = lo_hi
        else:
            rl[k - n], ru[k - n] = lo_hi
    # the injected rows of the inverse: correctly rounded, or perturbed
    eps = rng.choice([0, 0, 1e-16, 1e-14, 1e-12, 1e-9, 1e-7, 1e-5])
    rho = []
    for r in range(m):
        row = []
        for i in range(m):
            v = float(Binv[r][i])
            if eps:
                v = v * (1 + eps * rng.uniform(-1, 1)) + (eps * rng.uniform(-1, 1) if rng.random() < 0.3 else 0)
            row.append(v)
        rho.append(row)
    case.update(xl=xl, xu=xu, rl=rl, ru=ru, status=status, rho=rho, j=j, x=[0.0] * n)
    case["_basic"], case["_Binv"], case["_eps"] = basic, Binv, eps
    # the point of the basis, in doubles (only the weights read it)
    z = solve(case, {k: bound_of(case, k) for k in range(n + m) if status[k] != BASIC})
    case["x"] = [float(v) for v in z[:n]]
    return case


def bound_of(case, k):
    n = case["n"]
    lo = (case["xl"] + case["rl"])[k]
    hi = (case["xu"] + case["ru"])[k]
    return F(hi) if case["status"][k] == AT_UPPER else F(lo)


def solve(case, nonbasic):
    """The exact point with the nonbasic columns of [A -I] at the given values: B z_B = -N z_N."""
    m, n = case["m"], case["n"]
    rhs = [F(0)] * m
    for k, v in nonbasic.items():
        col = column(case, k)
        for i in range(m):
            rhs[i] -= col[i] * v
    zB = [sum(case["_Binv"][r][i] * rhs[i] for i in range(m)) for r in range(m)]
    z = [None] * (n + m)
    for k, v in nonbasic.items():
        z[k] = v
    for r, k in enumerate(case["_basic"]):
        z[k] = zB[r]
    return z


def feasible(case, z):
    n, m = case["n"], case["m"]
    lo, hi = case["xl"] + case["rl"], case["xu"] + case["ru"]
    for k in range(n + m):
        if z[k] < F(lo[k]) if lo[k] != -INF else False:
            return False
        if z[k] > F(hi[k]) if hi[k] != INF else False:
            return False
    for k in range(n):
        if case["integer"][k] and z[k].denominator != 1:
            return False
    assert activity(case, z[:n]) == z[n:]
    return True


def gamma_exact(a, f0, is_integer):
    if is_integer:
        f = a - (a.numerator // a.denominator)
        return f / f0 if f <= f0 else (1 - f) / (1 - f0)
    return a / f0 if a >= 0 else -a / (1 - f0)


def check(case, res, rng, stats):
    m, n, j = case["m"], case["n"], case["j"]
    basic = case["_basic"]
    r = basic.index(j)
    rho = [F(v) for v in case["rho"][r]]
    lo, hi = case["xl"] + case["rl"], case["xu"] + case["ru"]
    exact_coef = {k: sum(rho[i] * column(case, k)[i] for i in range(m)) for k in range(n + m)}
    # the exact row error over the bounds
    miss = F(0)
    for pos, k in enumerate(basic):
        d = exact_coef[k] - (1 if pos == r else 0)
        miss += abs(d) * max(abs(F(lo[k])), abs(F(hi[k])))
    if res["row"] is None:
        stats["row nil"] += 1
        assert not (res["rowError"] < 0.5)
        assert F(res["rowError"]) >= miss or res["rowError"] != res["rowError"]
        return
    assert F(res["row"]["rowError"]) >= miss, ("rowError below the exact miss over the bounds", float(miss), res["row"]["rowError"])
    stats["rowError/exact miss"].append((res["row"]["rowError"], float(miss)))
    handed = {k for k, _, _ in res["row"]["structural"]} | {n + i for i, _ in res["row"]["logical"]}
    for k in range(n + m):
        if case["status"][k] != BASIC and k not in handed:
            assert exact_coef[k] == 0, ("a column left out is not an exact zero", k)
    for k, entry, err in res["row"]["structural"]:
        assert abs(F(entry) - exact_coef[k]) <= F(err), ("entry outside its bound", k)
    for i, entry in res["row"]["logical"]:
        assert F(entry) == exact_coef[n + i]
    sh = res["shift"]
    if sh is None:
        stats["shift nil"] += 1
        return
    # (b) the right-hand side
    xbar = -sum(exact_coef[k] * bound_of(case, k) for k in range(n + m) if case["status"][k] != BASIC)
    need = abs(xbar - F(sh["value"])) + miss
    assert F(sh["valueError"]) >= need, ("valueError too small", float(need), sh["valueError"])
    for e in sh["entries"]:
        k = e["column"]
        a_star = -exact_coef[k] if e["atUpper"] else exact_coef[k]
        assert abs(F(e["coefficient"]) - a_star) <= F(e["error"])
        e["_a"] = a_star
        if e["isInteger"]:
            assert (k < n and case["integer"][k]) or k >= n
            b = bound_of(case, k)
            assert b.denominator == 1
    cut = res["cut"]
    if cut is None:
        stats["cut nil"] += 1
        return
    stats["cut"] += 1
    f0 = F(cut["fraction"])
    v = F(sh["value"])
    frac = v - (v.numerator // v.denominator)
    extra = F(0)
    if -F(1, 2) < v < 0:
        extra = F(1, 2 ** 54)
        assert abs(f0 - frac) <= extra
    else:
        assert f0 == frac
    assert F(cut["valueError"]) >= need + extra
    room = min(f0, 1 - f0)
    assert F(cut["valueError"]) < room
    terms = {c: g for c, g, _ in cut["terms"]}
    for e in sh["entries"]:
        ge = gamma_exact(e["_a"], f0, e["isInteger"])
        if e["column"] not in terms:
            assert ge == 0 and e["error"] == 0, ("a term was dropped that is not zero", e)
            continue
        g = F(terms[e["column"]])
        assert g >= ge * (1 - 3 * U), ("raised gamma below the exact gamma by more than 3u", float(g), float(ge))
        if g < ge:
            stats["gamma below exact (within 3u)"] += 1
    stats["relaxation"].append(float(F(cut["valueError"]) / room))
    # (e) end to end
    rhs = cut_right_side(cut)
    nonbasic = [k for k in range(n + m) if case["status"][k] != BASIC]
    movable = [k for k in nonbasic if case["status"][k] != FIXED and not (k < n and case["integer"][k])]
    true_row = {k: sum(case["_Binv"][r][i] * column(case, k)[i] for i in range(m)) for k in nonbasic}

    def value_choices(k):
        l, h = lo[k], hi[k]
        if case["status"][k] == FIXED:
            return [F(l)]
        base = F(l) if case["status"][k] == AT_LOWER else F(h)
        sign = 1 if case["status"][k] == AT_LOWER else -1
        span = (F(h) - F(l)) if (l != -INF and h != INF) else F(50)
        if k < n and case["integer"][k]:
            import math as _m
            first = F(_m.ceil(base)) if sign == 1 else F(_m.floor(base))
            out = [first + sign * t for t in range(0, 4) if abs(first + sign * t - base) <= span]
            return out or [None]
        return [base, base, base + sign * span, base + sign * span * F(rng.randrange(0, 1 << 20), 1 << 20),
                base + sign * min(span, F(1, 1 << rng.randrange(1, 40)))]

    for _ in range(40):
        z_n = {}
        ok = True
        for k in nonbasic:
            c = rng.choice(value_choices(k))
            if c is None:
                ok = False
                break
            z_n[k] = c
        if not ok:
            continue
        candidates = [dict(z_n)]
        # tight points: move one continuous nonbasic column until x_j is an integer
        for c in movable:
            if true_row[c] == 0:
                continue
            rest = -sum(true_row[k] * z_n[k] for k in nonbasic if k != c)   # x_j + true_row[c]*z_c = rest
            base = rest - true_row[c] * z_n[c]
            for target in {F(base.numerator // base.denominator), F(-((-base.numerator) // base.denominator))}:
                zc = (rest - target) / true_row[c]
                trial = dict(z_n)
                trial[c] = zc
                candidates.append(trial)
        for trial in candidates:
            z = solve(case, trial)
            if not feasible(case, z):
                continue
            stats["points"] += 1
            lhs = cut_left_side(case, cut, z[:n])
            slack = lhs - (1 - F(cut["valueError"]) / room)
            stats["min slack over 1 - V/room"] = min(stats["min slack over 1 - V/room"], float(slack))
            if lhs < 1:
                stats["points below 1 (the relaxation is used)"] += 1
            assert lhs >= rhs, ("CUT VIOLATED beyond the allowance", float(lhs - rhs), case, cut)


def main():
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 2000
    rng = random.Random(seed)
    cases = []
    while len(cases) < count:
        c = gen(rng)
        if c is not None:
            cases.append(c)
    results = run(cases)
    from collections import defaultdict
    stats = defaultdict(int)
    stats["relaxation"] = []
    stats["rowError/exact miss"] = []
    stats["min slack over 1 - V/room"] = 1e9
    for case, res in zip(cases, results):
        check(case, res, rng, stats)
    rel = sorted(stats.pop("relaxation"))
    ratios = stats.pop("rowError/exact miss")
    print(dict(stats))
    if rel:
        print("relaxation V/room: median %.3e, max %.3e" % (rel[len(rel) // 2], rel[-1]))
    over = sorted(a / b for a, b in ratios if b > 0)
    if over:
        print("rowError / exact miss over the bounds: min %.3g median %.3g max %.3g (n=%d); exact miss 0 with rowError > 0: %d" % (
            over[0], over[len(over) // 2], over[-1], len(over), sum(1 for a, b in ratios if b == 0 and a > 0)))


main()
