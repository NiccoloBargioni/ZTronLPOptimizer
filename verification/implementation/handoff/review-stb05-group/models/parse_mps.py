# Minimal fixed/free MPS reader for netlib models (no RANGES negative-handling subtleties beyond the standard).
import sys
from fractions import Fraction

def read_mps(path):
    rows = []       # names in order (excluding objective)
    rtype = {}
    obj = None
    cols = []       # names in order
    colentries = {} # name -> list of (row, value)
    rhs = {}
    ranges = {}
    bounds = {}     # name -> [lo, up]
    section = None
    with open(path) as f:
        for line in f:
            if not line.strip() or line.startswith('*'):
                continue
            if not line[0].isspace():
                section = line.split()[0]
                continue
            t = line.split()
            if section == 'ROWS':
                ty, name = t[0], t[1]
                if ty == 'N':
                    if obj is None:
                        obj = name
                    continue
                rows.append(name); rtype[name] = ty
            elif section == 'COLUMNS':
                if len(t) >= 3 and t[1] == "'MARKER'":
                    continue
                name = t[0]
                if name not in colentries:
                    colentries[name] = []; cols.append(name)
                for k in range(1, len(t), 2):
                    colentries[name].append((t[k], t[k+1]))
            elif section == 'RHS':
                first = 1 if len(t) % 2 == 1 else 0     # the set name may be blank
                for k in range(first, len(t), 2):
                    rhs[t[k]] = t[k+1]
            elif section == 'RANGES':
                first = 1 if len(t) % 2 == 1 else 0
                for k in range(first, len(t), 2):
                    ranges[t[k]] = t[k+1]
            elif section == 'BOUNDS':
                ty = t[0]
                if ty in ('FR', 'MI', 'PL', 'BV'):
                    name = t[2] if len(t) >= 3 else t[1]; val = None
                else:
                    if len(t) >= 4: name, val = t[2], t[3]
                    else: name, val = t[1], t[2]
                b = bounds.setdefault(name, [0.0, float('inf')])
                if ty == 'UP':
                    b[1] = float(val)
                    if float(val) < 0 and b[0] == 0.0: b[0] = float('-inf')
                elif ty == 'LO': b[0] = float(val)
                elif ty == 'FX': b[0] = b[1] = float(val)
                elif ty == 'FR': b[0] = float('-inf'); b[1] = float('inf')
                elif ty == 'MI': b[0] = float('-inf')
                elif ty == 'PL': b[1] = float('inf')
                elif ty == 'BV': b[0] = 0.0; b[1] = 1.0
    m = len(rows); n = len(cols)
    ridx = {r: i for i, r in enumerate(rows)}
    c = [0.0] * n
    A = [dict() for _ in range(n)]   # column -> {row: value}
    for j, name in enumerate(cols):
        for (r, v) in colentries[name]:
            if r == obj:
                c[j] += float(v)
            else:
                A[j][ridx[r]] = A[j].get(ridx[r], 0.0) + float(v)
    c0 = -float(rhs.get(obj, 0.0)) if obj in rhs else 0.0
    rl = [0.0] * m; ru = [0.0] * m
    inf = float('inf')
    for i, r in enumerate(rows):
        b = float(rhs.get(r, 0.0)); ty = rtype[r]
        if ty == 'L': rl[i], ru[i] = -inf, b
        elif ty == 'G': rl[i], ru[i] = b, inf
        elif ty == 'E': rl[i], ru[i] = b, b
        if r in ranges:
            R = float(ranges[r])
            if ty == 'L': rl[i] = b - abs(R)
            elif ty == 'G': ru[i] = b + abs(R)
            elif ty == 'E':
                if R >= 0: ru[i] = b + R
                else: rl[i] = b + R
    xl = [bounds.get(nm, [0.0, inf])[0] for nm in cols]
    xu = [bounds.get(nm, [0.0, inf])[1] for nm in cols]
    return dict(m=m, n=n, c=c, c0=c0, A=A, rl=rl, ru=ru, xl=xl, xu=xu, rows=rows, cols=cols)

if __name__ == '__main__':
    lp = read_mps(sys.argv[1])
    m, n = lp['m'], lp['n']
    inf = float('inf')
    print('m', m, 'n', n, 'nnz', sum(len(a) for a in lp['A']))
    kinds = {}
    for i in range(m):
        k = (lp['rl'][i] > -inf, lp['ru'][i] < inf, lp['rl'][i] == lp['ru'][i])
        kinds[k] = kinds.get(k, 0) + 1
    print('row kinds (hasLower, hasUpper, fixed):', kinds)
    kinds = {}
    for j in range(n):
        k = (lp['xl'][j] > -inf, lp['xu'][j] < inf, lp['xl'][j] == lp['xu'][j])
        kinds[k] = kinds.get(k, 0) + 1
    print('col kinds:', kinds)
    print('neg costs', sum(1 for v in lp['c'] if v < 0), 'zero costs', sum(1 for v in lp['c'] if v == 0), 'pos', sum(1 for v in lp['c'] if v > 0))
    print('rows with ru<0 (L):', sum(1 for i in range(m) if lp['ru'][i] < 0), ' rows with rl>0:', sum(1 for i in range(m) if lp['rl'][i] > 0))
    vals = [abs(v) for a in lp['A'] for v in a.values()]
    print('entry range', min(vals), max(vals))
    cs = [abs(v) for v in lp['c'] if v != 0]
    print('cost range', min(cs), max(cs))
    rs = [abs(v) for v in lp['ru'] if v not in (inf, -inf) and v != 0]
    print('ru range', min(rs), max(rs))
    print('c0', lp['c0'])
