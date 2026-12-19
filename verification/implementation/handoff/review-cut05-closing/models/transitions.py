#!/usr/bin/env python3
# Outcome of every row (own factorization, simplex optimum) in two dumps of the same problems: the transitions.
import json, struct, sys, math
from collections import Counter, defaultdict
def dbl(b): return struct.unpack('<d', struct.pack('<Q', b))[0]
def outcomes(path, kind, off):
    out = {}
    for line in open(path):
        P = json.loads(line); n, m = P['n'], P['m']
        A = [[dbl(b) for b in r] for r in P['A']]
        for B in P['bases']:
            if B['kind'] != kind or B['off'] != off: continue
            x = [dbl(b) for b in B['x']]
            ext = x + [sum(A[i][j] * x[j] for j in range(n)) for i in range(m)]
            for cut in B['cuts']:
                key = (P['id'], cut['col'], tuple(B['status']))
                if 'refusal' in cut: out[key] = 'refused ' + cut['refusal'].split('(')[0]; continue
                relax = dbl(cut['relax']); lhs = 0
                for c, gb, upf, bb in cut['terms']:
                    lhs += dbl(gb) * ((dbl(bb) - ext[c]) if upf else (ext[c] - dbl(bb)))
                v = (1 - relax) - lhs
                out[key] = 'cut >=0.99' if v >= 0.99 else ('cut >=0.5' if v >= 0.5 else ('cut >0' if v > 1e-6 else 'cut not violated'))
    return out
kind = sys.argv[3] if len(sys.argv) > 3 else 'simplex'; off = float(sys.argv[4]) if len(sys.argv) > 4 else 0
a, b = outcomes(sys.argv[1], kind, off), outcomes(sys.argv[2], kind, off)
order = ['cut >=0.99', 'cut >=0.5', 'cut >0', 'cut not violated', 'refused fraction', 'refused noTerm', 'refused trivial', 'refused unbounded', 'refused notFinite', 'refused crossedBounds']
rank = {k: i for i, k in enumerate(order)}
moves = Counter(); examples = defaultdict(list)
for key in a:
    if key not in b: moves[(a[key], 'absent')] += 1; continue
    if a[key] != b[key]:
        moves[(a[key], b[key])] += 1
        if len(examples[(a[key], b[key])]) < 4: examples[(a[key], b[key])].append(key[:2])
print(len(a), 'rows before,', len(b), 'after; unchanged', sum(1 for k in a if k in b and a[k] == b[k]))
better = sum(v for (x, y), v in moves.items() if y != 'absent' and rank[y] < rank[x]); worse = sum(v for (x, y), v in moves.items() if y != 'absent' and rank[y] > rank[x])
print('moved to a better outcome', better, '; to a worse one', worse)
for (x, y), v in sorted(moves.items(), key=lambda t: (rank[t[0][0]], rank.get(t[0][1], 99))):
    print(f'  {x:22s} -> {y:22s} {v:5d}   e.g. {examples[(x, y)]}')
