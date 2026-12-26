"""How many of the 200 siblings of model 94423 have a box, as S/base and as the kit hand it on, that leaves the one point of the typed numbers out."""
import io,contextlib,runpy
from fractions import Fraction as F
out=io.StringIO()
with contextlib.redirect_stdout(out): G=runpy.run_path('replica_siblings.py')
M,Gen,MASK=G['M'],G['Gen'],G['MASK']
cut={'S/base':[],'kit':[]}; lost=(256,322); depth={}
for seed in range(0,400,2):
    g=Gen((seed*2654435761+0x944)&MASK)
    y=float(g.integer(100,900))*1e7+float(g.integer(0,9)); x=[375.0,250.0,625.0,800.0][g.integer(0,3)]
    r=M.sibling(x,y); r.run(); X,Y=F(x)/1000,F(y)
    for name,b in (('S/base',(r.xl[0],r.xu[0],r.xl[1],r.xu[1])),('kit',(r.handed(0,False),r.handed(0,True),r.handed(1,False),r.handed(1,True)))):
        out=max(F(b[0])-X,X-F(b[1]),F(b[2])-Y,Y-F(b[3]))
        if out>0: cut[name].append(seed); depth[(name,seed)]=float(out)
for name in cut:
    d=[depth[(name,s)] for s in cut[name]]
    print(name+': the box leaves the typed point out on',len(cut[name]),'of 200, by %.3g to %.3g; more than 1e-9 out: %d'%(min(d),max(d),sum(v>1e-9 for v in d)))
big={n:[s for s in cut[n] if depth[(n,s)]>1e-9] for n in cut}
print('the same seeds in both, out by more than 1e-9:',big['S/base']==big['kit'],'; 256 and 322 among them:',[s in big['kit'] for s in lost],[depth.get(('kit',s)) for s in lost])
