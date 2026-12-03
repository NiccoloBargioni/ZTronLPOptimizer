# B: is a row that forcingSide accepts within rho of its bound in exact arithmetic on the data
# (working column bounds as they are, the model's row bound less the exact substituted products)?
import random, sys
from fl import *


def rnd_mag(rng, lo, hi):
    return rng.uniform(1, 10) * 10.0 ** rng.randint(lo, hi)


def gen(rng, scale):
    na = rng.randint(2, 6)
    nf = rng.randint(0, 10)
    n = na + nf
    fixed = set(rng.sample(range(n), nf))
    a, xl, xu = [], [], []
    for j in range(n):
        if scale == "wide":
            c = rng.choice([-1, 1]) * rnd_mag(rng, -6, 6)
        elif scale == "dd":
            c = rng.choice([-1, 1]) * 2.0 ** rng.randint(-60, 50) * (1 + rng.choice([0, 0, 2.0**-52, rng.random()]))
        else:
            c = rng.choice([-1, 1]) * rnd_mag(rng, -3, 2)
        if j in fixed:
            v = rng.choice([-1, 1]) * rnd_mag(rng, -2, 5)
            lo = hi = v
        else:
            r = rng.random()
            if scale == "dd":
                lo = float(rng.choice([0, 1, -5, 1, 3])) if r < 0.7 else rng.uniform(-4, 4)
            else:
                lo = 0.0 if r < 0.3 else rng.choice([-1, 1]) * rnd_mag(rng, -2, 5)
            hi = lo + rnd_mag(rng, -1, 3)
        a.append(c); xl.append(lo); xu.append(hi)
    # exact minimum over everything, fixed included
    L = F(0)
    for j in range(n):
        L += F(a[j]) * F(xl[j] if a[j] > 0 else xu[j])
    t = rng.random()
    ru = float(L)
    if t < 0.4:
        pass
    elif t < 0.7:
        for _ in range(rng.randint(1, 3)):
            ru = up(ru) if rng.random() < 0.5 else down(ru)
    elif t < 0.9:
        ru = ru * (1 + rng.choice([-1, 1]) * 10.0 ** rng.uniform(-16, -10))
    else:
        ru = ru + rng.choice([-1, 1]) * 10.0 ** rng.uniform(-30, -8)
    return a, xl, xu, ru, sorted(fixed)


def main(seed0, count, scale):
    st = dict(rows=0, forcing=0, unsound_rho=0, unsound_reach=0, over_sigma=0, mutant_diff=0)
    worst = F(0)
    for seed in range(seed0, seed0 + count):
        rng = random.Random(seed)
        a, xl, xu, ru, fixed = gen(rng, scale)
        row = Row(a, xl, xu, -INF, ru)
        for j in fixed:
            row.fix(j)
        st["rows"] += 1
        why = {}
        side = row.forcing_side(why)
        if side != row.forcing_side(mutant=True):
            st["mutant_diff"] += 1
            print("MUTANT differs: seed", seed, why)
        if side is None:
            continue
        st["forcing"] += 1
        d_true = row.true_min() - row.true_ru()
        if abs(d_true) > F(why["rho"]):
            st["unsound_rho"] += 1
            print("UNSOUND rho: seed", seed, float(d_true), why)
        if abs(d_true) > F(why["reach"]):
            st["unsound_reach"] += 1
            ratio = abs(d_true) / F(why["reach"]) - 1 if why["reach"] else None
            worst = max(worst, ratio) if ratio is not None else worst
            if st["unsound_reach"] <= 5:
                print("beyond reach: seed", seed, float(d_true), why, "excess ratio", float(ratio) if ratio is not None else None)
        if abs(d_true) > F(why["sigma"]):
            st["over_sigma"] += 1
    print(scale, st, "worst reach excess ratio", float(worst))


if __name__ == "__main__":
    main(int(sys.argv[1]), int(sys.argv[2]), sys.argv[3])
