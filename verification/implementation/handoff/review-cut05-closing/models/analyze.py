#!/usr/bin/env python3
# Why a cut of the product's own factorization is not violated at the LP point; refusals by cause.
import json, struct, sys, math
from collections import Counter
INF = float('inf')
def dbl(b): return struct.unpack('<d', struct.pack('<Q', b))[0]
path = sys.argv[1]; kind = sys.argv[2] if len(sys.argv) > 2 else 'simplex'; off = float(sys.argv[3]) if len(sys.argv) > 3 else 0
cause = Counter(); shown = Counter(); ref = Counter()
TF = 2 / 1e6
for line in open(path):
    P = json.loads(line); n, m = P['n'], P['m']
    A = [[dbl(b) for b in r] for r in P['A']]
    bl = [dbl(b) for b in P['bl']]; bu = [dbl(b) for b in P['bu']]
    for B in P['bases']:
        if B['kind'] != kind or B['off'] != off: continue
        x = [dbl(b) for b in B['x']]
        ext = x + [sum(A[i][j] * x[j] for j in range(n)) for i in range(m)]
        for cut in B['cuts']:
            col = cut['col']; where = 'structural' if col < n else 'logical'
            if 'refusal' in cut:
                r = cut['refusal'].split('(')[0]
                ref[(where, r)] += 1
                if r in ('unbounded', 'trivial', 'noTerm') and shown[(where, r)] < 3:
                    shown[(where, r)] += 1
                    print('REFUSAL', where, cut['refusal'], 'id', P['id'], 'col', col, 'n', n, 'm', m, 'status', B['status'], 'x', x)
                    print('   bl', bl, 'bu', bu, 'flags', P['flags'])
                    print('   row s', [(k, dbl(e), dbl(lo), dbl(er)) for k, e, lo, er in cut['s']], 'l', [(k, dbl(e), dbl(lo), dbl(er)) for k, e, lo, er in cut['l']])
                    if 'shift' in cut:
                        sh = cut['shift']; print('   shift f0', dbl(sh['f0']), 've', dbl(sh['ve']), 'terms', [(c, dbl(a), dbl(e), dbl(b), up, ii, bb, dbl(rg), dbl(d)) for c, a, e, b, up, ii, bb, rg, d in sh['terms']])
                continue
            relax = dbl(cut['relax']); dropped = dbl(cut['dropped'])
            sh = {t[0]: t for t in cut['shift']['terms']}
            lhs = 0; contrib = []
            gmax = max(dbl(g) for _, g, _, _ in cut['terms'])
            for c, gb, up, bb in cut['terms']:
                g = dbl(gb); b = dbl(bb)
                t = (b - ext[c]) if up else (ext[c] - b)
                lhs += g * t
                contrib.append((c, g, t, g * t, dbl(sh[c][7]), sh[c][6]))
            viol = (1 - relax) - lhs
            if viol >= 0.9: cause[(where, 'violated >= 0.9')] += 1; continue
            # the cause: the largest of relaxation and term contributions
            big = max(contrib, key=lambda q: q[3])
            if relax >= big[3]:
                why = 'relaxation (dropped %s)' % ('dominates' if dropped > 0.5 * relax else 'small; valueError')
            else:
                c, g, t, gt, rng, basic = big
                raised = abs(g - TF * gmax) <= 1e-12 * g
                why = ('raised to the floor' if raised else 'own gamma') + (', basic' if basic else ', nonbasic') + (', logical' if c >= n else ', structural') + (', no range' if rng == INF else ', range')
            cause[(where, why)] += 1
            if shown[why] < 2:
                shown[why] += 1
                print('NOT VIOLATED', where, why, 'viol', viol, 'id', P['id'], 'col', col, 'relax', relax, 'dropped', dropped, 'f0', dbl(cut['f0']))
                print('   status', B['status'], 'x', x, 'bl', bl, 'bu', bu)
                print('   terms (col, gamma, t*, gamma*t, range, basic)', contrib)
                print('   shift', [(c, dbl(a), dbl(e), dbl(b), up, ii, bb, dbl(rg), dbl(d)) for c, a, e, b, up, ii, bb, rg, d in cut['shift']['terms']])
print('--- refusals', dict(sorted(ref.items())))
print('--- cuts by LP-point outcome'); [print('   ', k, v) for k, v in sorted(cause.items())]
