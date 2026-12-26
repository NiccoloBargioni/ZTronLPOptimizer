"""one_line.py <dump name> <objective text>: the exact optimum of the dumped node LPs with that engine objective."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exactlp import *
base = read_mps(f'dump/{sys.argv[1]}.mps'); rows, cols, A, c, _, _, rl, ru, c0 = base
for line in open(f'dump/{sys.argv[1]}.tsv'):
    end, bound, objective, excess, xl, xu, y, same = line.rstrip('\n').split('\t')
    if not objective.startswith(sys.argv[2]): continue
    fr = lambda s: None if s in ('inf', '-inf') else F(float(s))
    lp = (rows, cols, A, c, dict(zip(cols, map(fr, xl.split()))), dict(zip(cols, map(fr, xu.split()))), rl, ru, c0)
    t = Tableau(lp, ['#' + q for q in rows]); t.flip_to_dual(); s = t.dual()
    print(end, 'bound', bound, 'objective', objective, 'exact:', s, repr(float(value(lp, t.point()))) if s == 'optimal' else '', 'largest multiplier', f'{float(max(abs(v) for v in t.duals().values())):.2e}')
