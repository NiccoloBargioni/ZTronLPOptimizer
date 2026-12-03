# Prototype of "the row keeps its basic terms", in exact arithmetic.
# The row is the combination rho^T [A -I] (x, s) = 0, exact for any rho. Every column with a
# nonzero entry is shifted from a finite bound (t >= 0); the Gomory formula is applied to all
# of them; a term below the dynamism floor is dropped against its range or raised to the floor.
from fractions import Fraction as F
import math
INF = math.inf
MAX_DYNAMISM = 10**6

def fract(v): return v - math.floor(v)

def gomory(model, rho, basic_row_col, lp_point, label):
    A, xl, xu, rl, ru, integer, status = (model[k] for k in ("A", "xl", "xu", "rl", "ru", "integer", "status"))
    m, n = len(A), len(xl)
    rho_x = [F(r) for r in rho]
    # exact entries of the combination, structural then logical
    alpha = [sum(rho_x[i] * F(A[i][j]) for i in range(m)) for j in range(n)] + [-rho_x[i] for i in range(m)]
    lower = [F(v) if math.isfinite(v) else None for v in list(xl) + list(rl)]
    upper = [F(v) if math.isfinite(v) else None for v in list(xu) + list(ru)]
    activity = [sum(F(A[i][j]) * F(lp_point[j]) for j in range(n)) for i in range(m)]
    value = [F(v) for v in lp_point] + activity
    is_int = list(integer) + [False] * m
    terms, beta = [], F(0)
    for j in range(n + m):
        a = alpha[j]
        if a == 0: continue
        st = status[j]
        if st == "fixed":
            beta -= a * lower[j]; continue
        if st == "lower": bound, sign = lower[j], 1
        elif st == "upper": bound, sign = upper[j], -1
        else:  # basic: the finite bound nearer to the point, ties to lower
            cands = [(abs(value[j] - b), k, b, s) for k, (b, s) in enumerate(((lower[j], 1), (upper[j], -1))) if b is not None]
            if not cands: return print(label, "-> no cut: a free column with an entry"), None
            _, _, bound, sign = min(cands)
        if bound is None: return print(label, "-> no cut: status names an infinite bound"), None
        beta -= a * bound
        rng = (upper[j] - lower[j]) if lower[j] is not None and upper[j] is not None else None
        tstar = sign * (value[j] - bound)
        terms.append(dict(col=j, a=sign * a, bound=bound, sign=sign, integer=is_int[j] and bound.denominator == 1,
                          range=rng, tstar=tstar, basic=(st == "basic")))
    f0 = fract(beta)
    for t in terms:
        a = t["a"]
        if t["integer"]:
            f = fract(a)
            t["gamma"] = f / f0 if f <= f0 else (1 - f) / (1 - f0)
        else:
            t["gamma"] = a / f0 if a >= 0 else -a / (1 - f0)
    terms = [t for t in terms if t["gamma"] != 0]
    gmax = max(t["gamma"] for t in terms)
    floor = 2 * gmax / MAX_DYNAMISM
    dropped = F(0)
    kept = []
    for t in terms:
        if t["gamma"] >= floor: kept.append(t); continue
        cost_raise = (floor - t["gamma"]) * t["tstar"]
        cost_drop = t["gamma"] * (t["range"] - t["tstar"]) if t["range"] is not None else None
        if cost_drop is not None and cost_drop < cost_raise:
            dropped += t["gamma"] * t["range"]; t["how"] = "dropped (rhs -%.6g)" % float(t["gamma"] * t["range"])
        else:
            t["raised_from"] = t["gamma"]; t["gamma"] = floor; t["how"] = "raised"; kept.append(t)
    print(label)
    print("   beta = %.12g, f0 = %.12g" % (float(beta), float(f0)))
    print("   floor = %.6g" % float(floor))
    for t in terms:
        print("   col %d %s%s gamma %.6g  t* %.6g  %s" % (t["col"], "basic " if t["basic"] else "", "int" if t["integer"] else "cont",
              float(t.get("raised_from", t["gamma"])), float(t["tstar"]), t.get("how", "")))
    lhs_star = sum(t["gamma"] * t["tstar"] for t in kept)
    print("   cut: sum gamma t >= 1 - %.6g ; at the LP point the left side is %.6g (violation %.9g)" % (float(dropped), float(lhs_star), float(1 - dropped - lhs_star)))
    def lhs(x):
        s = [sum(F(A[i][j]) * F(x[j]) for j in range(n)) for i in range(m)]
        v = [F(c) for c in x] + s
        return sum(t["gamma"] * t["sign"] * (v[t["col"]] - t["bound"]) for t in kept)
    return lhs, 1 - dropped

third = 1.0 / 3.0
def healthy(W, extra=None):
    A = [[1, 1, 0.25, 0, 1], [0, 3, 0, -1, 0]]
    xl = [0, -W, 0, 0, 0]; xu = [10, W, 10, 1e9, 10]; integer = [True, False, True, False, False]
    status = ["basic", "basic", "lower", "lower", "lower"]
    if extra:
        for i in range(2): A[i].append(extra["col"][i])
        xl.append(0); xu.append(INF); integer.append(extra["integer"]); status.append("lower")
    return dict(A=A, xl=xl, xu=xu, rl=[2.5, 0], ru=[2.5, 0], integer=integer, status=status + ["fixed", "fixed"])

# 1. Defect: inverse off by 1e-12
defect = dict(A=[[1, 0, 0.25, 1], [0, 1, 0, 1e6]], xl=[0, -1e6, 0, 0], xu=[10, 1e6, 10, 10], rl=[2.5, 0], ru=[2.5, 0],
              integer=[True, False, True, False], status=["basic", "basic", "lower", "lower", "fixed", "fixed"])
res = gomory(defect, [1.0, -1e-12], 0, [2.5, 0, 0, 0], "1. Defect (solve off by 1e-12)")
lhs, rhs = res
worst = None
for x0 in range(0, 11):
    for x2 in range(0, 11):
        x3 = F(5, 2) - x0 - F(x2, 4)
        if 0 <= x3 <= 10:
            x1 = -10**6 * x3
            if -10**6 <= x1 <= 10**6:
                slack = lhs([x0, x1, x2, x3]) - rhs
                worst = slack if worst is None else min(worst, slack)
print("   feasible integer points: smallest (left side - right side) = %.6g ; at (2, -500000, 0, 0.5): %.6g" % (float(worst), float(lhs([2, -500000, 0, F(1, 2)]) - rhs)))

# 2. Healthy, bounds 1e9 and 1e15
for W in (1e9, 1e15):
    res = gomory(healthy(W), [1.0, -third], 0, [2.5, 0, 0, 0, 0], "2. Healthy, x1 in [-%g, %g]" % (W, W))
    lhs, rhs = res
    worst = None
    for x0 in range(0, 11):
        for x2 in range(0, 11):
            for x4q in range(0, 41):
                for x1 in (F(-int(W)), F(-1), F(0), F(1, 3), F(1), F(int(W))):
                    x4 = F(x4q, 4); x3 = 3 * x1
                    if x0 + x1 + F(x2, 4) + x4 == F(5, 2) and 0 <= x3 <= 10**9:
                        slack = lhs([x0, x1, x2, x3, x4]) - rhs
                        worst = slack if worst is None else min(worst, slack)
    # x1 is continuous: also solve for x1 from row 0 with x4 on the grid
    for x0 in range(0, 11):
        for x2 in range(0, 11):
            for x4q in range(0, 41):
                x4 = F(x4q, 4); x1 = F(5, 2) - x0 - F(x2, 4) - x4; x3 = 3 * x1
                if -W <= x1 <= W and 0 <= x3 <= 10**9:
                    slack = lhs([x0, x1, x2, x3, x4]) - rhs
                    worst = slack if worst is None else min(worst, slack)
    print("   feasible integer points: smallest (left side - right side) = %.6g" % float(worst))

# 3. The gap of the review: x1 in [0, +inf) basic, K = 2^32 and 2^40
for e in (32, 40):
    K = 2.0 ** e
    c = 1 - third * K
    assert F(c) == 1 - F(third) * F(K)
    gap = dict(A=[[1, 1, 0.25, c], [0, 3, 0, -K]], xl=[0, 0, 0, 0], xu=[10, INF, 10, 10], rl=[2.5, 0], ru=[2.5, 0],
               integer=[True, False, True, False], status=["basic", "basic", "lower", "lower", "fixed", "fixed"])
    res = gomory(gap, [1.0, -third], 0, [2.5, 0, 0, 0], "3. Basic column without an upper bound, K = 2^%d" % e)
    lhs, rhs = res
    worst = None
    for x0 in range(0, 11):
        for x2 in range(0, 11):
            # row 0: x0 + x1 + x2/4 + c x3 = 2.5 and x1 = K x3 / 3  ->  x3 (K/3 + c) = 2.5 - x0 - x2/4
            x3 = (F(5, 2) - x0 - F(x2, 4)) / (F(K) / 3 + F(c)); x1 = F(K) * x3 / 3
            if 0 <= x3 <= 10 and x1 >= 0:
                slack = lhs([x0, x1, x2, x3]) - rhs
                worst = slack if worst is None else min(worst, slack)
    print("   feasible integer points: smallest (left side - right side) = %.6g" % float(worst))

# 4. A noise term on a nonbasic column without a far bound
for extra, name in (({"col": (1, 3), "integer": False}, "continuous column (1, 3)"), ({"col": (0, 3), "integer": True}, "integer column (0, 3)")):
    gomory(healthy(1e9, extra), [1.0, -third], 0, [2.5, 0, 0, 0, 0, 0], "4. Healthy plus a nonbasic " + name + " in [0, +inf)")

# 5. A basic column with an infinite range away from its bound: can only be raised, and it costs
for xstar1, lab in ((0, "at its bound"), (30, "30 above its bound")):
    K = 2.0 ** 32; c = 1 - third * K
    # shift the model so that x1 = xstar1 at the LP point: lower bound of x1 is 0, x3 nonbasic at lower bound b3 with K*b3/3 = xstar1
    b3 = F(3 * xstar1) / F(K)
    b3f = float(b3); assert F(b3f) == b3
    gap = dict(A=[[1, 1, 0.25, c], [0, 3, 0, -K]], xl=[0, 0, 0, b3f], xu=[10, INF, 10, 10], rl=[2.5 + xstar1 + c * b3f, 0], ru=[2.5 + xstar1 + c * b3f, 0],
               integer=[True, False, True, False], status=["basic", "basic", "lower", "lower", "fixed", "fixed"])
    r0 = F(gap["rl"][0])
    x0 = r0 - xstar1 - F(c) * b3
    gomory(gap, [1.0, -third], 0, [float(x0), xstar1, 0, b3f], "5. Basic column in [0, +inf) " + lab + " (x0* = %.12g)" % float(x0))

# 6. A basic free continuous column with an entry that is not zero: refused
free = healthy(1e9); free["xl"][1] = -INF; free["xu"][1] = INF
gomory(free, [1.0, -third], 0, [2.5, 0, 0, 0, 0], "6. Healthy with x1 free")
free2 = healthy(1e9); free2["xl"][1] = -INF; free2["xu"][1] = INF
gomory(free2, [1.0, -0.25], 0, [2.5, 0, 0, 0, 0], "6b. x1 free, rho = (1, -0.25) for rows scaled so that the entry is exact?")
