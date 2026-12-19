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
