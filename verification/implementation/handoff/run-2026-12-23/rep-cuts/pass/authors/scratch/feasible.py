"""For each model of the 1,500 that a search calls infeasible: an exact feasible point (whole where it has to be), as small as a box allows."""
from fractions import Fraction as F
from port import models
from exactmip import mip
import multiprocessing as mp, math
s={}
for l in open('search-5.txt'):
    f=[x.strip() for x in l.rstrip('\n').split('|')]; s[int(f[0])]=f[1:]
ids=[i for i in s if s[i][0]=='infeasible' or s[i][5]=='infeasible']
def job(p):
    q=dict(p); q['c']=[0.0]*p['n']
    for box in (1e2,1e4,1e6,1e9,1e12,None):
        r=dict(q)
        if box: r['xl']=[max(v,-box) for v in p['xl']]; r['xu']=[min(v,box) for v in p['xu']]
        e=mip(r,limit=1500)
        if e[0]=='optimal': return p['id'],box,[float(v) for v in e[1][1]]
    return p['id'],None,e[0]
if __name__=='__main__':
    P=[p for p in models(9000,1500) if p['id'] in ids]
    with mp.Pool(4) as pool: res=pool.map(job,P,chunksize=1)
    print(len(P),'models called infeasible by one search or both')
    for i,box,x in res:
        if x!='infeasible': print(i,'within',box,x,'| cuts:',s[i][0],'| none:',s[i][5])
