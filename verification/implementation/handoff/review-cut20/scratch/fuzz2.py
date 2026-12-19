import sys, random
sys.path.insert(0, '/private/tmp/claude-501/s/600476338267/scratchpad/review/group/scratch')
from mir import *
from fuzz import check, rnd_coef

def make(rng, mode):
    nb = rng.randint(1, 2); ni = rng.randint(0, 2); nc = rng.randint(1, 3)
    xl, xu, isint = [], [], []
    for j in range(nb): xl.append(0.0); xu.append(1.0); isint.append(True)
    for j in range(ni):
        lo = rng.randint(-2, 2); xl.append(float(lo) + rng.choice([0, 0, 0.25])); xu.append(float(lo + rng.randint(1, 3)) - rng.choice([0, 0, 0.25])); isint.append(True)
    vubs, vubrows = {}, {}
    for j in range(nb + ni, nb + ni + nc):
        isint.append(False)
        b = rng.randrange(nb)
        if mode == 0: ax, ay = 1.0, -float(rng.randint(1, 9))
        elif mode == 1: ax, ay = rng.randint(1, 30) / 10, -rng.randint(1, 95) / 10
        elif mode == 2: ax, ay = 10 ** rng.uniform(-6, 6), -10 ** rng.uniform(-6, 6)
        else: ax, ay = rng.choice([0.1, 0.3, 3.0, 7.0]), -rng.choice([0.1, 0.7, 1.0, 1e3])
        u = quotient_upward(abs(ay), abs(ax))
        xl.append(rng.choice([0.0, 0.0, 0.0, -0.5])); xu.append(rng.choice([inf, inf, u, 2 * u]))
        vubrows[j] = (ax, ay, b); vubs[j] = (b, u)
    n = len(xl)
    cols, coefs = [], []
    for j in range(n):
        if j >= nb + ni or rng.random() < 0.6:
            cols.append(j)
            c = rnd_coef(rng, mode)
            if j >= nb + ni and rng.random() < 0.8: c = abs(c)
            coefs.append(c)
    lp = dict(xl=xl, xu=xu, int=isint)
    x = []
    for j in range(n):
        if isint[j]: x.append(xl[j] + (xu[j] - xl[j]) * rng.choice([rng.random(), rng.random(), 0.0, 1.0]))
        else: x.append(0.0)
    for j, (b, u) in vubs.items():
        x[j] = u * x[b] if rng.random() < 0.85 else rng.random() * u * x[b]
        if math.isfinite(xu[j]): x[j] = min(x[j], xu[j])
    act = sum(coefs[t] * x[j] for t, j in enumerate(cols))
    side = rng.choice([1, 1, -1])
    if side == -1: coefs = [-c for c in coefs]; act = -act
    rhs = act + rng.choice([0.0, 0.0, 0.0, rng.uniform(-0.5, 0.5)])
    return lp, vubs, vubrows, (cols, coefs, rhs), x

if __name__ == '__main__':
    seed0 = int(sys.argv[1]); count = int(sys.argv[2])
    cuts = bad = 0; kinds = {}; multi = 0; compl = 0
    for k in range(seed0, seed0 + count):
        rng = random.Random(k)
        lp, vubs, vubrows, base, x = make(rng, k % 4)
        tr = {}
        cut = mir_cut(base, x, lp, vubs, tr)
        if cut is None: continue
        cuts += 1
        row = tr['passed'][2][0]
        for t in row[1]:
            if t[1] != 0: kinds[t[2][0]] = kinds.get(t[2][0], 0) + 1
        bins = [t[2][1] for t in row[1] if t[2][0] == 'V' and t[1] != 0]
        if len(bins) != len(set(bins)) or any(t[0] in bins and t[1] != 0 for t in row[0]): multi += 1
        if any(t[2] and t[0] in bins for t in row[0]): compl += 1
        w = check(lp, vubrows, base, cut)
        if w is not None and w[0] > 0:
            bad += 1
            print('INVALID seed', k, 'violation', float(w[0]), w[1])
            print('  lp', lp, 'vubs', vubs, 'vubrows', vubrows); print('  base', base, 'x', x); print('  cut', cut)
            if bad > 5: break
    print('cases', count, 'cuts', cuts, 'invalid', bad, 'kinds', kinds, 'binary reached by several terms', multi, 'complemented binary with a gain', compl)
