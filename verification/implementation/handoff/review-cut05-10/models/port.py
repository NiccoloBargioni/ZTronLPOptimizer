"""Exact port of GomoryCuts.eliminate and its helpers (CUT-05.10 review)."""
from fractions import Fraction as F
import math

INF = math.inf
TINY = 5e-324
THR = 2.0 ** -968
MAXF = F(2) ** 1024 - F(2) ** 971  # greatest finite
HALFWAY_INF = F(2) ** 1024 - F(2) ** 970  # values >= this round to inf


def rnd(x: F) -> float:
    """Round a rational to the nearest double, ties to even (IEEE)."""
    if x == 0:
        return 0.0
    s = -1.0 if x < 0 else 1.0
    a = abs(x)
    if a >= HALFWAY_INF:
        return s * INF
    # exponent e with 2^e <= a < 2^(e+1)
    e = a.numerator.bit_length() - a.denominator.bit_length()
    if F(2) ** e > a:
        e -= 1
    if F(2) ** (e + 1) <= a:
        e += 1
    ulp_e = max(e - 52, -1074)
    scaled = a / (F(2) ** ulp_e)
    n = scaled.numerator // scaled.denominator
    r = scaled - n
    if r > F(1, 2) or (r == F(1, 2) and n % 2 == 1):
        n += 1
    if ulp_e + n.bit_length() > 1024:
        return s * INF
    return s * math.ldexp(float(n), ulp_e)


def ap(x, y, z):
    """Swift x.addingProduct(y, z) = x + y*z, one rounding."""
    if not (math.isfinite(x) and math.isfinite(y) and math.isfinite(z)):
        return x + y * z
    return rnd(F(x) + F(y) * F(z))


def nextup(x):
    return math.nextafter(x, INF)


def is_subnormal(x):
    return x != 0 and abs(x) < 2.0 ** -1022


def sum_remainder(x, y, s):
    y_part = s - x
    x_part = s - y_part
    return (x - x_part) + (y - y_part)


def sum_upward(x, y):
    s = x + y
    return nextup(s) if sum_remainder(x, y, s) > 0 else s


def product_upward(x, y):
    p = x * y
    if x == 0 or y == 0:
        return p
    return nextup(p) if (ap(-p, x, y) > 0 or p < THR) else p


def quotient_upward(x, y, mutant=None):
    q = x / y if y != 0 else (math.copysign(INF, x) if x != 0 else math.nan)
    if x == 0:
        return q
    uncertain = q * y < THR or is_subnormal(q)
    if mutant == "noUncertain":
        uncertain = False
    return nextup(q) if (ap(x, -q, y) > 0 or uncertain) else q


def add_product(x, y, high, low, error):
    product = x * y
    if product == 0 and (x == 0 or y == 0):
        return high, low, error
    remainder = ap(-product, x, y)
    s = high + product
    rest = sum_remainder(high, product, s)
    gathered = rest + remainder
    tail = low + gathered
    error = sum_upward(error, abs(sum_remainder(rest, remainder, gathered)))
    error = sum_upward(error, abs(sum_remainder(low, gathered, tail)))
    if abs(product) < THR:
        error = sum_upward(error, TINY)
    if not math.isfinite(error):
        error = INF
    return s, tail, error


def renormalized(high, low, error):
    value = high + low
    rest = sum_remainder(high, low, value)
    return value, rest, (error if (math.isfinite(rest) and math.isfinite(error)) else INF)


def eliminate(k, row, A, bounds, mutant=None):
    """row: dict(structural=[(c,e,l,err)], logical=[(i,e,l,err)]); A: list of rows (dict col->val);
    bounds: (lower, upper) lists of n+m. Returns (ok, newrow, info)."""
    m = len(A)
    n = len(bounds[0]) - m
    elim = next(t for t in row["structural"] if t[0] == k)
    lower, upper = bounds

    def has_bound(c):
        return math.isfinite(lower[c]) or math.isfinite(upper[c])

    chosen = None
    for i in range(m):
        if k not in A[i]:
            continue
        coef = A[i][k]
        if not (coef != 0 and math.isfinite(coef) and has_bound(n + i)):
            continue
        if chosen is not None:
            size, most = abs(coef), abs(chosen[1])
            if not (size > most or (size == most and i < chosen[0])):
                continue
        others = all(v == 0 or c == k or has_bound(c) for c, v in A[i].items())
        if others:
            chosen = (i, coef)
    if chosen is None:
        return False, row, None
    i, pivot = chosen
    e_k, l_k, err_k = elim[1], elim[2], elim[3]
    q = e_k / pivot
    remainder = ap(e_k, -q, pivot)
    exact = abs(q * pivot) >= THR and not is_subnormal(q)
    if mutant == "isNormal":
        exact = q != 0 and not is_subnormal(q)
    num = sum_upward(remainder if mutant == "noAbsRem" else abs(remainder), 0.0 if exact else TINY)
    num = sum_upward(num, l_k if mutant == "noAbsLow" else abs(l_k))
    num = sum_upward(num, err_k)
    eps = quotient_upward(num, pivot if mutant == "signedPivot" else abs(pivot))
    if not (math.isfinite(q) and math.isfinite(eps)):
        return False, row, None

    def moved(ent, x, y, slack):
        h, l, er = ent
        h, l, er = add_product(x, y, h, l, er)
        v, lo, er2 = renormalized(h, l, sum_upward(er, slack))
        return (v, lo, er2) if math.isfinite(er2) else None

    def is_zero(t):
        return t[0] == 0 and t[1] == 0 and t[2] == 0

    in_row = sorted((c, v) for c, v in A[i].items() if v != 0 and c != k)
    S = row["structural"]
    out = []
    old = new = 0
    while old < len(S) or new < len(in_row):
        if old < len(S) and (new == len(in_row) or S[old][0] < in_row[new][0]):
            if S[old][0] != k:
                out.append(S[old])
            old += 1
            continue
        col = in_row[new][0]
        ent = (0.0, 0.0, 0.0)
        if old < len(S) and S[old][0] == col:
            ent = S[old][1:]
            old += 1
        while new < len(in_row) and in_row[new][0] == col:
            coef = in_row[new][1]
            slack = product_upward(eps, abs(coef))
            nxt = moved(ent, -q, coef, slack)
            if nxt is None:
                return False, row, None
            ent = nxt
            new += 1
        if not is_zero(ent):
            out.append((col,) + tuple(ent))
    L = list(row["logical"])
    pos = next((idx for idx, t in enumerate(L) if t[0] >= i), len(L))
    present = pos < len(L) and L[pos][0] == i
    before = L[pos][1:] if present else (0.0, 0.0, 0.0)
    after = moved(before, q, 1.0, eps)
    if after is None:
        return False, row, None
    if present:
        L.pop(pos)
    if not is_zero(after):
        L.insert(pos, (i,) + tuple(after))
    return True, dict(structural=out, logical=L), dict(i=i, pivot=pivot, q=q, eps=eps, rem=remainder, exact=exact)
