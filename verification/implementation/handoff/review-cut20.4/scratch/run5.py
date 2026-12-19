import sys, random; sys.path.insert(0,'.')
from model import *
def exact(a,w,rhs,d):
    d=F(d); beta=F(rhs)/d; k=math.floor(beta); f=beta-k
    if not (F(0.05)<=f<=F(0.95)): return None
    G=[]
    for c in a:
        ab=F(c)/d; n=math.floor(ab); g=ab-n
        G.append(n+(max(0,g-f)/(1-f)))
    return (G,[F(x)/(d*(1-f)) for x in w],k)
random.seed(3); shown=0
for it in range(300000):
    n=random.choice([2,3])
    a=[random.choice([-3,-1.5,-1,0.75,1,1.5,2,3,0.3,0.6,0.9,1.2]) for _ in range(n)]
    u=[5]*n; xi=[random.choice([k/8 for k in range(1,40)]) for _ in range(n)]
    rhs=random.choice([k/10 for k in range(1,40)])
    ds=divisors(a,u,xi)
    rows=[(d,exact(a,[],rhs,d),mirRow(a,u,[],rhs,d)) for d in ds]
    rows=[r for r in rows if r[1] is not None]
    for i in range(len(rows)):
        for j in range(i+1,len(rows)):
            if rows[i][1]==rows[j][1]:
                ei=efficacy(rows[i][2],xi,[]); ej=efficacy(rows[j][2],xi,[])
                if ei!=ej and ei>0:
                    big,small=(rows[i],rows[j]) if rows[i][0]>rows[j][0] else (rows[j],rows[i])
                    if efficacy(big[2],xi,[])<efficacy(small[2],xi,[]) and shown<2:
                        shown+=1; print('a',a,'rhs',rhs,'x',xi,'list',ds,'big',big[0],big[2],efficacy(big[2],xi,[]),'small',small[0],small[2],efficacy(small[2],xi,[]),'answer',best(a,u,[],rhs,xi,[])[1])
    if shown>=2: break
