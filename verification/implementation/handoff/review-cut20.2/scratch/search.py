import sys, random; sys.path.insert(0,'.')
from sim import *
def exact(a_list,w_list,b,d):
    beta=F(b)/F(d); k=math.floor(beta); f=beta-k
    G=[]
    for a in a_list:
        r=F(a)/F(d); n=math.floor(r); g=r-n
        G.append(n + (max(F(0),g-f)/(1-f)))
    W=[F(w)/F(d)/(1-f) for w in w_list]
    return G,W,k,f
def check(a_list,w_list,b,d,mut):
    r=mirRow(a_list,w_list,b,d,mut)
    if r is None: return None
    G,W,k,f=exact(a_list,w_list,b,d)
    bad=[]
    for i,(c,e) in enumerate(zip(r[0],G)):
        if F(c)>e: bad.append(('coef',i,c,float(e)))
    for i,(c,e) in enumerate(zip(r[1],W)):
        if F(c)<e: bad.append(('w',i,c,float(e)))
    if r[2]!=k: bad.append(('k',r[2],k))
    return bad
random.seed(1)
def rnd():
    kind=random.random()
    if kind<0.3: return random.choice([1,-1])*random.uniform(0,10)
    if kind<0.5: return random.choice([1,-1])*round(random.uniform(0,10),random.randint(1,3))
    if kind<0.6: return random.choice([1,-1])*10**random.uniform(-20,0)
    if kind<0.7: return random.choice([1,-1])*random.uniform(0,1e6)
    return random.choice([1,-1])*random.randint(1,30)/random.choice([3,7,10,6,9,11])
muts=['', 'f_down','f_near','ratio_near','ex_up','share_near','sum_near','rest_wrong','rest_share_wrong','rest_w_wrong','ge']
found={m:None for m in muts}; cnt={m:0 for m in muts}
for it in range(60000):
    a=rnd(); w=abs(rnd()); b=rnd(); d=random.choice([1,3,0.9,0.7,6,7,abs(rnd()) or 1])
    for m in muts:
        bad=check([a],[w],b,d,frozenset([m]) if m else frozenset())
        if bad:
            cnt[m]+=1
            if found[m] is None: found[m]=((a,w,b,d),bad)
for m in muts: print(m or 'ORIGINAL', cnt[m], found[m])
