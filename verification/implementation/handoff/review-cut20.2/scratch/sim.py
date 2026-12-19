import math
from fractions import Fraction as F
inf=math.inf; nan=math.nan
SCP=2.0**-968
def nu(x): return math.nextafter(x, inf)
def nd(x): return math.nextafter(x,-inf)
def fma(x,y,z):  # x*y+z rounded once
    if not all(map(math.isfinite,(x,y,z))): return x*y+z
    return float(F(x)*F(y)+F(z))
def issub(x): return x!=0 and math.isfinite(x) and abs(x)<2.0**-1022
def sumRem(x,y,s):
    yp=s-x; xp=s-yp; return (x-xp)+(y-yp)
def sumUp(x,y):
    s=x+y; return nu(s) if sumRem(x,y,s)>0 else s
def qUp(x,y):
    try: q=x/y
    except ZeroDivisionError: q=math.copysign(inf,x) if x!=0 else nan
    if x==0: return q
    unc = q*y<SCP or issub(q)
    return nu(q) if (fma(-q,y,x)>0 or unc) else q
def qDown(x,y, mut=set()):
    try: q=x/y
    except ZeroDivisionError: q=inf if x>0 else nan
    if x==0 or not math.isfinite(q) or q==0: return q
    unc = q*y<SCP or issub(q)
    if 'qd_nounc' in mut: unc=False
    r=fma(-q,y,x)
    cond = (r<=0) if 'qd_le' in mut else (r<0)
    return nd(q) if (cond or unc) else q
def floor(x): return float(math.floor(x)) if math.isfinite(x) else x
def mirRow(coefs, weights, rhs, delta, mut=frozenset()):
    def qDs(x,y): return qDown(x,y,mut) if x>=0 else -qUp(-x,y)
    def qUs(x,y): return qUp(x,y) if x>=0 else -qDown(-x,y,mut)
    if not (delta>0 and math.isfinite(delta) and math.isfinite(rhs)): return None
    beta = rhs/delta if 'beta_near' in mut else qUs(rhs,delta)
    if not math.isfinite(beta): return None
    k=floor(beta)
    if 'f_down' in mut: f=-sumUp(k,-beta)
    elif 'f_near' in mut: f=beta-k
    else: f=sumUp(beta,-k)
    if 'win_excl' in mut:
        if not (f>0.05 and f<0.95): return None
    elif 'win_lo_excl' in mut:
        if not (f>0.05 and f<=0.95): return None
    elif 'win_hi_excl' in mut:
        if not (f>=0.05 and f<0.95): return None
    else:
        if not (f>=0.05 and f<=0.95): return None
    restUp=sumUp(1,-f); restDown=-sumUp(f,-1)
    if 'rest_wrong' in mut: restUp,restDown=restDown,restUp
    if 'rest_share_wrong' in mut: restUp=restDown
    if 'rest_w_wrong' in mut: restDown=sumUp(1,-f)
    G=[]
    for a in coefs:
        ratio = a/delta if 'ratio_near' in mut else qDs(a,delta)
        if not math.isfinite(ratio): return None
        n=floor(ratio)
        if 'g_up' in mut: g=sumUp(ratio,-n)
        elif 'g_near' in mut: g=ratio-n
        else: g=-sumUp(n,-ratio)
        c=n
        if (g>=f) if 'ge' in mut else (g>f):
            ex = sumUp(g,-f) if 'ex_up' in mut else -sumUp(f,-g)
            sh = ex/restUp if 'share_near' in mut else qDown(ex,restUp,mut)
            c = n+sh if 'sum_near' in mut else -sumUp(-n,-sh)
        if not math.isfinite(c): return None
        G.append(c)
    W=[]
    for w in weights:
        if not (w>=0 and math.isfinite(w)): return None
        if 'w_near' in mut: ww=(w/delta)/restDown
        else: ww=qUp(qUp(w,delta),restDown)
        if not math.isfinite(ww): return None
        W.append(ww)
    return (G,W,k)
