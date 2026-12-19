import sys, math
from fractions import Fraction as F
def val(s):
    if s == 'inf': return math.inf
    if s == '-inf': return -math.inf
    return float.fromhex(s)
lines = [l.rstrip('\n') for l in open(sys.argv[1]) if l.startswith('DUMP')]
i = 0
while i < len(lines):
    head = lines[i].split()
    seed, n, m = int(head[2]), int(head[4]), int(head[6])
    rec = head[10]
    K = int(rec[len('Optional('):-1]) if rec.startswith('Optional') else None
    direction = float(head[12])
    get = lambda k: [val(x) for x in lines[i + k].split()[2:]]
    c, xl, xu, rl, ru = get(1), get(2), get(3), get(4), get(5)
    A = {}
    for t in lines[i + 6].split()[2:]:
        r, j, v = t.split(',')
        A[(int(r), int(j))] = float.fromhex(v)
    j2 = i + 7
    while lines[j2] != 'DUMP end': j2 += 1
    i = j2 + 1
    # exact elimination of free column singletons in equality rows (P6 alone), as passes
    cost = [F(x) for x in c]
    rowActive = [True] * m; colActive = [True] * n
    fired = []
    changed = True
    while changed:
        changed = False
        for j in range(n):
            if not colActive[j] or xl[j] != -math.inf or xu[j] != math.inf: continue
            ent = [(r, v) for (r, jj), v in A.items() if jj == j and rowActive[r] and v != 0]
            if len(ent) != 1: continue
            r, a = ent[0]
            if rl[r] != ru[r] or math.isinf(rl[r]): continue
            q = cost[j] / F(a)
            for (rr, k), w in A.items():
                if rr == r and k != j and colActive[k]:
                    cost[k] -= q * F(w)
            rowActive[r] = False; colActive[j] = False; fired.append((j, r)); changed = True
    print(f"seed {seed}: n={n} m={m} P6 firings (exact, P6 alone)={len(fired)} recorded column K={K} direction={direction}")
    if K is None: continue
    e = cost[K]
    ulp = math.ulp(c[K])
    terms = sum(abs(F(A[(r, K)])) for (j, r) in fired if (r, K) in A)
    print(f"   c_K as given={c[K]!r}  bounds=[{xl[K]}, {xu[K]}]  rows of K removed by P6={[r for (j, r) in fired if (r, K) in A]}")
    print(f"   exact cost of K after the firings = {float(e):.6e}  = {float(e / F(ulp)):.3f} units in the last place of c_K (ulp {ulp:.3e})")
    print(f"   exact cost is zero: {e == 0}")
