#!/usr/bin/env python3
# Own factorization (simplex optimum): outcome of the row of each basic structural integer column, by class.
import json, struct, sys, math
from collections import Counter, defaultdict
INF = float('inf')
def dbl(b): return struct.unpack('<d', struct.pack('<Q', b))[0]
out = defaultdict(Counter); ex = defaultdict(list)
for line in open(sys.argv[1]):
    P = json.loads(line); n, m = P['n'], P['m']
    A = [[dbl(b) for b in r] for r in P['A']]
    bl = [dbl(b) for b in P['bl']]; bu = [dbl(b) for b in P['bu']]
    xl = [dbl(b) for b in P['xl']]; xu = [dbl(b) for b in P['xu']]
    for B in P['bases']:
        if B['kind'] != 'simplex' or B['off'] != 0: continue
        x = [dbl(b) for b in B['x']]
        ext = x + [sum(A[i][j] * x[j] for j in range(n)) for i in range(m)]
        st = B['status']
        for cut in B['cuts']:
            j = cut['col']
            if j >= n: continue
            fx = x[j] - math.floor(x[j])
            if not (0.01 <= fx <= 0.99): cls0 = 'x_j integral (to 0.01)'
            else: cls0 = 'x_j fractional'
            free = bl[j] == -INF and bu[j] == INF
            # nearer finite bound
            if free: own = 'own column free'
            else:
                up = bl[j] == -INF or (bu[j] < INF and abs(bu[j] - x[j]) < abs(x[j] - bl[j]))
                b = bu[j] if up else bl[j]
                own = 'own bound integral' if b == round(b) else 'own bound NOT integral'
            # other columns of the row without a bound
            big = max([abs(v) for v in ext if math.isfinite(v)] + [0])
            mag = 'values<1e6' if big < 1e6 else 'values>=1e6'
            if 'refusal' in cut:
                res = 'refused ' + cut['refusal'].split('(')[0]
            else:
                relax = dbl(cut['relax'])
                lhs = 0
                for c, gb, upf, bb in cut['terms']:
                    g = dbl(gb); bd = dbl(bb)
                    lhs += g * ((bd - ext[c]) if upf else (ext[c] - bd))
                v = (1 - relax) - lhs
                res = 'cut violated>=0.99' if v >= 0.99 else ('cut violated>=0.5' if v >= 0.5 else ('cut violated>0' if v > 1e-6 else 'cut NOT violated'))
            key = (cls0, own, mag)
            out[key][res] += 1
            if len(ex[(key, res)]) < 3: ex[(key, res)].append((P['id'], j))
for key in sorted(out):
    print(key, dict(sorted(out[key].items())))
    for res in out[key]:
        if key[0] == 'x_j fractional' and res not in ('cut violated>=0.99',):
            print('      ', res, 'e.g.', ex[(key, res)])
