"""Values of PropagationTests+SecondFindings.swift on the prototype (amended.py), the second build
(decisions SECOND_DECISIONS - {U}) against D-U (SECOND_DECISIONS), Swift mirror: activity swift,
allowance running, rounding swift. Also the largest admitted points (the rule in doubles) and the
old D-M sentence's bound for the demonstrations.

Run: python3 -I -B proto_values.py   (any directory)
"""
import math, sys
sys.path.insert(0, "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/precheck-prp01")
import amended as A

INF = math.inf
R = 1e4 * 2.0 ** -52
CONFIGS = {"v2 (no U)": A.SECOND_DECISIONS - {"U"}, "U": A.SECOND_DECISIONS}


def make(lp, tau, dec, allowance="running"):
    return A.Propagator(lp, A.Tolerances(tau, 1e-6), decisions=dec, activity="swift", allowance=allowance,
                        rounding="swift")


def drained(lp, tau, dec, allowance="running"):
    p = make(lp, tau, dec, allowance)
    while p.next_row() is not None:
        pass
    return p


def largest_admitted(lp, tau, point, k, lo, hi):
    """The largest double v in [lo, hi] with point[k] = v admitted (admitted at lo, rejected at hi),
    by bisection on the ordered doubles; checks monotonicity near the end."""
    import struct
    def key(x):
        return struct.unpack("<q", struct.pack("<d", x))[0]
    def val(q):
        return struct.unpack("<d", struct.pack("<q", q))[0]
    def ok(v):
        q = list(point); q[k] = v
        return A.admits(q, lp, tau)
    assert ok(lo) and not ok(hi), (lo, hi, ok(lo), ok(hi))
    a, b = key(lo), key(hi)            # both positive doubles or handle negatives
    assert lo >= 0 and hi >= 0 or (lo < 0 and hi < 0) or True
    # bisection on value space via floats ordered
    L, H = lo, hi
    for _ in range(3000):
        m = (L + H) / 2
        if m == L or m == H:
            break
        if ok(m):
            L = m
        else:
            H = m
    # step to exact neighbour
    while ok(math.nextafter(L, INF)):
        L = math.nextafter(L, INF)
    while not ok(L):
        L = math.nextafter(L, -INF)
    return L


def section(t):
    print("\n==== " + t)


# ---------------------------------------------------------------- (a) D-U defects
section("(a1) rowAllowance of 1e308*x + 1e308*y, x, y in [0, 1e-300], ru = 1e8")
lp = A.Problem.one_row([1e308, 1e308], -INF, 1e8, [0.0, 0.0], [1e-300, 1e-300])
for name, dec in CONFIGS.items():
    for tau in (0.0, -0.0):
        p = make(lp, tau, dec, allowance="onepass")
        vals = [(m, w, p.row_allowance(0, m, w)) for m in (True, False) for w in (None, 0, 1)]
        print(name, repr(tau), " ".join(f"[min={m} w={w}] {v!r}" for m, w, v in vals))

section("(a2) propagate 1e308*x + 1e308*y <= 1e8, x, y in [1e-300, 2e-300]")
lp = A.Problem.one_row([1e308, 1e308], -INF, 1e8, [1e-300, 1e-300], [2e-300, 2e-300])
for name, dec in CONFIGS.items():
    for tau in (0.0, -0.0):
        p = make(lp, tau, dec)
        v = p.propagate()
        print(name, repr(tau), v, "work", p.work, "bounds", p.lower, p.upper,
              "E", p.row_allowance(0, True, None), p.row_allowance(0, False, None))
for tau in (0.0, -0.0):
    lo = 1e-300 - (tau + R * 1e-300)
    hi = 2e-300 + (tau + R * 2e-300)
    print("tau", repr(tau), "column test passes for v in [", repr(lo), ",", repr(hi), "]")
    grid = [lo + (hi - lo) * i / 10 for i in range(11)] + [lo, hi, 1e-300, 2e-300]
    adm = sum(1 for x in grid for y in grid if A.admits([x, y], lp, tau))
    print("   grid admitted:", adm, "of", len(grid) ** 2, " detail at (lo, lo):", A.admits_detail([lo, lo], lp, tau))
    print("   below lo rejected by the column test:", A.admits_detail([math.nextafter(lo, -INF), lo], lp, tau))

section("(a3) drained tighten 1e308*x0 + 1e308*x1 <= 1, x0 in [0, inf), x1 in [0, 1e-300]")
lp = A.Problem.one_row([1e308, 1e308], -INF, 1.0, [0.0, 0.0], [INF, 1e-300])
for name, dec in CONFIGS.items():
    for tau in (0.0, -0.0, 1e-7):
        p = drained(lp, tau, dec)
        one = drained(lp, tau, dec, allowance="onepass").implied_bounds(0, 0)
        p.tighten(0)
        print(name, repr(tau), "bounds", p.lower, p.upper, "work", p.work, "queue", p.queue.rows,
              "one-pass implied x0", one)
for tau in (0.0, -0.0):
    big = largest_admitted(lp, tau, [0.0, 0.0], 0, 0.0, 1e-307)
    print("tau", repr(tau), "largest admitted x0 (x1 = 0):", repr(big), big.hex())
    # x1 smallest admitted value
    print("   x1 = -5e-324 admitted?", A.admits_detail([0.0, -5e-324], lp, tau))
    print("   (big, 0):", A.admits_detail([big, 0.0], lp, tau), " (big.nextUp, 0):",
          A.admits_detail([math.nextafter(big, INF), 0.0], lp, tau))
    print("   (big/2, 1e-300)?", A.admits_detail([0.0, 1e-300], lp, tau))

# ---------------------------------------------------------------- (b) demonstrations
section("(b) D-M's cost: running against one pass, the old sentence, the largest admitted x0")


def gamma(n):
    s = (n + 3) * 2.0 ** -53
    return s / (1 - s)


def demo(name, coef, xl, xu, ru, tau=1e-7, integer=(), low_others=None):
    lp = A.Problem.one_row(coef, -INF, ru, xl, xu, integer)
    n = len(coef)
    for cname, dec in CONFIGS.items():
        p = drained(lp, tau, dec)
        one = drained(lp, tau, dec, allowance="onepass").implied_bounds(0, 0)[1]
        e1 = p.row_allowance(0, True, 0)
        p.tighten(0)
        run = p.upper[0]
        print(f"{name} [{cname}] one-pass {one!r} running {run!r} excess {run - one!r} work {p.work}"
              f" bounds-others {p.lower[1:3]} {p.upper[1:3]} E'one {e1!r}")
    # old sentence (x units): ((3r+g)*2*ulp(H) + (1+3r+g)*|tau|*2*ulp(u + sum|a|)) / |a0|
    g = gamma(n)
    H = sum(abs(a) * abs(xl[j] if a > 0 else xu[j]) for j, a in enumerate(coef))
    u = min(1.0, max(abs(a) for a in coef))
    S = u + sum(abs(a) for j, a in enumerate(coef) if j not in integer)
    from fractions import Fraction as Fr
    oldq = ((Fr(3 * R) + Fr(g)) * 2 * Fr(max(math.ulp(H), 5e-324))
            + (1 + Fr(3 * R) + Fr(g)) * Fr(abs(tau)) * 2 * Fr(math.ulp(S))) / Fr(abs(coef[0]))
    old = float(oldq)
    print(f"   old sentence bound in x: {old!r}; excess/old = {float(Fr(run - one) / oldq):.4g}")
    if low_others is not None:
        pt = [0.0] + low_others
        lo = xl[0] - (tau + R * abs(xl[0])) if math.isfinite(xl[0]) else -1e300
        lo = max(lo, -1e300)
        # find a start that is admitted: the one-pass bound minus a little
        start = one - abs(one) * 1e-6 - 1e-300
        q = list(pt); q[0] = start
        if not A.admits(q, lp, tau):
            print("   start not admitted", A.admits_detail(q, lp, tau))
        else:
            big = largest_admitted(lp, tau, pt, 0, start, one + abs(one) * 1e-3 + 1e-300)
            print(f"   largest admitted x0 with the others at {low_others[0]!r}: {big!r}  (one-pass {one!r};"
                  f" kept by one-pass: {big <= one}, by running: {big <= run})")


k = 20
demo("DM-1", [1.0] * 21, [-1e19] + [1.0] * k, [INF] + [2.0] * k, 0.0, integer=tuple(range(1, 21)),
     low_others=[1.0] * k)
k = 200
demo("DM-1b", [1.0] * 201, [-1e18] + [1.0] * k, [INF] + [2.0] * k, 0.0, integer=tuple(range(1, 201)),
     low_others=[1.0] * k)
demo("DM-1t", [1e15] + [0.3] * 20, [0.0] * 21, [INF] * 21, 1.0, low_others=[-1e-7] * 20)
n = 1000
ylow = 0.01 - (1e-7 + R * 0.01)
print("C4R2-F1 smallest admitted y:", repr(ylow))
demo("C4R2-F1 magnitude", [1.0] * (n + 1), [-1e18] + [0.01] * n, [INF] + [1.0] * n, n * 0.01 + 5,
     low_others=[ylow] * n)
demo("C4R2-F1 tau", [1e20] + [0.01] * n, [0.0] * (n + 1), [INF] + [1.0] * n, 0.0, low_others=[-1e-7] * n)
print("n*0.01+5 =", repr(n * 0.01 + 5))
demo("DM-2", [5e-324], [1.0], [100.0], 0.0)
lp = A.Problem.one_row([5e-324], -INF, 0.0, [1.0], [100.0])
for x in (1.0 - (1e-7 + R), 1.0, 13.0, 100.0):
    print("   DM-2 admits", repr(x), A.admits_detail([x], lp, 1e-7))
demo("DM-2 ru=5e-323", [5e-324], [1.0], [100.0], 5e-323, low_others=[])
lp = A.Problem.one_row([5e-324], -INF, 5e-323, [1.0], [100.0])
for x in (10.0, 10.5, math.nextafter(10.5, INF), 11.0):
    print("   DM-2 ru=5e-323 admits", repr(x), A.admits_detail([x], lp, 1e-7))

section("(b) C4R2-F2 at tau = 1e-7: 1e308*x0 + 1e308*x1 <= 1")
lp = A.Problem.one_row([1e308, 1e308], -INF, 1.0, [0.0, 0.0], [INF, 1e-300])
big = largest_admitted(lp, 1e-7, [0.0, -1e-7], 0, 0.0, 1e-6)
print("largest admitted x0 (x1 = -1e-7):", repr(big), A.admits_detail([big, -1e-7], lp, 1e-7),
      A.admits_detail([math.nextafter(big, INF), -1e-7], lp, 1e-7))
print("x1 = -1e-7 - 1 ulp:", A.admits_detail([0.0, math.nextafter(-1e-7, -INF)], lp, 1e-7))

# ---------------------------------------------------------------- (c) control
section("(c) x - y = 0, x, y in [0, 1e6], tau = -1e-7")
lp = A.Problem.one_row([1.0, -1.0], 0.0, 0.0, [0.0, 0.0], [1e6, 1e6])
for name, dec in CONFIGS.items():
    p = make(lp, -1e-7, dec)
    print(name, p.propagate(), "work", p.work)
print("admits (1e5, 1e5):", A.admits_detail([1e5, 1e5], lp, -1e-7))
