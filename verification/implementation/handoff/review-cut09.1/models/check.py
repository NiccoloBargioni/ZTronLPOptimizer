import math, sys
from fractions import Fraction as F
sys.path.insert(0, '.')
from emu import greedy
inst = open('instances.txt').read().split('\n')[:-1]
res = open('greedy.out').read().split('\n')[:-1]
assert len(inst) == len(res)
stats = dict(total=0, covers=0, notcover=0, nil=0, nil_lost=0, nil_nan=0, emu_mismatch=0, inf_weight=0, dup=0)
bad = []; lost = []
for line, r in zip(inst, res):
    stats['total'] += 1
    capS, itemsS, xS = line.split(';')
    cap = float.fromhex(capS)
    items = [(int(a), float.fromhex(b), c == '1') for a, b, c in (s.split(',') for s in itemsS.split())]
    x = [float.fromhex(v) for v in xS.split()]
    e = greedy(items, cap, x)
    got = None if r == 'nil' else [int(v) for v in r.split()]
    if e != got: stats['emu_mismatch'] += 1
    if not math.isfinite(cap) or any(math.isinf(w) for _, w, _ in items): stats['inf_weight'] += 1; continue
    if got is not None:
        stats['covers'] += 1
        if len(set(got)) != len(got) or any(not 0 <= p < len(items) for p in got): stats['dup'] += 1
        if not sum(F(items[p][1]) for p in got) > F(cap):
            stats['notcover'] += 1; bad.append(line)
    else:
        stats['nil'] += 1
        keys_nan = False
        if sum(F(w) for _, w, _ in items) > F(cap):
            stats['nil_lost'] += 1; lost.append((sum(F(w) for _, w, _ in items) - F(cap), line))
print(stats)
for b in bad[:10]: print('NOT A COVER', b)
lost.sort(key=lambda t: len(t[1]))
for d, l in lost[:8]: print('LOST excess=%.3g' % float(d), l)
