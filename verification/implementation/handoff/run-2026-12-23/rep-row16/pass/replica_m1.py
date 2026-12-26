"""A replica of rule M1 (`tighten`, mode `.reduceMILP`) and of `handedOnEnd` on the rows 2 and 3 of model 94423 and
of its siblings, in Python's doubles (the same IEEE arithmetic; the fused products by exact rationals). Checked on the
original, whose ends the diagnosis printed. Shows, for each sibling, the ends that S/base hands to the engine (the working
ones) beside those of the kit."""
import math, sys
from fractions import Fraction as F
inf=math.inf
up=lambda x: math.nextafter(x,inf)
down=lambda x: math.nextafter(x,-inf)
def fma(a,b,c): return float(F(a)*F(b)+F(c))              # c.addingProduct(a, b)
ulp=lambda x: math.ulp(x)
def add(a,b,neg,s):                                      # RowActivity.add; s = [high, low, allowance]
    h,l,w=s
    p=a*b; r=fma(a,b,-p)
    if neg: p=-p; r=-r
    t=h+p; sh=t-h; e=(h-(t-sh))+(p-sh)
    g=e+r; tail=l+g
    gs=g-e; gl=(e-(g-gs))+(r-gs)
    ts=tail-l; tl=(l-(tail-ts))+(g-ts)
    lost=abs(gl)+abs(tl)
    if abs(p)<2.0**-968 and a!=0 and b!=0: lost+=5e-324
    if lost!=0: w=up(w+up(lost))
    tot=t+tail; mv=tot-t
    return [tot,(t-(tot-mv))+(tail-mv),w]
def exact(v):
    if v==round(v) and v==math.floor(v): return abs(v)<=2.0**53
    u=v/(8192.0*ulp(v)); return u==math.floor(u)
class Row:
    def __init__(s,a,lo,hi): s.a,s.lo,s.hi=a,lo,hi
class Run:
    def __init__(s,rows,xl,xu,columnMax):
        s.rows=rows; s.xl=list(xl); s.xu=list(xu); s.reach=columnMax
        s.low=[None]*2; s.high=[None]*2; s.flag=[False]*len(rows)
        s.mn=[];s.mx=[]
        for r in rows:
            m=[0.0,0.0,0.0];M=[0.0,0.0,0.0]
            for j in range(2):
                a=r.a[j]; m=add(a,s.xl[j] if a>0 else s.xu[j],False,m); M=add(a,s.xu[j] if a>0 else s.xl[j],False,M)
            s.mn.append(m); s.mx.append(M)
    def setb(s,j,l,u):
        ol,ou=s.xl[j],s.xu[j]
        for i,r in enumerate(s.rows):
            a=r.a[j]; mc=(l!=ol) if a>0 else (u!=ou); Mc=(u!=ou) if a>0 else (l!=ol)
            if mc: s.mn[i]=add(a,l if a>0 else u,False,add(a,ol if a>0 else ou,True,s.mn[i]))
            if Mc: s.mx[i]=add(a,u if a>0 else l,False,add(a,ou if a>0 else ol,True,s.mx[i]))
        s.xl[j],s.xu[j]=l,u
    def minBelow(s,i,j):
        a=s.rows[i].a[j]; h,l,w=add(a,s.xl[j] if a>0 else s.xu[j],True,s.mn[i]); r=h if l>=0 else down(h)
        return r if w==0 else down(r-w)
    def maxAbove(s,i,j):
        a=s.rows[i].a[j]; h,l,w=add(a,s.xu[j] if a>0 else s.xl[j],True,s.mx[i]); r=h if l<=0 else up(h)
        return r if w==0 else up(r+w)
    def minNear(s,i,j): a=s.rows[i].a[j]; return add(a,s.xl[j] if a>0 else s.xu[j],True,s.mn[i])[0]
    def maxNear(s,i,j): a=s.rows[i].a[j]; return add(a,s.xu[j] if a>0 else s.xl[j],True,s.mx[i])[0]
    def improves(s,v,j,lower):
        if not math.isfinite(v): return False
        th=1e-3*max(1.0,s.xu[j]-s.xl[j])
        return v-s.xl[j]>th if lower else s.xu[j]-v>th
    def term(s,j,a,atMin):
        b=s.xl[j] if (a>0)==atMin else s.xu[j]
        return abs(a*b) if (not exact(a) or not exact(b)) else 0.0
    def actDoubt(s,i,atMin,without=None):
        t=0.0
        for j in range(2):
            if j!=without: t=t+s.term(j,s.rows[i].a[j],atMin)
        return t
    def outward(s,v,lower,i,j,doubt=0.0):
        a=s.rows[i].a[j]; fu=(a>0)!=lower
        side=s.rows[i].hi if fu else s.rows[i].lo
        rest=s.minBelow(i,j) if fu else s.maxAbove(i,j)
        d=side-rest; part=d-side; lost=(side-(d-part))-(rest+part)
        rem=fma(-v,a,d); rounding=0.0+doubt; u=not lower
        if rounding==0:
            sg=1.0 if (a>0)==u else -1.0
            if sg*rem<=0 and sg*lost<=0: return v
        num=up(up(abs(rem)+abs(lost))+rounding); dist=up(num/abs(a))
        return up(v+dist) if u else down(v-dist)
    def offset(s,j,upper):
        b=s.xu[j] if upper else s.xl[j]; e=s.high[j] if upper else s.low[j]
        if e is None or e[0]!=b: return 0.0
        return min(max(e[1],s.xl[j]),s.xu[j])-b
    def pdoubt(s,j,upper):
        b=s.xu[j] if upper else s.xl[j]; e=s.high[j] if upper else s.low[j]
        return 0.0 if e is None or e[0]!=b else e[2]
    def pterm(s,j,a):
        if s.low==[None]*2 and s.high==[None]*2: return (0.0,0.0,0.0,0.0)
        l,h=s.offset(j,False),s.offset(j,True); ld,hd=abs(a)*s.pdoubt(j,False),abs(a)*s.pdoubt(j,True)
        return (a*l,a*h,ld,hd) if a>0 else (a*h,a*l,hd,ld)
    def near(s,lower,i,j,others):
        a=s.rows[i].a[j]; fu=(a>0)!=lower
        rest=s.minNear(i,j) if fu else s.maxNear(i,j)
        if others is not None: rest+=others[0] if fu else others[1]
        return ((s.rows[i].hi if fu else s.rows[i].lo)-rest)/a
    def tighten(s,i,j,box):
        a=s.rows[i].a[j]
        if box['shift'] is None and s.flag[i]:
            t=(0.0,)*4
            for k in range(2): t=tuple(x+y for x,y in zip(t,s.pterm(k,s.rows[i].a[k])))
            box['shift']=t
        own=s.pterm(j,a) if box['shift'] is not None else None
        try: return s.body(i,j,a,box,None if own is None else tuple(x-y for x,y in zip(box['shift'],own)))
        finally:
            if own is not None:
                left=s.pterm(j,a); box['shift']=tuple(x+(y-z) for x,y,z in zip(box['shift'],left,own))
    def body(s,i,j,a,box,others):
        r=s.rows[i]; lo=hi=None
        if r.hi<inf:
            b=(r.hi-s.minBelow(i,j))/a
            if a>0: hi=b
            else: lo=b
        if r.lo>-inf:
            b=(r.lo-s.maxAbove(i,j))/a
            if a>0: lo=b
            else: hi=b
        L,U=s.xl[j],s.xu[j]; ur=hi is not None and s.improves(hi,j,False); lr=lo is not None and s.improves(lo,j,True)
        if ur: U=hi
        if lr: L=lo
        if not(ur or lr): return 0
        nearL,nearU,kL,kU=L,U,0.0,0.0
        def known(v,lower):
            fu=(a>0)!=lower
            if box['doubts'] is None: box['doubts']=(s.actDoubt(i,True),s.actDoubt(i,False))
            total=box['doubts'][0] if fu else box['doubts'][1]; o=s.term(j,a,fu)
            d=s.actDoubt(i,fu,j) if o>0.5*total else total-o
            side=r.hi if fu else r.lo
            if not exact(side): d+=abs(side)
            if not exact(a): d+=abs(a*v)
            rounding=4.0*ulp(d) if d>0 else 0.0
            mine=abs(s.outward(v,lower,i,j,rounding)-v)
            if others is None: return mine
            theirs=others[2] if fu else others[3]
            return mine+max(0.0,theirs)/abs(a)
        if lr: nearL=s.near(True,i,j,others); kL=known(L,True)
        if ur: nearU=s.near(False,i,j,others); kU=known(U,False)
        pl,pu=L,U; n=int(ur)+int(lr)
        if lr:
            L=s.outward(L,True,i,j)
            if not L>s.xl[j]: L,lr,n=s.xl[j],False,n-1
        if ur:
            U=s.outward(U,False,i,j)
            if not U<s.xu[j]: U,ur,n=s.xu[j],False,n-1
        if n<=0: return 0
        if pl>=pu and L<U:
            one=0.5*(pl+pu) if (lr and ur) else (pu if lr else pl); L=U=one
        if L>U and ur!=lr and L-U<=1e-7*max(1.0,abs(L),abs(U)):   # boundsCross, not met on these models (reported below)
            s.crossed=True
            if lr: U=L
            else: L=U
        before=(s.term(j,a,True),s.term(j,a,False)) if box['doubts'] is not None else None
        s.setb(j,L,U)
        if before is not None:
            m,M=box['doubts']
            if before[0]>0.5*m or before[1]>0.5*M: box['doubts']=None
            else: box['doubts']=(m-before[0]+s.term(j,a,True),M-before[1]+s.term(j,a,False))
        def note(v,lower,k):
            w=s.xl[j] if lower else s.xu[j]
            if not(math.isfinite(v) and (v!=w or k>0)): return
            e=[w,v,k]; o=(s.low if lower else s.high)[j]
            if o is not None and o[0]==w:
                e[1]=max(v,o[1]) if lower else min(v,o[1])
                if e[1]!=v: e[2]=o[2]
                elif o[1]==v: e[2]=min(k,o[2])
            (s.low if lower else s.high)[j]=e
            for q in range(len(s.rows)): s.flag[q]=True
        if lr: note(nearL,True,kL)
        if ur: note(nearU,False,kU)
        return n
    def run(s):
        s.crossed=False; passes=0; count=0
        while True:
            n=0
            for i in range(len(s.rows)):
                box={'shift':None,'doubts':None}
                for j in range(2): n+=s.tighten(i,j,box)
            passes+=1; count+=n
            if n==0 or passes>200: return passes,count
    def handed(s,j,upper):
        b=s.xu[j] if upper else s.xl[j]; e=s.high[j] if upper else s.low[j]
        if e is None or e[0]!=b: return b
        plain=min(max(e[1],s.xl[j]),s.xu[j])
        if not e[2]>0: return plain
        if e[2]<=(0.01*1e-7)/max(s.reach[j],1.0): return plain
        return min(up(plain+e[2]),b) if upper else max(down(plain-e[2]),b)
def sibling(x,y):                                        # x in thousandths, as `behindLargeSides` makes it
    eq=(15*x+2*y*1000)/1000
    return Run([Row([0.3,3.0],-inf,(3*x+3*y*10000)/10000),Row([15.0,2.0],eq,eq)],[0.0,y],[1.0,4*y],[15.0,3.0])
if __name__=='__main__':
    r=Run([Row([0.3,3.0],-inf,23310000000.1125),Row([15.0,2.0],15540000005.625,15540000005.625)],[0.0,7770000000.0],[1.0,31080000000.0],[15.0,3.0])
    p=r.run()
    print('94423 passes, ends replaced:',p,'crossing met:',r.crossed)
    print('  working x3 [%r, %r]  printed by the run [0.37493324279785156, 0.3749974568684896]'%(r.xl[0],r.xu[0]))
    print('  working x4 [%r, %r]  printed by the run [7770000000.0, 7770000000.000501]'%(r.xl[1],r.xu[1]))
    print('  as computed x3 lower %r (printed 0.3749333699544271), x4 upper %r (printed 7770000000.0005)'%(r.low[0][1],r.high[1][1]))
    print('  known to: x3',r.low[0][2],r.high[0][2],' x4',r.high[1][2])
    print('  the kit hands on the working ends:',[r.handed(j,u)==(r.xu[j] if u else r.xl[j]) for j in (0,1) for u in (False,True)])
    for name,x,y in (('seed 256',375.0,8670000008.0),('seed 322',375.0,8970000000.0)):
        r=sibling(x,y); p=r.run()
        base=(r.xl[0],r.xu[0],r.xl[1],r.xu[1]); kit=(r.handed(0,False),r.handed(0,True),r.handed(1,False),r.handed(1,True))
        print(name,'passes',p,'crossing met:',r.crossed); print('  S/base hands on',base); print('  the kit hands on',kit,'the same' if base==kit else 'NOT THE SAME')
