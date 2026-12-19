import sys, random, math
sys.path.insert(0, '/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-05.10/work')
from port import *
from fractions import Fraction as F

INF = math.inf


def pick_value(rng):
    c = rng.randrange(14)
    s = rng.choice([1.0, -1.0])
    if c == 0: return 0.0
    if c == 1: return s * 2.0 ** -54
    if c == 2: return s * rng.choice([1.0, 0.3, 1e9, 1 / 3, 0.1, 7.0])
    if c == 3: return s * 5e-324 * rng.randint(1, 50)
    if c == 4: return s * rng.uniform(0.5, 1) * 2.0 ** rng.randint(-1074, -960)
    if c == 5: return s * rng.uniform(0.5, 1) * 2.0 ** rng.randint(-60, 60)
    if c == 6: return s * rng.uniform(0.5, 1) * 2.0 ** rng.randint(-1022, 1000)
    if c == 7: return s * rng.uniform(0.5, 1) * 2.0 ** rng.randint(200, 900)
    if c == 8: return s * rng.uniform(0.5, 1) * 2.0 ** rng.randint(-900, -200)
    if c == 9: return s * float(rng.randint(1, 1000))
    if c == 10: return s * rng.uniform(0.5, 1) * 2.0 ** rng.randint(-1030, -1000)
    if c == 11: return s * rng.uniform(0.5, 1) * 2.0 ** rng.randint(-520, -480)
    if c == 12: return s * (1 + rng.randint(0, 2 ** 52 - 1) * 2.0 ** -52) * 2.0 ** rng.randint(-1022, -900)
    return s * rng.uniform(0.5, 1) * 2.0 ** rng.randint(-10, 10)


def pick_triple(rng, renorm=True):
    e = pick_value(rng)
    r = rng.random()
    if r < 0.4:
        lo = 0.0
    elif r < 0.7 and e != 0 and math.isfinite(e):
        # a low part below half an ulp of e
        u = math.ulp(e)
        lo = rng.choice([1, -1]) * rng.uniform(0, 0.5) * u
    else:
        lo = pick_value(rng) if not renorm else 0.0
    r = rng.random()
    if r < 0.5:
        er = 0.0
    else:
        er = abs(pick_value(rng))
    if renorm:
        e, lo, _ = renormalized(e, lo, 0.0)
    return (e, lo, er)


def check(rng, mutant=None):
    n = rng.randint(2, 6)
    m = rng.randint(1, 3)
    k = rng.randrange(n)
    A = [dict() for _ in range(m)]
    for i in range(m):
        for j in range(n):
            if rng.random() < 0.6:
                A[i][j] = pick_value(rng)
    # ensure k is in some row with a nonzero
    i0 = rng.randrange(m)
    v = pick_value(rng)
    while v == 0: v = pick_value(rng)
    A[i0][k] = v
    lower = [0.0] * n
    upper = [10.0] * n
    lower[k], upper[k] = -INF, INF
    lower += [rng.choice([-INF, -5.0]) for _ in range(m)]
    upper += [5.0 for _ in range(m)]
    structural = []
    for j in range(n):
        if j == k or rng.random() < 0.6:
            t = pick_triple(rng, renorm=rng.random() < 0.8)
            if j != k and t == (0.0, 0.0, 0.0):
                continue
            if j == k and t == (0.0, 0.0, 0.0):
                t = (0.0, 0.0, abs(pick_value(rng)) or 1e-20)
            structural.append((j,) + t)
    logical = []
    for i in range(m):
        if rng.random() < 0.6:
            t = pick_triple(rng, renorm=True)
            if t != (0.0, 0.0, 0.0):
                logical.append((i,) + t)
    row = dict(structural=structural, logical=logical)
    ok, new, info = eliminate(k, row, A, (lower, upper), mutant=mutant)
    if not ok:
        return None
    for lst in (new['structural'], new['logical']):
        for t in lst:
            assert all(math.isfinite(x) for x in t[1:]), (row, new)
            assert t[3] >= 0
        idx = [t[0] for t in lst]
        assert idx == sorted(set(idx)), (row, new)
    i, a = info['i'], A[info['i']][k]
    olds = {t[0]: t[1:] for t in row['structural']}
    news = {t[0]: t[1:] for t in new['structural']}
    oldl = {t[0]: t[1:] for t in row['logical']}
    newl = {t[0]: t[1:] for t in new['logical']}
    assert k not in news
    ek, lk, errk = olds[k]
    worst = F(0)
    for th in (F(-errk) if errk else F(0), F(0), F(errk)):
        alpha_k = F(ek) + F(lk) + th
        q = alpha_k / F(a)
        cols = set(olds) | set(news) | set(A[i])
        for j in cols:
            if j == k:
                continue
            o = olds.get(j, (0.0, 0.0, 0.0))
            nw = news.get(j, (0.0, 0.0, 0.0))
            aij = F(A[i].get(j, 0.0))
            for d in (-1, 0, 1):
                alpha = F(o[0]) + F(o[1]) + d * F(o[2])
                newalpha = alpha - q * aij
                dist = abs(newalpha - (F(nw[0]) + F(nw[1])))
                if dist > F(nw[2]):
                    return ('VIOLATION', 'col', j, row, A, info, nw, float(dist))
                if nw[2] > 0:
                    worst = max(worst, dist / F(nw[2]))
                if j not in A[i] or aij == 0:
                    assert o == nw or (nw == (0.0, 0.0, 0.0) and j not in olds), (j, o, nw)
        for r in set(oldl) | set(newl):
            o = oldl.get(r, (0.0, 0.0, 0.0))
            nw = newl.get(r, (0.0, 0.0, 0.0))
            for d in (-1, 0, 1):
                c = F(o[0]) + F(o[1]) + d * F(o[2])
                if r == i:
                    c = c + q
                dist = abs(c - (F(nw[0]) + F(nw[1])))
                if dist > F(nw[2]):
                    return ('VIOLATION', 'logical', r, row, A, info, nw, float(dist))
                if nw[2] > 0:
                    worst = max(worst, dist / F(nw[2]))
                if r != i:
                    assert o == nw
    return ('ok', worst, info)


if __name__ == '__main__':
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else 0
    N = int(sys.argv[2]) if len(sys.argv) > 2 else 20000
    mutant = sys.argv[3] if len(sys.argv) > 3 else None
    rng = random.Random(seed)
    count = ok = 0
    worst = F(0)
    inexact_cases = 0
    for t in range(N):
        res = check(rng, mutant)
        count += 1
        if res is None:
            continue
        if res[0] == 'VIOLATION':
            print(res)
            break
        ok += 1
        worst = max(worst, res[1])
        if not res[2]['exact']:
            inexact_cases += 1
    print('runs', count, 'eliminated', ok, 'not-exact-remainder cases', inexact_cases, 'worst ratio', float(worst))
