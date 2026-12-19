#!/usr/bin/env python3
"""An exact model of the aggregation of CUT-21.4 (SPECIFICATION-v0.2 §6.10, "Aggregation").

The doubles are Python floats; every operation of the Swift code is done as the Swift code does
it (an addition or a product to nearest, a fused multiply-add emulated in fractions), and what
is claimed of the result is checked in exact fractions (`Fraction(x)` is the exact value of the
double x).

The claim (S6 of verification/lean/MIRAggregation.lean): the base stored is implied by the
base it was made from, the row's side and the bounds of the columns:

    stored:  Σ ĉ_j·x_j ≤ b̂          (the cancelled column c is not among the j)
    exact:   Σ c_j·x_j + δ·x_c ≤ B,  c_j = a_j + λ·r_j,  δ = a_c + λ·r_c,  B = b + λ·ρ

for the multiplier λ as it is stored. That is: b̂ − B ≥ Σ_j max_{l_j ≤ x ≤ u_j} (ĉ_j − c_j)·x
+ max_{l_c ≤ x ≤ u_c} (−δ·x), each maximum finite.

Run: python3 -I aggregate.py [cases]
"""
import math, random, sys
from fractions import Fraction as F

INF = math.inf
SMALLEST_CERTIFIED = 2.0 ** -968
TINY = 5e-324

def fma(x, y, z):
    return float(F(x) * F(y) + F(z))

def sum_remainder(x, y, s):
    y_part = s - x
    x_part = s - y_part
    return (x - x_part) + (y - y_part)

def sum_upward(x, y):
    s = x + y
    return math.nextafter(s, INF) if sum_remainder(x, y, s) > 0 else s

def product_upward(x, y):          # x, y >= 0
    p = x * y
    if x == 0 or y == 0: return p
    return math.nextafter(p, INF) if (fma(x, y, -p) > 0 or p < SMALLEST_CERTIFIED) else p

def quotient_upward(x, y):         # x >= 0, y > 0
    q = x / y
    if x == 0: return q
    uncertain = q * y < SMALLEST_CERTIFIED or (0 < q < 2.2250738585072014e-308)
    return math.nextafter(q, INF) if (fma(-q, y, x) > 0 or uncertain) else q

def quotient_downward(x, y):       # x >= 0, y > 0
    q = x / y
    if x == 0 or not math.isfinite(q) or q == 0: return q
    uncertain = q * y < SMALLEST_CERTIFIED or (0 < q < 2.2250738585072014e-308)
    return math.nextafter(q, -INF) if (fma(-q, y, x) < 0 or uncertain) else q

def add_product(x, y, high, low, error):
    product = x * y
    if product == 0 and (x == 0 or y == 0): return high, low, error
    remainder = fma(x, y, -product)
    s = high + product
    rest = sum_remainder(high, product, s)
    gathered = rest + remainder
    tail = low + gathered
    error = sum_upward(error, abs(sum_remainder(rest, remainder, gathered)))
    error = sum_upward(error, abs(sum_remainder(low, gathered, tail)))
    if abs(product) < SMALLEST_CERTIFIED: error = sum_upward(error, TINY)
    if not math.isfinite(error): error = INF
    return s, tail, error

def renormalized(high, low, error):
    value = high + low
    rest = sum_remainder(high, low, value)
    return value, rest, (error if (math.isfinite(rest) and math.isfinite(error)) else INF)

def stored_upward(high, low, error):
    v, l, e = renormalized(high, low, error)
    stored = sum_upward(v, sum_upward(l, e))
    return stored if (math.isfinite(e) and math.isfinite(stored)) else None

def stored_downward(high, low, error):
    v, l, e = renormalized(high, low, error)
    stored = -sum_upward(-v, sum_upward(-l, e))
    return stored if (math.isfinite(e) and math.isfinite(stored)) else None

def multiplier(a_base, a_row, lower, upper):
    """The multiplier |a_base| / |a_row| of `partner`, rounded to the side on which what is
    left of the cancelled column can be dropped for nothing: toward a residue of the sign of
    the finite bound (lower first). a_row is the coefficient in the <= form (opposite sign)."""
    if math.isfinite(lower):
        want_nonneg = True
    elif math.isfinite(upper):
        want_nonneg = False
    else:
        return abs(a_base) / abs(a_row)
    # residue = sign(a_base)·(|a_base| − λ·|a_row|): downward gives the sign of a_base.
    down = (a_base > 0) == want_nonneg
    return quotient_downward(abs(a_base), abs(a_row)) if down else quotient_upward(abs(a_base), abs(a_row))

def aggregate(base, side, lam, c, xl, xu):
    """base, side: (dict column -> coefficient, rhs). Returns (dict, rhs) or None."""
    (a, b), (r, rho) = base, side
    if not (lam > 0 and math.isfinite(lam)): return None
    if c not in a or c not in r: return None
    columns = sorted(set(a) | set(r))
    out = {}
    allowance = 0.0
    for j in columns:
        if j != c and j not in r:
            out[j] = a[j]
            continue
        high, low, error = (a.get(j, 0.0), 0.0, 0.0)
        high, low, error = add_product(lam, r[j], high, low, error)
        value, rest, err = renormalized(high, low, error)
        if not math.isfinite(err): return None
        exact = rest == 0 and err == 0
        l, u = xl[j], xu[j]
        if j == c:
            if exact and value == 0: continue
            down, up = stored_downward(high, low, error), stored_upward(high, low, error)
            if down is None or up is None: return None
            if down >= 0 and math.isfinite(l):
                cost = product_upward(up, max(0.0, -l))
            elif up <= 0 and math.isfinite(u):
                cost = product_upward(-down, max(0.0, u))
            elif math.isfinite(l) and math.isfinite(u):
                cost = product_upward(max(-down, up), max(abs(l), abs(u)))
            else:
                return None
            allowance = sum_upward(allowance, cost)
            continue
        if exact:
            coefficient = value
        else:
            down, up = stored_downward(high, low, error), stored_upward(high, low, error)
            if down is None or up is None: return None
            gap = sum_upward(up, -down)
            if math.isfinite(l):
                coefficient = down
                cost = product_upward(gap, max(0.0, -l))
            elif math.isfinite(u):
                coefficient = up
                cost = product_upward(gap, max(0.0, u))
            else:
                return None
            allowance = sum_upward(allowance, cost)
        if not math.isfinite(coefficient): return None
        if coefficient != 0: out[j] = coefficient
    high, low, error = add_product(lam, rho, b, 0.0, 0.0)
    high, low, error = add_product(allowance, 1.0, high, low, error)
    rhs = stored_upward(high, low, error)
    if rhs is None: return None
    return out, rhs

def box_max(coefficient, l, u):
    """max of coefficient·x over [l, u], exactly; None where it is +inf."""
    if coefficient == 0: return F(0)
    bound = u if coefficient > 0 else l
    if not math.isfinite(bound): return None
    return coefficient * F(bound)

def check(base, side, lam, c, xl, xu, result):
    """True where the stored base is implied by the exact aggregate within the bounds."""
    (a, b), (r, rho) = base, side
    out, rhs = result
    lamF = F(lam)
    need = F(0)
    for j in sorted(set(a) | set(r)):
        exact = F(a.get(j, 0.0)) + lamF * F(r.get(j, 0.0))
        stored = F(out.get(j, 0.0)) if j != c else F(0)
        assert not (j == c and j in out), 'the cancelled column is in the result'
        m = box_max(stored - exact, xl[j], xu[j])
        if m is None: return False
        need += m
    return F(rhs) - (F(b) + lamF * F(rho)) >= need

NICE = [1.0, -1.0, 2.0, 0.5, 3.0, 0.1, 0.3, 1 / 3, 0.7, 2.5, 1e-3, 12.5, 7.0, 1e6, 0.1 + 0.2]

def number(rng):
    k = rng.random()
    if k < 0.5: return rng.choice(NICE) * rng.choice([1, -1])
    if k < 0.8: return rng.uniform(-10, 10)
    return rng.uniform(-1, 1) * 10 ** rng.randint(-6, 9)

def bounds(rng):
    k = rng.randint(0, 6)
    if k == 0: return (-INF, INF)
    if k == 1: return (0.0, INF)
    if k == 2: return (-INF, rng.choice([0.0, 5.0, -2.5, 1e6]))
    if k == 3: return (rng.choice([-3.0, -0.1, -1e6]), INF)
    if k == 4: return (0.0, rng.choice([1.0, 10.0, 0.7, 1e9]))
    low = rng.uniform(-100, 100)
    return (low, low + rng.uniform(0, 50))

def case(rng):
    n = rng.randint(2, 7)
    xl, xu = zip(*(bounds(rng) for _ in range(n)))
    c = rng.randrange(n)
    a = {j: number(rng) for j in range(n) if j == c or rng.random() < 0.6}
    r = {j: number(rng) for j in range(n) if j == c or rng.random() < 0.6}
    a = {j: v for j, v in a.items() if v != 0 or j == c}
    r = {j: v for j, v in r.items() if v != 0 or j == c}
    if a[c] == 0: a[c] = 1.0
    if r[c] == 0: r[c] = 1.0
    # the <= form of the row in which c has the sign opposite to the base's
    if (a[c] > 0) == (r[c] > 0): r = {j: -v for j, v in r.items()}
    b, rho = number(rng), number(rng)
    return (a, b), (r, rho), c, list(xl), list(xu)

def main():
    cases = int(sys.argv[1]) if len(sys.argv) > 1 else 200000
    rng = random.Random(2101)
    made = refused = exact_all = bad = paid = 0
    refused_free = refused_other = 0
    nearest_refused = 0
    for _ in range(cases):
        base, side, c, xl, xu = case(rng)
        lam = multiplier(base[0][c], side[0][c], xl[c], xu[c])
        result = aggregate(base, side, lam, c, xl, xu)
        near = aggregate(base, side, abs(base[0][c]) / abs(side[0][c]), c, xl, xu)
        if near is None: nearest_refused += 1
        if result is None:
            refused += 1
            free = any(not math.isfinite(xl[j]) and not math.isfinite(xu[j]) for j in set(base[0]) | set(side[0]))
            if free: refused_free += 1
            else: refused_other += 1
            continue
        made += 1
        if not check(base, side, lam, c, xl, xu, result):
            bad += 1
            if bad <= 5: print('NOT IMPLIED:', base, side, lam, c, xl, xu, result)
        # how many are the exact aggregate: the right-hand side exactly B and nothing paid
        if F(result[1]) == F(base[1]) + F(lam) * F(side[1]): exact_all += 1
        else: paid += 1
    print(f'{cases} cases: {made} aggregated ({exact_all} with the exact side, {paid} with a side above it), '
          f'{refused} refused ({refused_free} with a free column among them, {refused_other} without), {bad} not implied')
    print(f'with the multiplier to nearest: {nearest_refused} refused')

if __name__ == '__main__':
    main()
