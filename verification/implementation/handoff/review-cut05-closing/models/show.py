#!/usr/bin/env python3
import json, struct, sys, math
INF = float('inf')
def dbl(b): return struct.unpack('<d', struct.pack('<Q', b))[0]
want = {(int(a.split(',')[0]), int(a.split(',')[1])) for a in sys.argv[2:]}
kind = 'simplex'; off = 0
for line in open(sys.argv[1]):
    P = json.loads(line)
    if not any(i == P['id'] for i, _ in want): continue
    n, m = P['n'], P['m']
    A = [[dbl(b) for b in r] for r in P['A']]
    print('=== id', P['id'], 'n', n, 'm', m, 'int', P['int'], 'flags', P['flags'])
    for r in A: print('   A', r)
    print('   bl', [dbl(b) for b in P['bl']]); print('   bu', [dbl(b) for b in P['bu']])
    print('   rl', [dbl(b) for b in P['rl']], 'ru', [dbl(b) for b in P['ru']])
    for B in P['bases']:
        if B['kind'] != kind or B['off'] != off: continue
        x = [dbl(b) for b in B['x']]
        ext = x + [sum(A[i][j] * x[j] for j in range(n)) for i in range(m)]
        print('   status', B['status'], 'x', x, 'activities', ext[n:])
        for cut in B['cuts']:
            if (P['id'], cut['col']) not in want: continue
            print('   -- col', cut['col'], 'row s', [(k, dbl(e), dbl(lo), dbl(er)) for k, e, lo, er in cut['s']], 'l', [(k, dbl(e), dbl(lo), dbl(er)) for k, e, lo, er in cut['l']])
            if 'shift' in cut:
                sh = cut['shift']; print('      shift f0', dbl(sh['f0']), 've', dbl(sh['ve']))
                for c, a, e, b, up, ii, bb, rg, d in sh['terms']:
                    print('        col', c, 'a', dbl(a), 'err', dbl(e), 'bound', dbl(b), 'up' if up else 'lo', 'int' if ii else 'cont', 'basic' if bb else 'nonbasic', 'range', dbl(rg), 'dist', dbl(d))
            if 'refusal' in cut: print('      REFUSED', cut['refusal']); continue
            relax = dbl(cut['relax']); lhs = 0
            for c, gb, up, bb in cut['terms']:
                g = dbl(gb); b = dbl(bb); t = (b - ext[c]) if up else (ext[c] - b); lhs += g * t
                print('        term col', c, 'gamma', g, 't*', t, 'gamma*t', g * t)
            print('      relax', relax, 'dropped', dbl(cut['dropped']), 'violation at x', (1 - relax) - lhs)
