from port import models
from exactmip import mip
import multiprocessing as mp
h={int(l.split(' | ')[0]):l.rstrip('\n').split(' | ')[1:] for l in open('highs-9000.txt')}
s={}
for l in open('search-5.txt'):
    f=[x.strip() for x in l.rstrip('\n').split('|')]; s[int(f[0])]=f[1:]
def word(w): return w.split('(')[0]
def job(p):
    try: e=mip(p); r=mip(p,slackness=1e-9)
    except Exception as x: return p['id'],('error',str(x)),None
    return p['id'],(e[0],float(e[1][0]) if e[1] else None),(r[0],float(r[1][0]) if r[1] else None)
ids=[]
for i in h:
    a,b,c=h[i][0],s[i][0],s[i][5]
    H={'Optimal':'optimal','Infeasible':'infeasible','Unbounded':'unbounded','Primal infeasible or unbounded':'unbounded'}.get(a,a)
    bad=word(b)!=H or word(c)!=H or word(b)!=word(c)
    if not bad and H=='optimal': bad=any(abs(float(v)-float(h[i][1]))>1e-6*max(1,abs(float(h[i][1]))) for v in (s[i][1],s[i][6]))
    if bad: ids.append(i)
P=[p for p in models(9000,1500) if p['id'] in ids]
if __name__=='__main__':
    with mp.Pool(4) as pool: res=pool.map(job,P,chunksize=1)
    for (i,e,r),p in zip(res,P): print(i,'shape',p['shape'],'EXACT',e,'SIDES+1e-9',r,'| HiGHS',h[i],'| cuts',s[i][0][:40],s[i][1],'| none',s[i][5][:40],s[i][6],sep=' ')
