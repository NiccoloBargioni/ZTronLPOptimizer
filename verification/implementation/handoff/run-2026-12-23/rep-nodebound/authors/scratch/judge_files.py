import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exactlp import *
for path in sys.argv[1:]:
    lp = read_mps(path); t = Tableau(lp, ['#' + r for r in lp[0]])
    if not t.flip_to_dual(): print(path, 'slack basis not dual feasible'); continue
    s = t.dual()
    name = os.path.basename(path)
    if s != 'optimal': print(f'{name}: {s}'); continue
    x = t.point(); y = t.duals(); v = value(lp, x)
    assert point_miss(lp, x)[0] == 0 and weak_bound(lp, y) == v
    tail = name.rsplit('_', 1)[-1][:-4]
    try:
        b = F(float(tail)); print(f'{name}\n   bound handed over {float(b):.17g}  exact optimum {float(v):.17g}  bound - optimum = {float(b - v):+.3e}  {"ABOVE" if b > v else "below: a bound"}  ({t.iterations} pivots, max |y| {float(max(abs(q) for q in y.values())):.1e})')
    except ValueError: print(f'{name}: exact optimum {float(v):.17g} ({t.iterations} pivots)')
