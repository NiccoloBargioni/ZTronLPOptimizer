"""The step `multipliers` of GomoryJointPay.swift, line by line, with the tolerance of build 4 (one for all lines) and with
one for each line; tried on the seeded systems of the test, on pairs of far apart scales, and in the prototype."""
import math, random
PIV = 2.0 ** -40
def multipliers(eqs, values, signs, least, per_line):
    r = len(signs)
    lam = [s * l for s, l in zip(signs, least)]
    size = [max([abs(q[a]) for q in eqs] + [0.0]) for a in range(r)]
    table, scale = [], []
    for q, v in zip(eqs, values):
        line = [0.0] * r + [v]; most = abs(v)
        for a in range(r):
            if size[a] > 0:
                line[a] = (q[a] if signs[a] == 0 else signs[a] * q[a]) / size[a]
                line[r] -= q[a] * lam[a]
                most = max(most, abs(q[a] * lam[a]))
        table.append(line); scale.append(most)
    if not per_line and scale: scale = [max(scale)] * len(scale)
    basic = [-1] * len(table)
    def exchange(e, a):
        p = table[e][a]
        table[e] = [v / p for v in table[e]]; table[e][a] = 1.0
        if per_line: scale[e] /= abs(p)
        for o in range(len(table)):
            if o != e and table[o][a] != 0:
                f = table[o][a]
                table[o] = [v - f * w for v, w in zip(table[o], table[e])]; table[o][a] = 0.0
                if per_line: scale[o] = max(scale[o], abs(f) * scale[e])
        basic[e] = a
    while True:
        best = (PIV, -1, -1)
        for e in range(len(table)):
            if basic[e] < 0:
                for a in range(r):
                    if signs[a] == 0 and abs(table[e][a]) > best[0]: best = (abs(table[e][a]), e, a)
        if best[1] < 0: break
        exchange(best[1], best[2])
    open_ = [e for e in range(len(table)) if basic[e] < 0]
    for e in open_:
        if table[e][r] < 0: table[e] = [-v for v in table[e]]
    pivots = 0
    while True:
        unmet = [e for e in open_ if basic[e] < 0]
        def total(q): return sum(table[e][q] for e in unmet)
        if per_line:
            if not any(table[e][r] > PIV * scale[e] for e in unmet): break
        else:
            if not total(r) > PIV * scale[0]: break
        ent = (PIV, -1)
        for a in range(r):
            if signs[a] != 0 and a not in basic and total(a) > ent[0]: ent = (total(a), a)
        lev = (math.inf, -1)
        for e in open_:
            if ent[1] >= 0 and table[e][ent[1]] > PIV:
                ratio = table[e][r] / table[e][ent[1]]
                if ratio < lev[0]: lev = (ratio, e)
        if lev[1] < 0 or pivots >= 128: return None
        exchange(lev[1], ent[1]); pivots += 1
    for e, a in enumerate(basic):
        if a >= 0:
            v = table[e][r] / size[a]
            lam[a] = v if signs[a] == 0 else signs[a] * (least[a] + max(0.0, v))
    return lam
if __name__ == '__main__':
    random.seed(5)
    for per_line in (False, True):
        bad = nil = 0; worst = 0
        for _ in range(20000):
            r = random.randint(2, 9); m = random.randint(1, 4)
            unit = [10.0 ** random.choice([0, 0, 0, -8, -16, -3]) for _ in range(m)] if per_line else [1.0] * m
            eqs = [[random.uniform(-3, 3) if random.randint(0, 3) else 0.0 for _ in range(r)] for _ in range(m)]
            signs = [random.choice([-1, 0, 1]) for _ in range(r)]
            least = [0.0 if s == 0 else random.random() for s in signs]
            known = [random.uniform(-2, 2) if s == 0 else s * (l + random.uniform(0, 2)) for s, l in zip(signs, least)]
            values = [sum(a * b for a, b in zip(q, known)) for q in eqs]
            f = multipliers(eqs, values, signs, least, per_line)
            if f is None: nil += 1; continue
            if any(s != 0 and s * v < l for s, v, l in zip(signs, f, least)): bad += 1
            worst = max(worst, max(abs(sum(a * b for a, b in zip(q, f)) - v) for q, v in zip(eqs, values)))
            g = multipliers([[abs(a) + 0.1 for a in q] for q in eqs], [-1.0] * m, [1] * r, least, per_line)
            if g is not None: bad += 1
        print('one for each line' if per_line else 'one for all lines', 'no answer', nil, 'wrong side or an answer where there is none', bad, 'worst miss %.3g' % worst)
        for c1, s1 in ((3e-20, 1), (3e-20, -1), (-3e-20, 1), (-3e-20, -1)):
            lst = [3 * 4 * 2.0 ** -52 * 1e-7, 3 * 1e-22]
            print('  c1', c1, 'side', s1, multipliers([[1.0, 0.0], [0.0, 1.0]], [-1e-7, -c1], [-1, s1], lst, per_line))
