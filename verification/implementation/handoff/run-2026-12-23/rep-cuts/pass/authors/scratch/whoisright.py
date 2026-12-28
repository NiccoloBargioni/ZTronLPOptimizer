"""For the models on which the search with cuts and the one without end in different words: does the planted point z hold,
exactly or within the 1e-6 that the rule for incumbents allows (relative to the row's scale)?"""
import json, struct
from fractions import Fraction as F
INF=float('inf')
def d(h): return struct.unpack('>d', bytes.fromhex(h.zfill(16)))[0]
want=[37,105,153,291,506,684,1060,1149,1198]
for line in open('problems-9000.jsonl'):
    p=json.loads(line)
    if p['id'] not in want: continue
    A=[[d(v) for v in r] for r in p['A']]; xl=[d(v) for v in p['xl']]; xu=[d(v) for v in p['xu']]
    rl=[d(v) for v in p['rl']]; ru=[d(v) for v in p['ru']]; z=[d(v) for v in p['z']]
    worst=0; notes=[]
    for j in range(p['n']):
        if p['int'][j] and z[j]!=round(z[j]): notes.append(f'x{j} not whole')
        if z[j]<xl[j] or z[j]>xu[j]: notes.append(f'x{j}={z[j]} outside [{xl[j]}, {xu[j]}]')
    for i in range(p['m']):
        s=sum(F(A[i][j])*F(z[j]) for j in range(p['n']))
        size=max([1]+[abs(A[i][j]*z[j]) for j in range(p['n'])]+[abs(b) for b in (rl[i],ru[i]) if abs(b)!=INF])
        miss=max(F(rl[i])-s if rl[i]!=-INF else F(0), s-F(ru[i]) if ru[i]!=INF else F(0), F(0))
        if miss>0: notes.append(f'row {i} missed by {float(miss):.3g} (terms up to {size:.3g})')
    print(p['id'],'n',p['n'],'m',p['m'],'shape',p['shape'],'| z feasible exactly' if not notes else '| '+'; '.join(notes))
