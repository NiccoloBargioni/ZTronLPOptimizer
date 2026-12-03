# B: rows that are forcing in exact arithmetic on the data (|d_true| <= rho and <= sigma, both exact)
# and what the code says of them, by family.
import random, sys
from fl import *


def dec(rng, lo, hi, digits=3):
    """A decimal number with `digits` significant digits and exponent in [lo, hi], as a double."""
    m = rng.randint(10 ** (digits - 1), 10 ** digits - 1)
    e = rng.randint(lo, hi)
    return float(F(m, 10 ** (digits - 1)) * F(10) ** e)


def family_mixed(rng, nfixed, bmax_exp, amin=-3, amax=2):
    na = rng.randint(2, 5)
    n = na + nfixed
    fixed = set(rng.sample(range(n), nfixed))
    a, xl, xu = [], [], []
    for j in range(n):
        c = rng.choice([-1, 1]) * dec(rng, amin, amax)
        if j in fixed:
            v = dec(rng, 0, bmax_exp - 1)
            lo = hi = v
        else:
            lo = 0.0 if rng.random() < 0.3 else dec(rng, 0, bmax_exp - 1)
            hi = lo + dec(rng, 0, 2)
        a.append(c); xl.append(lo); xu.append(hi)
    return a, xl, xu, sorted(fixed)


def family_knapsack(rng, nfixed, amax=10**6, binary=True, bmax=10**6):
    na = rng.randint(2, 8)
    n = na + nfixed
    fixed = set(rng.sample(range(n), nfixed))
    a, xl, xu = [], [], []
    for j in range(n):
        c = float(rng.randint(1, amax))
        if j in fixed:
            v = 1.0 if binary else float(rng.randint(1, bmax))
            lo = hi = v
        else:
            lo = 0.0 if binary else float(rng.randint(0, bmax))
            hi = 1.0 if binary else lo + rng.randint(1, 10)
        a.append(c); xl.append(lo); xu.append(hi)
    return a, xl, xu, sorted(fixed)


def family_pm1(rng, nfixed):
    na = rng.randint(2, 8)
    n = na + nfixed
    fixed = set(rng.sample(range(n), nfixed))
    a = [float(rng.choice([-1, 1])) for _ in range(n)]
    xl = [0.0] * n
    xu = [1.0] * n
    for j in fixed:
        v = float(rng.choice([0, 1]))
        xl[j] = xu[j] = v
    return a, xl, xu, sorted(fixed)


def run(name, make, count, seed0=0):
    st = dict(rows=0, healthy=0, taken=0, refused=0, by_first=0, by_sigma=0, by_E=0, by_seen_rho=0, by_p1=0,
              unhealthy_taken=0, exactE0=0)
    examples = {}
    for seed in range(seed0, seed0 + count):
        rng = random.Random(seed)
        a, xl, xu, fixed = make(rng)
        L = F(0)
        for j in range(len(a)):
            L += F(a[j]) * F(xl[j] if a[j] > 0 else xu[j])
        ru = float(L)
        row = Row(a, xl, xu, -INF, ru)
        for j in fixed:
            row.fix(j)
        st["rows"] += 1
        # exact allowances on the working state
        d_true = row.true_min() - row.true_ru()
        contrib = F(0)
        smallest = None
        for j, c in enumerate(row.a):
            if row.active[j] and c != 0:
                b = F(row.xl[j] if c > 0 else row.xu[j])
                contrib += abs(F(c) * b)
                s = abs(F(c)) * max(F(1), abs(b))
                smallest = s if smallest is None or s < smallest else smallest
        sigma = F(1, 10**12) * max(abs(row.true_ru()), contrib)
        rho = F(1, 10**10) * smallest
        healthy = abs(d_true) <= sigma and abs(d_true) <= rho
        why = {}
        side = row.forcing_side(why)
        if not healthy:
            if side is not None:
                st["unhealthy_taken"] += 1
            continue
        st["healthy"] += 1
        if row.ruR == 0 and row.mn.err == 0:
            st["exactE0"] += 1
        if side is not None:
            st["taken"] += 1
            continue
        st["refused"] += 1
        if not why["first"]:
            k = "by_first"
        elif why.get("p1"):
            k = "by_p1"
        elif not why["sigma_ok"]:
            k = "by_sigma"
        elif why["seen"] <= why["rho"]:
            k = "by_E"
        else:
            k = "by_seen_rho"
        st[k] += 1
        if k not in examples:
            examples[k] = (seed, a, xl, xu, fixed, ru, dict(why), float(d_true), float(sigma), float(rho), row.ruR, row.mn.err,
                           row.ru, row.mn.high, row.mn.low)
    print(name, st)
    for k, e in examples.items():
        print("  first example of", k, ": seed", e[0])
        print("    a =", e[1]); print("    xl =", e[2]); print("    xu =", e[3]); print("    fixed =", e[4], "model ru =", repr(e[5]))
        print("    why =", e[6])
        print("    d_true = %.3e  sigma_exact = %.3e  rho_exact = %.3e  ruRounding = %.3e  minFiniteError = %.3e" % e[7:12])
        print("    working ru = %r  L_high = %r  L_low = %r" % e[12:15])


if __name__ == "__main__":
    N = int(sys.argv[1]) if len(sys.argv) > 1 else 20000
    run("knapsack binaries, coefficients <= 1e6, 10 fixed at 1", lambda r: family_knapsack(r, 10), N)
    run("knapsack integers, coefficients <= 1e6, bounds <= 1e6, 10 fixed", lambda r: family_knapsack(r, 10, binary=False), N)
    run("0/+-1 over binaries, 10 fixed", lambda r: family_pm1(r, 10), N)
    for bexp in (1, 3, 6):
        for nf in (0, 1, 10):
            run("mixed a in 1e-3..1e3 (3 digits), bounds < 1e%d, %d fixed" % (bexp, nf), lambda r: family_mixed(r, nf, bexp), N)
