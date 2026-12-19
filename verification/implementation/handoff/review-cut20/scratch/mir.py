# A port of MIRCuts (after CUT-20) to Python doubles, for the closing review.
# Python floats are IEEE doubles; fma is done through exact fractions (correctly rounded).
from fractions import Fraction as F
import math

inf = math.inf
SCP = 2.0 ** -968
LEAST_NORMAL = 2.2250738585072014e-308


def up(x): return math.nextafter(x, inf)
def down(x): return math.nextafter(x, -inf)
def is_sub(q): return q != 0 and abs(q) < LEAST_NORMAL


def fma(a, b, c):
    if not (math.isfinite(a) and math.isfinite(b) and math.isfinite(c)):
        return a * b + c
    v = F(a) * F(b) + F(c)
    try:
        return float(v)
    except OverflowError:
        return inf if v > 0 else -inf


def sum_remainder(x, y, s):
    yp = s - x
    xp = s - yp
    return (x - xp) + (y - yp)


def sum_upward(x, y):
    s = x + y
    return up(s) if sum_remainder(x, y, s) > 0 else s


def quotient_upward(x, y):
    q = x / y
    if x == 0: return q
    uncertain = q * y < SCP or is_sub(q)
    return up(q) if (fma(-q, y, x) > 0 or uncertain) else q


def quotient_downward(x, y):
    q = x / y
    if x == 0 or not math.isfinite(q) or q == 0: return q
    uncertain = q * y < SCP or is_sub(q)
    return down(q) if (fma(-q, y, x) < 0 or uncertain) else q


def qdown_signed(x, y): return quotient_downward(x, y) if x >= 0 else -quotient_upward(-x, y)
def qup_signed(x, y): return quotient_upward(x, y) if x >= 0 else -quotient_downward(-x, y)


class Acc:
    def __init__(self, high=0.0):
        self.h, self.l, self.e = high, 0.0, 0.0

    def add_product(self, x, y):
        product = x * y
        if product == 0 and (x == 0 or y == 0): return
        remainder = fma(x, y, -product)
        s = self.h + product
        rest = sum_remainder(self.h, product, s)
        gathered = rest + remainder
        tail = self.l + gathered
        self.e = sum_upward(self.e, abs(sum_remainder(rest, remainder, gathered)))
        self.e = sum_upward(self.e, abs(sum_remainder(self.l, gathered, tail)))
        if abs(product) < SCP: self.e = sum_upward(self.e, 5e-324)
        if not math.isfinite(self.e): self.e = inf
        self.h, self.l = s, tail

    def renorm(self):
        value = self.h + self.l
        rest = sum_remainder(self.h, self.l, value)
        return value, rest, (self.e if math.isfinite(rest) and math.isfinite(self.e) else inf)

    def stored_upward(self):
        v, l, e = self.renorm()
        stored = sum_upward(v, sum_upward(l, e))
        return stored if math.isfinite(e) and math.isfinite(stored) else None

    def stored_downward(self):
        v, l, e = self.renorm()
        stored = -sum_upward(-v, sum_upward(-l, e))
        return stored if math.isfinite(e) and math.isfinite(stored) else None


VUB_TIGHT = 1e-6


def fl(x): return float(math.floor(x)) if math.isfinite(x) else x
def ce(x): return float(math.ceil(x)) if math.isfinite(x) else x


def substitute_continuous(base, x, lp, vubs):
    cols, coefs, rhs = base
    iterms = []   # (column, coefficient, bound or None)
    cterms = []   # (column, coefficient, kind) kind = ('L',) ('U',) ('V', binary, bound)
    acc = Acc(rhs)
    for t, j in enumerate(cols):
        a = coefs[t]
        if a == 0: continue
        if lp['int'][j]:
            iterms.append((j, a, None)); continue
        if j in vubs and abs(vubs[j][1] * x[vubs[j][0]] - x[j]) <= VUB_TIGHT:
            b, u = vubs[j]
            iterms.append((b, a, u))
            cterms.append((j, -a, ('V', b, u)))
            continue
        lo, hi = lp['xl'][j], lp['xu'][j]
        if math.isfinite(lo) and (not math.isfinite(hi) or x[j] - lo <= hi - x[j]):
            cterms.append((j, a, ('L',)))
            acc.add_product(-a, lo)
        elif math.isfinite(hi):
            cterms.append((j, -a, ('U',)))
            acc.add_product(-a, hi)
        else:
            return None
    r = acc.stored_upward()
    if r is None: return None
    order = sorted(range(len(iterms)), key=lambda i: (iterms[i][0], iterms[i][2] is not None, i))
    icols, icoefs = [], []
    p = 0
    while p < len(order):
        col = iterms[order[p]][0]
        end = p + 1
        while end < len(order) and iterms[order[end]][0] == col: end += 1
        if end == p + 1 and iterms[order[p]][2] is None:
            c = iterms[order[p]][1]
        else:
            a2 = Acc(0.0)
            for q in range(p, end):
                _, co, bd = iterms[order[q]]
                if bd is not None: a2.add_product(co, bd)
                else: a2.h = co
            c = a2.stored_downward()
            if c is None: return None
        if not math.isfinite(c): return None
        if c != 0:
            icols.append(col); icoefs.append(c)
        p = end
    return icols, icoefs, cterms, r


def substitute_integers(row, x, lp):
    icols, icoefs, cterms, rhs = row
    terms = []  # [column, coefficient, complemented, upper]
    acc = Acc(rhs)
    for p, j in enumerate(icols):
        a = icoefs[p]
        if a == 0: continue
        lo, hi = fl(lp['xl'][j]), ce(lp['xu'][j])
        rng = hi - lo if math.isfinite(lo) and math.isfinite(hi) else inf
        if math.isfinite(hi) and (not math.isfinite(lo) or hi - x[j] < x[j] - lo):
            terms.append([j, -a, True, rng]); acc.add_product(-a, hi)
        elif math.isfinite(lo):
            terms.append([j, a, False, rng]); acc.add_product(-a, lo)
        else:
            return None
    r = acc.stored_upward()
    if r is None: return None
    return terms, cterms, r


def relaxed(row):
    terms, cterms, rhs = row
    slack = [[j, -c, kind] for (j, c, kind) in cterms if not (c >= 0)]
    return [list(t) for t in terms], slack, rhs


def mir_row(r, delta):
    iterms, sterms, rhs = r
    if not (delta > 0 and math.isfinite(delta) and math.isfinite(rhs)): return None
    beta = qup_signed(rhs, delta)
    if not math.isfinite(beta): return None
    k = fl(beta)
    f = sum_upward(beta, -k)
    if not (f >= 0.05 and f <= 0.95): return None
    rest_up = sum_upward(1, -f)
    rest_down = -sum_upward(f, -1)
    out_i = [list(t) for t in iterms]
    out_s = [list(t) for t in sterms]
    for p, term in enumerate(iterms):
        ratio = qdown_signed(term[1], delta)
        if not math.isfinite(ratio): return None
        n = fl(ratio)
        g = -sum_upward(n, -ratio)
        c = n
        if g > f:
            excess = -sum_upward(f, -g)
            share = quotient_downward(excess, rest_up)
            c = -sum_upward(-n, -share)
        if not math.isfinite(c): return None
        out_i[p][1] = c
    for q, term in enumerate(sterms):
        if not (term[1] >= 0 and math.isfinite(term[1])): return None
        w = quotient_upward(quotient_upward(term[1], delta), rest_down)
        if not math.isfinite(w): return None
        out_s[q][1] = w
    return out_i, out_s, k


def divisors(r, point):
    iterms = r[0]
    pi = point[0]
    elig = [p for p in range(len(iterms))
            if pi[p] > 0 and pi[p] < iterms[p][3] and iterms[p][1] != 0 and math.isfinite(iterms[p][1])]
    elig.sort(key=lambda p: (-pi[p], p))
    found = []
    for p in elig:
        c = abs(iterms[p][1])
        if any(abs(c - d) <= 1e-9 * max(c, d) for d in found): continue
        found.append(c)
        if len(found) == 6: break
    return found


def violation(row, point):
    act = 0.0
    for p, t in enumerate(row[0]): act += t[1] * point[0][p]
    for q, t in enumerate(row[1]): act -= t[1] * point[1][q]
    return act - row[2]


def efficacy(row, point):
    sq = 0.0
    for t in row[0]: sq += t[1] * t[1]
    for t in row[1]: sq += t[1] * t[1]
    norm = math.sqrt(sq)
    if norm == 0: return None
    e = violation(row, point) / norm
    return e if norm > 0 and math.isfinite(norm) and math.isfinite(e) else None


def best_rounding(r, point):
    def rounding(delta):
        row = mir_row(r, delta)
        if row is None: return None
        e = efficacy(row, point)
        if e is None: return None
        return row, delta, e
    best = None
    for d in divisors(r, point):
        tried = rounding(d)
        if tried is None: continue
        if best is not None and not (tried[2] > best[2] or (tried[2] == best[2] and tried[1] > best[1])): continue
        best = tried
    if best is None: return None
    winner = best
    for part in (2.0, 4.0, 8.0):
        tried = rounding(best[1] / part)
        if tried is None or not tried[2] > winner[2]: continue
        winner = tried
    return winner if winner[2] > 0 else None


def complemented(r, p, point):
    iterms, sterms, rhs = r
    term = iterms[p]
    if not (term[3] >= 0 and term[3] < 9007199254740992.0): return None
    acc = Acc(rhs)
    acc.add_product(-term[1], term[3])
    nr = acc.stored_upward()
    if nr is None: return None
    ni = [list(t) for t in iterms]
    ni[p][1] = -term[1]
    ni[p][2] = not term[2]
    moved = (list(point[0]), list(point[1]))
    moved[0][p] = term[3] - point[0][p]
    return (ni, sterms, nr), moved


def complementation_pass(r, point):
    row, moved = r, point
    best = best_rounding(row, moved)
    for p in range(len(r[0])):
        value, upper = moved[0][p], row[0][p][3]
        if not (value > 0 and value < upper): continue
        turned = complemented(row, p, moved)
        if turned is None: continue
        cand = best_rounding(turned[0], turned[1])
        if (cand[2] if cand else 0) > (best[2] if best else 0) + 1e-9:
            row, moved, best = turned[0], turned[1], cand
    return row, moved, best


def point_of(r, x, lp):
    pi = []
    for t in r[0]:
        j = t[0]
        pi.append(ce(lp['xu'][j]) - x[j] if t[2] else x[j] - fl(lp['xl'][j]))
    ps = []
    for t in r[1]:
        j = t[0]; kind = t[2]
        if kind[0] == 'L': ps.append(x[j] - lp['xl'][j])
        elif kind[0] == 'U': ps.append(lp['xu'][j] - x[j])
        else: ps.append(kind[2] * x[kind[1]] - x[j])
    return pi, ps


def cut_of(row, lp):
    """Returns (columns, coefficients, rhs) of the cut  sum c x <= rhs, or None."""
    parts = []
    acc = Acc(row[2])
    for t in row[0]:
        if t[1] == 0: continue
        j = t[0]
        if t[2]:
            parts.append((j, -t[1], None)); acc.add_product(-t[1], ce(lp['xu'][j]))
        else:
            parts.append((j, t[1], None)); acc.add_product(t[1], fl(lp['xl'][j]))
    for t in row[1]:
        if t[1] == 0: continue
        j = t[0]; kind = t[2]
        if kind[0] == 'L':
            parts.append((j, -t[1], None)); acc.add_product(-t[1], lp['xl'][j])
        elif kind[0] == 'U':
            parts.append((j, t[1], None)); acc.add_product(t[1], lp['xu'][j])
        else:
            parts.append((j, t[1], None)); parts.append((kind[1], -t[1], kind[2]))
    rhs = acc.stored_upward()
    if rhs is None: return None
    order = sorted(range(len(parts)), key=lambda i: (parts[i][0], i))
    cols, coefs = [], []
    p = 0
    while p < len(order):
        col = parts[order[p]][0]
        end = p + 1
        while end < len(order) and parts[order[end]][0] == col: end += 1
        if end == p + 1 and parts[order[p]][2] is None:
            c = parts[order[p]][1]
        else:
            if not (lp['xl'][col] >= 0): return None
            a2 = Acc(0.0)
            for q in range(p, end):
                _, co, bd = parts[order[q]]
                a2.add_product(co, bd if bd is not None else 1.0)
            c = a2.stored_downward()
            if c is None: return None
        if not math.isfinite(c): return None
        if c != 0:
            cols.append(col); coefs.append(c)
        p = end
    if not cols: return None
    return cols, coefs, rhs


def mir_cut(base, x, lp, vubs, trace=None):
    c = substitute_continuous(base, x, lp, vubs)
    if c is None: return None
    row = substitute_integers(c, x, lp)
    if row is None: return None
    r = relaxed(row)
    res = complementation_pass(r, point_of(r, x, lp))
    if trace is not None: trace.update(dict(cont=c, row=row, relaxed=r, passed=res))
    if res[2] is None: return None
    return cut_of(res[2][0], lp)
