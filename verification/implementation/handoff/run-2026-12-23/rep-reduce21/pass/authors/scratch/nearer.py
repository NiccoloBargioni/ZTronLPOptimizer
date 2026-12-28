"""nearer.py <before> <after> <exact>: for each answer behind presolve .reduce that moved by more than 1e-9 or changed its status: the
exact optimum of the numbers as typed, how far the answer was from it before and after (relative to max(1,|optimum|))."""
import sys,re
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/scratch')
from fam import load
a,b=load(sys.argv[1]),load(sys.argv[2]); ex={}
for l in open(sys.argv[3]):
    p=l.split('|'); s=int(p[0]); t=p[1].split(); st=p[2].split(); ex[s]=(t[1],None if t[2]=='-' else float(t[2]),st[1],None if st[2]=='-' else float(st[2]))
n=near=far=0; worst=(0,0); worsto=(0,0)
for s in sorted(ex):
    for f in ('son','sonp'):
        if f not in a[s]: continue
        x,y=a[s][f],b[s][f]
        if x[0]==y[0] and abs(x[1]-y[1])<=1e-9*max(1,abs(x[1]),abs(y[1])): continue
        t=ex[s]; n+=1
        if t[1] is None: print(s,f,x[:2],'->',y[:2],'typed',t[:2],'stored',t[2:]); continue
        d=max(1,abs(t[1])); o=abs(x[1]-t[1])/d if x[1]==x[1] else float('inf'); w=abs(y[1]-t[1])/d if y[1]==y[1] else float('inf')
        if w<=o: near+=1
        else: far+=1
        if x[0]=='optimal' and o>worsto[0]: worsto=(o,s)
        if y[0]=='optimal' and w>worst[0]: worst=(w,s)
        if x[0]!=y[0] or w>3e-7 or o>1e-6: print(s,f,x[0],x[1],'->',y[0],y[1],'typed',t[1],'stored',t[3],'off before %.2g after %.2g'%(o,w))
print(n,'answers moved;',near,'nearer to the typed optimum or as near,',far,'further; the furthest "optimal" before %.3g (seed %d), after %.3g (seed %d)'%(*worsto,*worst))
