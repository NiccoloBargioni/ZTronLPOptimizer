import sys, itertools
from fractions import Fraction as F
inf = float('inf'); nan = float('nan')
d = {}
for line in open(sys.argv[1]):
    if not line.startswith('DUMP '): continue
    name, _, val = line[5:].partition(' = ')
    val = val.replace('.optimal', 'optimal')
    try: d[name.strip()] = eval(val)
    except Exception as e: d[name.strip()] = val
def viol(m, x):
    """max absolute violation of rows in exact arithmetic, and relative to max(1,sum|terms|)"""
    worst = (F(0), 0.0)
    for i, row in enumerate(m['rows']):
        act = sum(F(v) * F(x[j]) for j, v in row)
        mag = sum(abs(F(v) * F(x[j])) for j, v in row)
        v = F(0)
        if m['rl'][i] != -inf: v = max(v, F(m['rl'][i]) - act)
        if m['ru'][i] != inf: v = max(v, act - F(m['ru'][i]))
        if v > worst[0]: worst = (v, float(v / max(1, mag)))
    for j in range(len(x)):
        if x[j] < m['xl'][j] or x[j] > m['xu'][j]: worst = (F(10**30), 1.0)
    return float(worst[0]), worst[1]
for name in [k for k in d if k.startswith('s') and '_' not in k]:
    m = d[name]; pre = d[name + '_pre']; anchor = d[name + '_anchor']
    print(name, 'int', m['int'], 'pre with', pre['with'][:90], '| without', pre['without'][:40])
    print('   anchor viol (abs, rel):', viol(m, anchor))
    ints = m['int']
    if len(ints) == len(m['xl']):
        # enumerate the box exactly
        rng = [range(int(m['xl'][j]), int(m['xu'][j]) + 1) for j in range(len(m['xl']))]
        best = None; cnt = 0; exact = 0
        for p in itertools.product(*rng):
            a, r = viol(m, p)
            if a == 0: exact += 1
            if best is None or a < best[0]: best = (a, r, p)
        print('   exact-feasible integer points:', exact, ' least violation', best)
        print('   with-M1 bounds', list(zip(pre['withXl'], pre['withXu'])))
    bb = d.get(name + '_bb')
    if bb:
        print('   bb with', bb['with'], 'without', bb['without'])
        if bb['withoutX']: print('   without-M1 point viol (abs, rel):', viol(m, bb['withoutX']), bb['withoutX'])
        print('   with-M1 bounds', list(zip(pre['withXl'], pre['withXu'])))
        print('   without bounds', list(zip(pre['withoutXl'], pre['withoutXu'])))
