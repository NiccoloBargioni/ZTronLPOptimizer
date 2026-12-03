# A small attaining column whose recomputed reduced cost is above ulp(1)*M (a threshold without
# the factor entries+1 would claim it), with short decimal data.
import random, itertools
ULP1 = 2.0 ** -52
best = None
vals = [0.1, 0.2, 0.3, 0.7, 1.1, 1.3, 1.7, 2.3, 3.3, 4.9, 7.0, 0.9, 0.6, 1.9]
rng = random.Random(1)
for _ in range(400000):
    n = rng.choice([2, 3])
    a = [rng.choice([-1, 1]) * rng.choice(vals) for _ in range(n)]
    y = [rng.choice([-1, 1]) * rng.choice(vals) for _ in range(n)]
    c = rng.choice([-1, 1]) * rng.choice(vals)
    i = rng.randrange(n)
    d0 = c
    for k in range(n):
        if k != i: d0 -= a[k] * y[k]
    if d0 == 0: continue
    y[i] = d0 / a[i]
    rc = c; mag = abs(c)
    for k in range(n):
        t = a[k] * y[k]; rc -= t; mag += abs(t)
    r = abs(rc) / (ULP1 * mag)
    if best is None or r > best[0]:
        best = (r, n, a, list(y), c, i, d0, rc, mag)
print("largest |d| / (ulp(1)*M): %.3f" % best[0])
print(best)
r, n, a, y, c, i, d0, rc, mag = best
print("threshold (n+1)*ulp*M = %.3e, |d| = %.3e, ratio to threshold %.3f" % ((n + 1) * ULP1 * mag, abs(rc), abs(rc) / ((n + 1) * ULP1 * mag)))
