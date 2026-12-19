import sys, random, itertools
sys.path.insert(0, '/private/tmp/claude-501/s/600476338267/scratchpad/review/group/scratch')
from mir import *

def rnd_coef(rng, mode):
    s = rng.choice([1, -1])
    if mode == 0: return s * rng.randint(1, 95) / 10
    if mode == 1: return s * 10 ** rng.uniform(-3, 3)
    if mode == 2: return s * 10 ** rng.uniform(-9, 9)
    return s * rng.choice([0.1, 0.3, 1/3, 0.7, 1.9, 2.25, 1e-7, 3e6, 1.0, 2.0, 0.5])

def make(rng, mode):
    ni = rng.randint(1, 3); nc = rng.randint(0, 3)
    xl, xu, isint, vubrows, vubs = [], [], [], {}, {}
    cols, coefs = [], []
    for j in range(ni):
        isint.append(True)
        kind = rng.randint(0, 4)
        if kind == 0:  # binary
            xl.append(0.0); xu.append(1.0)
        else:
            lo = rng.randint(-3, 3); span = rng.randint(1, 3)
            dl = rng.choice([0, 0, 0, 0.25, 1e-9, -1e-9]); du = rng.choice([0, 0, 0, -0.25, 1e-9, -1e-9])
            xl.append(lo + dl); xu.append(lo + span + du)
            if kind == 4 and rng.random() < 0.3:
                if rng.random() < 0.5: xu[-1] = inf
                else: xl[-1] = -inf
    binaries = [j for j in range(ni) if xl[j] == 0.0 and xu[j] == 1.0]
    for j in range(ni, ni + nc):
        isint.append(False)
        kind = rng.randint(0, 5)
        lo = rng.choice([0.0, 0.0, rng.uniform(-5, 5), -rng.random()]); span = rng.uniform(0.5, 6)
        if kind <= 1: xl.append(lo); xu.append(lo + span)
        elif kind == 2: xl.append(lo); xu.append(inf)
        elif kind == 3: xl.append(-inf); xu.append(lo)
        else:
            # variable upper bound on a binary (shared or own)
            if not binaries or rng.random() < 0.3:
                # add a new binary at the end later; simpler: reuse none -> plain bounded
                xl.append(lo); xu.append(lo + span); continue
            b = rng.choice(binaries)
            ax = abs(rnd_coef(rng, mode)); ay = -abs(rnd_coef(rng, mode))
            if rng.random() < 0.5: ax, ay = 1.0, -float(rng.randint(1, 9))
            u = quotient_upward(abs(ay), abs(ax))
            if not (math.isfinite(u) and u > 0):
                xl.append(lo); xu.append(lo + span); continue
            xl.append(rng.choice([0.0, 0.0, 0.0, -1.0, -inf])); xu.append(rng.choice([inf, inf, u, u / 2]))
            vubrows[j] = (ax, ay, b); vubs[j] = (b, u)
    n = ni + nc
    for j in range(n):
        if rng.random() < 0.85:
            cols.append(j); coefs.append(rnd_coef(rng, mode))
    if not cols: cols, coefs = [0], [rnd_coef(rng, mode)]
    lp = dict(xl=xl, xu=xu, int=isint)
    # the point
    x = []
    for j in range(n):
        if not math.isfinite(xl[j]) and not math.isfinite(xu[j]): lo, hi = -2.0, 2.0
        else:
            lo = xl[j] if math.isfinite(xl[j]) else xu[j] - 4
            hi = xu[j] if math.isfinite(xu[j]) else lo + 4
        if isint[j]: x.append(lo + (hi - lo) * rng.choice([rng.random(), rng.random(), 0.0, 1.0, 0.5]))
        else: x.append(rng.choice([lo, hi, lo + (hi - lo) * rng.random()]))
    for j, (b, u) in vubs.items():
        if rng.random() < 0.7: x[j] = u * x[b]
    act = sum(coefs[t] * x[j] for t, j in enumerate(cols))
    rhs = act + rng.choice([0.0, 0.0, rng.uniform(-1, 1), 1e-9, -abs(act) * 0.1])
    if mode == 3: rhs = float(round(rhs * 20) / 20)
    return lp, vubs, vubrows, (cols, coefs, rhs), x

def check(lp, vubrows, base, cut):
    """Largest exact violation of the cut at a vertex of the problem's continuous part, over
    integer assignments.  Returns (violation, point) with violation a Fraction, or None."""
    n = len(lp['xl'])
    ints = [j for j in range(n) if lp['int'][j]]
    conts = [j for j in range(n) if not lp['int'][j]]
    a = {j: F(c) for j, c in zip(base[0], base[1])}
    c = {j: F(v) for j, v in zip(cut[0], cut[1])}
    brhs, crhs = F(base[2]), F(cut[2])
    ranges = []
    for j in ints:
        lo, hi = lp['xl'][j], lp['xu'][j]
        if math.isfinite(lo) and math.isfinite(hi): ranges.append(range(math.ceil(lo), math.floor(hi) + 1))
        elif math.isfinite(lo): ranges.append(range(math.ceil(lo), math.ceil(lo) + 5))
        else: ranges.append(range(math.floor(hi) - 4, math.floor(hi) + 1))
    worst = None
    for vals in itertools.product(*ranges):
        pt = dict(zip(ints, map(F, vals)))
        bounds = {}
        ok = True
        for j in conts:
            lo = F(lp['xl'][j]) if math.isfinite(lp['xl'][j]) else None
            hi = F(lp['xu'][j]) if math.isfinite(lp['xu'][j]) else None
            if j in vubrows:
                ax, ay, b = vubrows[j]
                lim = F(-ay) / F(ax) * pt[b]
                hi = lim if hi is None else min(hi, lim)
            if lo is not None and hi is not None and lo > hi: ok = False
            bounds[j] = (lo, hi)
        if not ok: continue
        choices = [[v for v in bounds[j] if v is not None] for j in conts]
        def test(p):
            nonlocal worst
            if sum(a.get(j, 0) * p[j] for j in p) > brhs: return
            v = sum(c.get(j, 0) * p[j] for j in p) - crhs
            if worst is None or v > worst[0]: worst = (v, dict(p))
        for combo in itertools.product(*choices):
            p = dict(pt); p.update(zip(conts, combo))
            test(p)
            for j in conts:
                if a.get(j, 0) == 0: continue
                others = sum(a.get(i, 0) * p[i] for i in p if i != j)
                v = (brhs - others) / a[j]
                lo, hi = bounds[j]
                if (lo is None or v >= lo) and (hi is None or v <= hi):
                    q = dict(p); q[j] = v
                    test(q)
        # rays of the continuous part
        free = []
        for j in conts:
            lo, hi = bounds[j]
            if hi is None: free.append((j, 1))
            if lo is None: free.append((j, -1))
        for (j, s) in free:
            if a.get(j, 0) * s <= 0 and c.get(j, 0) * s > 0:
                return (F(10**9), ('ray', j, s))
        for (i, si) in free:
            for (j, sj) in free:
                if i == j: continue
                if a.get(i, 0) * si > 0 and a.get(j, 0) * sj < 0:
                    d = abs(a[j]) * si * c.get(i, 0) + abs(a[i]) * sj * c.get(j, 0)
                    if d > 0: return (F(10**9), ('ray2', i, si, j, sj))
    return worst

if __name__ == '__main__':
    seed0 = int(sys.argv[1]); count = int(sys.argv[2])
    cuts = bad = 0; kinds = {}
    for k in range(seed0, seed0 + count):
        rng = random.Random(k)
        mode = k % 4
        lp, vubs, vubrows, base, x = make(rng, mode)
        tr = {}
        cut = mir_cut(base, x, lp, vubs, tr)
        if cut is None: continue
        cuts += 1
        for t in tr['passed'][2][0][1]:
            kinds[t[2][0]] = kinds.get(t[2][0], 0) + 1
        w = check(lp, vubrows, base, cut)
        if w is not None and w[0] > 0:
            bad += 1
            print('INVALID seed', k, 'violation', float(w[0]), w[1])
            print('  lp', lp, 'vubs', vubs, 'vubrows', vubrows); print('  base', base, 'x', x); print('  cut', cut)
            if bad > 5: break
    print('cases', count, 'cuts', cuts, 'invalid', bad, 'slack kinds in cuts', kinds)
