# C(2): the recomputed reduced cost of a column that attains a forcing row's dual, against
# singletonClaim's threshold (entries + 1) * ulp(1) * (|c| + sum |a*y|).
import random, sys, math
ULP1 = 2.0 ** -52

def trial(rng, mode):
    n = rng.randint(1, 30)
    i = rng.randrange(n)
    if mode == "typical":
        a = [rng.choice([-1, 1]) * rng.uniform(0.1, 10) for _ in range(n)]
        y = [rng.choice([-1, 1]) * rng.uniform(0.1, 1000) for _ in range(n)]
        c = rng.choice([-1, 1]) * rng.uniform(1, 1000)
    elif mode == "wide":
        a = [rng.choice([-1, 1]) * 10.0 ** rng.uniform(-8, 8) for _ in range(n)]
        y = [rng.choice([-1, 1]) * 10.0 ** rng.uniform(-8, 8) for _ in range(n)]
        c = rng.choice([-1, 1]) * 10.0 ** rng.uniform(-8, 8)
    else:  # cancel: the other rows pay the cost almost exactly
        a = [rng.choice([-1, 1]) * rng.uniform(0.1, 10) for _ in range(n)]
        y = [rng.choice([-1, 1]) * rng.uniform(0.1, 1000) for _ in range(n)]
        s = 0.0
        for k in range(n):
            if k != i:
                s += a[k] * y[k]
        c = s * (1 + rng.choice([0, 1e-16, -1e-16, 3e-16, 1e-14, -1e-13, 1e-10]))
        a[i] = rng.choice([-1, 1]) * 10.0 ** rng.uniform(-10, 3)
    d0 = c
    for k in range(n):
        if k != i:
            d0 -= a[k] * y[k]
    y[i] = d0 / a[i]
    rc = c
    mag = abs(c)
    for k in range(n):
        t = a[k] * y[k]
        rc -= t
        mag += abs(t)
    thr = (n + 1) * ULP1 * mag
    return abs(rc), thr, n

for mode in ("typical", "wide", "cancel"):
    rng = random.Random(7)
    worst = 0.0; over = 0; nz = 0
    N = 400000
    for _ in range(N):
        rc, thr, n = trial(rng, mode)
        if rc != 0: nz += 1
        if thr > 0:
            worst = max(worst, rc / thr)
        if rc > thr: over += 1
    print(mode, "trials", N, "nonzero recomputed d:", nz, "above threshold:", over, "worst |d|/threshold: %.4f" % worst)
