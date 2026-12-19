import sys, math, itertools
sys.path.insert(0, '/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-05.10/work')
from port import *
from fractions import Fraction as F
INF = math.inf
def verify(k, row, A, b):
    ok, new, info = eliminate(k, row, A, b)
    if not ok: return None
    i = info['i']; a = A[i][k]
    olds = {t[0]: t[1:] for t in row['structural']}; news = {t[0]: t[1:] for t in new['structural']}
    oldl = {t[0]: t[1:] for t in row['logical']}; newl = {t[0]: t[1:] for t in new['logical']}
    for lst in (new['structural'], new['logical']):
        idx=[t[0] for t in lst]; assert idx==sorted(set(idx))
        for t in lst: assert all(math.isfinite(x) for x in t[1:]) and t[3]>=0
    ek, lk, errk = olds[k]; worst = F(0)
    for th in (-F(errk), F(0), F(errk)):
        q = (F(ek)+F(lk)+th)/F(a)
        for j in (set(olds)|set(news)|set(A[i]))-{k}:
            o=olds.get(j,(0.,0.,0.)); nw=news.get(j,(0.,0.,0.)); aij=F(A[i].get(j,0.))
            for d in (-1,0,1):
                dist=abs(F(o[0])+F(o[1])+d*F(o[2])-q*aij-F(nw[0])-F(nw[1]))
                if dist>F(nw[2]): return ('VIOL', j, row, A, nw)
                if nw[2]: worst=max(worst, dist/F(nw[2]))
        for r in set(oldl)|set(newl):
            o=oldl.get(r,(0.,0.,0.)); nw=newl.get(r,(0.,0.,0.))
            for d in (-1,0,1):
                c=F(o[0])+F(o[1])+d*F(o[2])+(q if r==i else 0)
                dist=abs(c-F(nw[0])-F(nw[1]))
                if dist>F(nw[2]): return ('VIOL','log',r,row,A,nw)
                if nw[2]: worst=max(worst, dist/F(nw[2]))
    return worst
T=5e-324
entries=[(2.**-54,0.,0.),(1.,0.,0.),(0.3,0.,0.),(1e9,0.,0.),(0.,0.,2.**-70),(0.,0.,1e-300),(T,0.,0.),(3*T,0.,T),(1.,2.**-60,2.**-80),(-0.3,-1e-18,1e-30),(1e-300,0.,0.),(2.**-1000,0.,0.),(1e300,0.,0.),(-7.,0.,0.)]
pivots=[3.,-3.,1/3,-1/3,1e-300,-1e-300,1e300,T,-7*T,0.1,2.**90,2.**-600*(1/3),1e9,-1.]
others=[1.,-1.,0.25,1/3,1e-300,1e300,T,0.1,-1e9,2.**-1000]
olds=[None,(1.,0.,0.),(0.,0.,0.),(1/3,2.**-56,1e-33),(-0.1,0.,1e-20),(T,0.,0.)]
cnt=0; worst=F(0); viol=0; refused=0
for e,p,o1,o2,ov in itertools.product(entries,pivots,others,others,olds):
    A=[{0:o1,1:p,2:o2}]
    b=([0,-INF,0,-5.],[5,INF,5,8])
    st=[]
    if ov is not None and ov!=(0.,0.,0.): st.append((0,)+ov)
    st.append((1,)+e)
    # entry on col 2 that would cancel: exactly q*o2 so that it may come out 0
    q=e[0]/p
    st.append((2, q*o2, 0., 0.))
    st=[t for t in st if t[0]==1 or (t[1],t[2],t[3])!=(0.,0.,0.)]
    lg=[(0,-q,0.,0.)] if math.isfinite(q) and q!=0 else []
    r=verify(1, dict(structural=st, logical=lg), A, b)
    cnt+=1
    if r is None: refused+=1; continue
    if isinstance(r,tuple): viol+=1; print(r); break
    worst=max(worst,r)
print('cases',cnt,'refused',refused,'violations',viol,'worst',float(worst))
