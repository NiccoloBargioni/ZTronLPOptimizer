# Of the rows taken though |d_true| > sigma or > rho (exact): which measure, and by how much.
import random
from fl import *
from b_refuse import family_mixed

def run(nf, bexp, N=20000):
    over_rho = over_sigma = 0
    worst_sigma = F(0); worst_E = F(0)
    ex = None
    for seed in range(N):
        rng = random.Random(seed)
        a, xl, xu, fixed = family_mixed(rng, nf, bexp)
        L = F(0)
        for j in range(len(a)):
            L += F(a[j]) * F(xl[j] if a[j] > 0 else xu[j])
        row = Row(a, xl, xu, -INF, float(L))
        for j in fixed: row.fix(j)
        why = {}
        if row.forcing_side(why) is None: continue
        d = abs(row.true_min() - row.true_ru())
        contrib = F(0); smallest = None
        for j, c in enumerate(row.a):
            if row.active[j] and c != 0:
                b = F(row.xl[j] if c > 0 else row.xu[j])
                contrib += abs(F(c) * b)
                s = abs(F(c)) * max(F(1), abs(b))
                smallest = s if smallest is None or s < smallest else smallest
        sigma = F(1, 10**12) * max(abs(row.true_ru()), contrib)
        rho = F(1, 10**10) * smallest
        if d > rho: over_rho += 1
        if d > sigma:
            over_sigma += 1
            r = d / sigma
            if r > worst_sigma:
                worst_sigma = r; ex = (seed, float(d), float(sigma), float(rho), why["seen"], why["unseen"])
            # the excess over sigma must be within E
            assert d - sigma <= F(why["unseen"]) * (1 + F(1, 10**12)) + F(why["sigma"]) * F(1, 10**12), (seed, float(d - sigma), why)
    print("fixed", nf, "bounds<1e%d" % bexp, "taken with |d_true|>rho:", over_rho, " >sigma:", over_sigma, "worst d/sigma %.3f" % float(worst_sigma), ex)

for nf in (1, 10):
    for bexp in (1, 3, 6):
        run(nf, bexp)
