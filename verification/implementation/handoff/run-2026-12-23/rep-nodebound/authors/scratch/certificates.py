"""For each node LP file: the exact optimum between two neighbouring doubles, its multipliers
rounded to doubles, and what those rounded multipliers still prove without rounding, where a
column without an upper bound gets the one the objective implies below the optimum. Writes the
Swift table of the tests (certificates.swift.txt)."""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exactlp import *

def neighbours(v):
    d = float(v)
    if F(d) <= v: lo = d
    else: lo = math.nextafter(d, -math.inf)
    return lo, (lo if F(lo) == v else math.nextafter(lo, math.inf))

def boxed_bound(lp, y, target):
    """Weak duality of y over the box that every point costing less than target lies in: for c_j > 0
    and x_j >= xl_j, c_j x_j <= target - c0 - sum of the least the other terms can be."""
    rows, cols, A, c, xl, xu, rl, ru, c0 = lp
    least = {j: c[j] * (xl[j] if c[j] > 0 else xu[j]) for j in cols}
    room = max(F(0), target - c0 - sum(least.values()))
    up = {j: (xu[j] if xu[j] is not None else xl[j] + room / c[j]) for j in cols}
    z = c0
    for r in rows:
        v = y[r]
        if v == 0: continue
        b = rl[r] if v > 0 else ru[r]
        if b is None: continue           # read as 0
        z += v * b
    yy = {r: (F(0) if (y[r] > 0 and rl[r] is None) or (y[r] < 0 and ru[r] is None) else y[r]) for r in rows}
    for j in cols:
        d = c[j] - sum(a * yy[r] for r, a in A[j].items())
        z += d * (xl[j] if d > 0 else up[j])
    return z

out = []
for path in sys.argv[1:]:
    name = os.path.basename(path)[:-4]; kind, seed = name.split('_')[1], name.split('_')[2]
    handed = float(name.rsplit('_', 1)[1])
    lp = read_mps(path); rows, cols, A, c, xl, xu, rl, ru, c0 = lp
    t = Tableau(lp, ['#' + r for r in rows]); assert t.flip_to_dual(); assert t.dual() == 'optimal'
    x, y = t.point(), t.duals(); v = value(lp, x)
    assert point_miss(lp, x)[0] == 0 and weak_bound(lp, y) == v
    lo, hi = neighbours(v)
    yd = {r: float(y[r]) for r in rows}
    proved = boxed_bound(lp, {r: F(yd[r]) for r in rows}, v)
    print(name); print(f'  exact optimum between {lo!r} and {hi!r}; {v.numerator.bit_length()} bits over {v.denominator.bit_length()}')
    print(f'  handed over {handed!r}, below by {float(v - F(handed)):.3e}')
    print(f'  multipliers rounded to doubles prove {float(proved)!r}, short of the optimum by {float(v - proved):.3e}; proves the bound handed over: {proved >= F(handed)}')
    with open(name + '.optimum.txt', 'w') as f: f.write(f'{v.numerator}\n/\n{v.denominator}\n')
    def arr(vals, per=6):
        s = [('inf' if q is None else repr(float(q))) for q in vals]
        return ',\n            '.join(', '.join(s[i:i+per]) for i in range(0, len(s), per))
    out.append(f'''        FlaggedNode(
            kind: "{kind}", seed: {seed}, handedOver: {handed!r},
            optimum: ({lo!r}, {hi!r}),
            lower: [{', '.join(f'{k}: {float(xl[j])!r}' for k, j in enumerate(cols) if xl[j] != 0)}],
            upper: [
            {arr([xu[j] for j in cols])}],
            multipliers: [
            {arr([yd[r] for r in rows], 5)}]),''')
    assert all(xl[j] is not None for j in cols)
open('certificates.swift.txt', 'w').write('\n'.join(out) + '\n')
