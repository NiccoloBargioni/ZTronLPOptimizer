# Exact check of minimalCover results (CUT-09.2 review).
import sys, math
from fractions import Fraction as F
from collections import Counter
inst = {}
order = []
for line in open(sys.argv[1]):
    f = line.rstrip('\n').split(';')
    key = (f[0], f[6]); order.append(key)
    inst.setdefault(f[0], []).append(f)
res = [l.rstrip('\n').split(';') for l in open(sys.argv[2])]
lines = [l.rstrip('\n').split(';') for l in open(sys.argv[1])]
assert len(res) == len(lines)
seqfail = []; cnt = Counter(); fails = []; nonmin = []; diffpass = []
for f, r in zip(lines, res):
    name = f[0]
    cap = float.fromhex(f[1]); ws = [float.fromhex(v) for v in f[2].split(',')]
    comp = [v == '1' for v in f[3].split(',')]; cols = [int(v) for v in f[4].split(',')]
    x = [float.fromhex(v) for v in f[5].split(',')]
    given, out = r[1], r[2]
    src = 'greedy' if f[6] == 'G' else 'own'
    if given == 'nil': cnt[src + ' greedy nil'] += 1; continue
    cov = [int(v) for v in given.split(',')] if given else []
    if out == 'nil': cnt[src + ' minimal nil'] += 1; fails.append((name, 'nil', cov)); continue
    R = [int(v) for v in out.split(',')] if out else []
    cnt[src + ' results'] += 1
    W = lambda S: sum((F(ws[p]) for p in S), F(0))
    C = F(cap)
    ok = True
    # items of the cover, each once, in the cover's order
    it = iter(cov)
    if not all(any(p == q for q in it) for p in R) or len(set(R)) != len(R):
        fails.append((name, 'not a subsequence of the cover', cov, R)); ok = False
    if not W(R) > C:
        fails.append((name, 'not a cover', cov, R, str(W(R) - C))); ok = False
    if W(cov) <= C: cnt[src + ' given was no cover'] += 1
    removable = [p for p in R if W(R) - F(ws[p]) > C]
    if removable:
        cnt[src + ' not minimal exactly'] += 1
        nonmin.append((name, cov, R, removable, float(W(R) - C)))
    whole = all(w == int(w) for w in ws) and cap == int(cap) and sum(int(w) for w in ws) <= 2**53
    if whole and removable: fails.append((name, 'whole weights, sums exact, yet not minimal', cov, R))
    # Lean's pass in exact arithmetic on the row's order
    def xh(p): return 1 - x[cols[p]] if comp[p] else x[cols[p]]
    sl = {i: 1 - xh(cov[i]) for i in range(len(cov))}
    vis = sorted(range(len(cov)), key=lambda i: (-sl[i], cols[cov[i]], cov[i], i))
    kept = []
    for v, i in enumerate(vis):
        rest = [cov[t] for t in vis[v + 1:]]
        if C < W(kept) + W(rest): pass
        else: kept.append(cov[i])
    if sorted(kept) != sorted(R):
        cnt[src + ' differs from exact pass'] += 1
        diffpass.append((name, cov, R, sorted(kept)))
    def down(a, b):
        fr = F(a) + F(b)
        try: d = float(fr)
        except OverflowError: return math.inf if fr > 0 else -math.inf
        return d if F(d) <= fr else math.nextafter(d, -math.inf)
    s_ = 0.0
    for p in R: s_ = down(s_, ws[p])
    if W(R) > C and not s_ > cap:
        cnt[src + ' cover not certified by a sequential downward sum (coverCut would refuse)'] += 1
        seqfail.append((name, cov, R))
    if ok: cnt[src + ' checked ok'] += 1
for k in sorted(cnt): print(k, cnt[k])
print('FAILURES', len(fails))
for x_ in fails[:20]: print(' ', x_)
print('NOT MINIMAL EXACTLY', len(nonmin))
for x_ in nonmin[:12]: print(' ', x_)
print('DIFFERS FROM EXACT PASS', len(diffpass))
for x_ in diffpass[:8]: print(' ', x_)
kinds = Counter(n[0].split('-')[1] for n in nonmin); print('non-minimal by kind', dict(kinds))
print('SEQ', len(seqfail))
for x_ in seqfail[:6]: print(' ', x_)
