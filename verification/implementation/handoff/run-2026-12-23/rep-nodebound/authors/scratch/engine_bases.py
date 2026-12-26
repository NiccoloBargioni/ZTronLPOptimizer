"""engine_bases.py: the bases the package's engine ended on for the first two flagged nodes (from logs/exact-first.log,
the lines `DUMP alone`), judged exactly: is the basis primal and dual feasible as fractions, and what is it worth?"""
import re, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exactlp import *
files = {'parallel': 'nodes/hard_parallel_35_primal_nocuts_t1_above1_185.50860271530678.mps', 'both8Parallel': 'nodes/hard_both8Parallel_35_dual_nocuts_t1_above2_222.2917979351312.mps'}
best = {}
for k, f in files.items():
    lp = read_mps(f); t = Tableau(lp, ['#' + q for q in lp[0]]); t.flip_to_dual(); t.dual(); best[k] = (lp, sorted(t.head), t.objective())
    print(k, 'exact optimal basis', best[k][1], 'worth', repr(float(best[k][2])))
for l in open('../../logs/exact-first.log'):
    m = re.match(r'DUMP alone: (\w+) by (\w+) from (.*?): optimal (\S+), bound (\S+?), .*basic \[(.*)\]', l)
    if not m: continue
    k, method, start, objective, bound, basic = m.groups(); basic = [int(b) for b in basic.split(',')]
    lp, opt, v = best[k]
    t = Tableau(lp, ['#' + q for q in lp[0]]); names = t.names
    t = Tableau(lp, [names[b] for b in basic]); ok = t.flip_to_dual()
    miss, where = point_miss(lp, t.point())
    print(f"{k} by {method} from {start}: same basis as the exact optimum: {basic == opt}; exactly dual feasible: {ok}; its exact worth {float(t.objective())!r}, its point misses {where or 'nothing'} by {float(miss):.3e}; the engine said {objective}, bound {bound}")
