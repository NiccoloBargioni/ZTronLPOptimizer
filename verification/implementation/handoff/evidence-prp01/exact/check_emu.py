import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
A = emu.A
random.seed(5)
bad = 0; tot = 0
vals = [0.3, 0.6, 1.0, -1.3, 2.9, -0.2, 0.7, 3.7, -3.7, 1e-3, 0.0625, 5.0, -0.9]
for it in range(400):
    n = random.randint(1, 4)
    a = [random.choice(vals) for _ in range(n)]
    integer = [random.random() < 0.3 for _ in range(n)]
    lo = [random.choice([-5.0, 0.0, 0.3, 1.1, -1.7, -math.inf]) for _ in range(n)]
    up = [l + random.choice([0.0, 0.5, 2.3, 10.0, math.inf]) for l in lo]
    up = [u if not math.isnan(u) else math.inf for u in up]
    for j in range(n):
        if integer[j]:
            lo[j] = math.ceil(lo[j]) if math.isfinite(lo[j]) else lo[j]
            up[j] = math.floor(up[j]) if math.isfinite(up[j]) else up[j]
            if up[j] < lo[j]: up[j] = lo[j]
    tau = random.choice([1e-7, 0.0, -0.5, -1e-7, 0.3, 1e-3])
    rl = random.choice([-math.inf, -1.0, 0.5, 2.9]); ru = rl + random.choice([0.0, 1.3, math.inf])
    lp = A.Problem.one_row(a, rl, ru, lo, up, [j for j in range(n) if integer[j]])
    p = A.Propagator(lp, A.Tolerances(tau, 1e-6), rule="second", activity="swift", allowance="running", rounding="swift")
    p.lower = list(lo); p.upper = list(up); p.activity = A.SwiftActivity(lp, lo, up)
    for e in [None] + list(range(n)):
        for side in (True, False):
            x = p.row_allowance(0, side, e); y = emu.E(a, integer, lo, up, tau, side, e)
            tot += 1
            if not (x == y or (math.isnan(x) and math.isnan(y))):
                bad += 1; print("E", a, lo, up, tau, e, side, x, y)
    for e in range(n):
        x = p.implied_bounds(0, e); y = emu.implied(a, integer, lo, up, rl, ru, tau, e)
        tot += 1
        if tuple(x) != tuple(y):
            bad += 1; print("I", a, lo, up, rl, ru, tau, e, x, y)
print("tot", tot, "bad", bad)
