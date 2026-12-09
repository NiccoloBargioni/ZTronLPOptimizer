import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu, emu_t
A = emu.A
random.seed(2)
bad = tot = 0
vals = [0.3, 0.6, 1.0, -1.3, 2.9, -0.2, 0.7, 3.7, -3.7, 0.1, -0.9]
for it in range(300):
    n = random.randint(1, 4)
    a = [random.choice(vals) for _ in range(n)]
    integer = [random.random() < 0.3 for _ in range(n)]
    lo = [random.choice([-5.0, 0.0, 0.3, 1.1, -1.7]) for _ in range(n)]
    up = [l + random.choice([0.5, 2.3, 10.0, math.inf]) for l in lo]
    for j in range(n):
        if integer[j]:
            lo[j] = math.ceil(lo[j]); up[j] = math.floor(up[j]) if math.isfinite(up[j]) else up[j]
    tau = random.choice([1e-7, 0.0, -0.5, 0.3])
    rl = random.choice([-math.inf, -1.0, 0.5, 2.9]); ru = rl + random.choice([0.0, 1.3, math.inf])
    lp = A.Problem.one_row(a, rl, ru, lo, up, [j for j in range(n) if integer[j]])
    p = A.Propagator(lp, A.Tolerances(tau, 1e-6), rule="second", activity="swift", allowance="running", rounding="swift")
    if p.lower != lo or p.upper != up: continue
    p.tighten(0)
    l2, u2, _ = emu_t.tighten(a, integer, lo, up, rl, ru, tau)
    tot += 1
    if p.lower != l2 or p.upper != u2:
        bad += 1; print(a, lo, up, rl, ru, tau, p.lower, p.upper, l2, u2)
print("tot", tot, "bad", bad)
