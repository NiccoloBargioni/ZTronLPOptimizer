"""Validity / choice / strength fuzz of Cut.clean against exact fractions.
usage: python3 -I fuzz.py MUT [N] [seed]"""
import sys, random, math, subprocess
from fractions import Fraction as F

MUT = int(sys.argv[1]) if len(sys.argv) > 1 else 0
N = int(sys.argv[2]) if len(sys.argv) > 2 else 20000
rng = random.Random(int(sys.argv[3]) if len(sys.argv) > 3 else 1)
INF = math.inf
FR = 2 / 1e6

def nd(v):  # nextDown
    return math.nextafter(v, -INF)

SPECIAL_BOUNDS = [0.0, -0.0, 1.0, -1.0, 10.0, -5.0, 1e300, -1e300, 1.7976931348623157e308, -1.7976931348623157e308,
                  5e-324, -5e-324, 1e-310, 2.0**-1022, 1e13, -1e13, 0.1, -0.1, 3.0, 1e6, -1e6]

def rbound():
    r = rng.random()
    if r < 0.3: return rng.choice(SPECIAL_BOUNDS)
    if r < 0.5: return rng.uniform(-100, 100)
    if r < 0.7: return float(rng.randint(-20, 20))
    return rng.choice([-1, 1]) * 10.0 ** rng.uniform(-320, 308)

def rcoef(scale):
    r = rng.random()
    if r < 0.1: return 0.0
    s = rng.choice([-1, 1])
    if r < 0.4: return s * scale * 10.0 ** rng.uniform(-18, 0)
    if r < 0.5: return s * scale * FR * rng.choice([1, 0.5, 0.999999, 1.000001, 1e-10])
    if r < 0.55: return s * nd(scale * FR) if scale * FR > 0 else s * 5e-324
    if r < 0.6: return s * scale * FR  # at the floor (approximately)
    return s * scale * rng.uniform(0.001, 1)

def gen():
    n = rng.randint(1, 4)
    scale = rng.choice([1.0, 1.0, 1.0, 1e-300, 1e300, 2.0**-1040, 5e-324 * 2**20, 1e200, 1e-200])
    a = [rcoef(scale) for _ in range(n)]
    if rng.random() < 0.7:
        a[rng.randrange(n)] = rng.choice([-1, 1]) * scale  # make sure there is a large one
    xl, xu, x = [], [], []
    for _ in range(n):
        r = rng.random()
        l, u = sorted([rbound(), rbound()])
        if r < 0.15: l = -INF
        elif r < 0.3: u = INF
        elif r < 0.33: l, u = -INF, INF
        elif r < 0.36: u = l
        elif r < 0.38: l = float('nan')
        elif r < 0.40: u = float('nan')
        elif r < 0.42: l, u = u, l   # inverted box
        xl.append(l); xu.append(u)
        rr = rng.random()
        lo = l if math.isfinite(l) else -1e6
        hi = u if math.isfinite(u) else 1e6
        if rr < 0.25: v = lo
        elif rr < 0.5: v = hi
        elif rr < 0.8: v = lo + rng.random() * (hi - lo) if math.isfinite(hi - lo) else rng.choice([lo, hi])
        elif rr < 0.9: v = rbound()
        else: v = rng.choice([float('nan'), INF, -INF, 0.0])
        if not math.isfinite(v) and rr < 0.8: v = 0.0
        x.append(v)
    r = rng.random()
    L = rng.choice([1.0, 0.0, -1.0, 10.0, 1e308, -1e308, 1e-300]) if r < 0.4 else rng.uniform(-1e3, 1e3) * rng.choice([1, scale])
    fam = rng.choice("kg")
    return fam, a, L, xl, xu, x

def sf(q):
    try: return float(q)
    except OverflowError: return math.inf if q > 0 else -math.inf

def fin(v): return isinstance(v, float) and math.isfinite(v)

def boxmin(c, l, u):
    """exact min of c*x over [l,u]; None for -inf"""
    if c == 0: return F(0)
    if c > 0: return F(l) * c if fin(l) else None
    return F(u) * c if fin(u) else None

def exact_best(a, L, newa, xl, xu):
    """max over lambda>=0 of lambda*L + sum min_box (newa - lambda a) x : the tightest valid rhs of newa.x
    over {box, a.x >= L}. Returns None for -inf. Returns 'empty' if the set is empty."""
    lambdas = {F(0), F(1)}
    for aj, bj in zip(a, newa):
        if aj != 0:
            q = F(bj) / F(aj)
            if q >= 0: lambdas.add(q)
    best = None
    for lam in lambdas:
        tot = lam * F(L)
        ok = True
        for aj, bj, l, u in zip(a, newa, xl, xu):
            m = boxmin(F(bj) - lam * F(aj), l, u)
            if m is None: ok = False; break
            tot += m
        if ok and (best is None or tot > best): best = tot
    return best

def empty_feasible(a, L, xl, xu):
    for l, u in zip(xl, xu):
        if fin(l) and fin(u) and l > u: return True
    # sup of a.x over box < L ?
    s = F(0)
    for aj, l, u in zip(a, xl, xu):
        m = boxmin(-F(aj), l, u)
        if m is None: return False
        s += -m
    return s < F(L)

def main():
    cases = [gen() for _ in range(N)]
    inp = "\n".join(f"{MUT} {fam} {len(a)} " + " ".join(repr(v) for v in a) + f" {L!r} " +
                    " ".join(repr(v) for v in xl) + " " + " ".join(repr(v) for v in xu) + " " +
                    " ".join(repr(v) for v in x) for fam, a, L, xl, xu, x in cases)
    out = subprocess.run(["./fuzz"], input=inp + "\n", capture_output=True, text=True, check=True).stdout.splitlines()
    stats = dict(total=0, returned=0, invalid=0, below_floor=0, choice_diff=0, cert_fail_but_valid=0,
                 needless_ulp=0, raise_dir=0, exact_ok=0, coef_bad=0, raised=0, dropped=0)
    examples = []
    for (fam, a, L, xl, xu, x), line in zip(cases, out):
        stats['total'] += 1
        if line == "nil": continue
        vals = [float(v) for v in line.split()]
        Lp, newa = vals[0], vals[1:]
        stats['returned'] += 1
        # validity
        if empty_feasible(a, L, xl, xu):
            continue
        best = exact_best(a, L, newa, xl, xu)
        if best is None or F(Lp) > best:
            stats['invalid'] += 1
            if len(examples) < 6: examples.append(("INVALID", fam, a, L, xl, xu, x, line, None if best is None else sf(best)))
            continue
        # spread / floor: only part 1 (before relaxation lower doesn't matter)
        largest = max(abs(v) for v in a)
        floor = float(F(FR) * F(largest))
        nz = [abs(v) for v in newa if v != 0]
        if any(v < floor for v in nz): stats['below_floor'] += 1
        if max(nz) != largest: stats['coef_bad'] += 1
        # strength for the knapsack family (no relaxation): certificate rhs L + sum shift
        if fam == 'k':
            cert = F(L); okc = True
            for aj, bj, l, u in zip(a, newa, xl, xu):
                if bj == aj: continue
                if bj > aj:
                    if not fin(l): okc = False; break
                    cert += (F(bj) - F(aj)) * F(l)
                else:
                    if not fin(u): okc = False; break
                    cert += (F(bj) - F(aj)) * F(u)
            if okc:
                if F(Lp) > cert: stats['cert_fail_but_valid'] += 1
                else:
                    # best double <= cert
                    c = float(cert) if abs(cert) < F(1.7976931348623157e308) else None
                    if c is not None:
                        bd = c if F(c) <= cert else nd(c)
                        if Lp == bd: stats['exact_ok'] += 1
                        elif Lp < bd: stats['needless_ulp'] += 1
        # choice check vs exact costs
        for aj, bj, l, u, xj in zip(a, newa, xl, xu, x):
            if aj == 0 or abs(aj) >= floor: continue
            dropAt, raiseAt = (u, l) if aj > 0 else (l, u)
            if bj == 0: stats['dropped'] += 1
            else: stats['raised'] += 1
            if not (fin(dropAt) and fin(raiseAt) and fin(xj)): continue
            dc = abs(F(aj)) * ((F(dropAt) - F(xj)) if aj > 0 else (F(xj) - F(dropAt)))
            rc = (F(floor) - abs(F(aj))) * ((F(xj) - F(raiseAt)) if aj > 0 else (F(raiseAt) - F(xj)))
            exp_drop = not (rc < dc)
            if exp_drop != (bj == 0):
                stats['choice_diff'] += 1
                fdc = abs(aj) * ((dropAt - xj) if aj > 0 else (xj - dropAt))
                frc = (floor - abs(aj)) * ((xj - raiseAt) if aj > 0 else (raiseAt - xj))
                if fdc != frc and math.isfinite(fdc) and math.isfinite(frc) and fdc != 0 and frc != 0:
                    stats['choice_diff_real'] = stats.get('choice_diff_real', 0) + 1
                    examples.append(("REALCHOICE", aj, l, u, xj, fdc, frc, bj))
                if len(examples) < 12: examples.append(("CHOICE", aj, l, u, xj, sf(dc), sf(rc), bj))
    print(stats)
    for e in examples: print(e)

main()
