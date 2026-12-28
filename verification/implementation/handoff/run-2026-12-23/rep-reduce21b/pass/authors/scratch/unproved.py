"""unproved.py <family log>: .reduce without a proved answer against the default search."""
import sys,collections
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/scratch')
from fam import load
d=load(sys.argv[1]); print(len(d),'models')
for a,b in (('son','soff'),('sonp','soffp')):
    c=collections.defaultdict(list)
    for s,r in sorted(d.items()):
        if a in r: c[(r[a][0],r[b][0])].append(s)
    print(a,'against',b)
    for k,v in sorted(c.items(),key=lambda x:-len(x[1])): print('   ',len(v),k,v[:14] if len(v)<3000 else '')
    for k,v in c.items():
        if k[0]=='feasible' and k[1] in('optimal','feasible'):
            for s in v[:60]:
                x,y=d[s][a],d[s][b]; p1,p2=float(x[1]),float(y[1]); print('      ',s,k,x[1],y[1],'second minus first over size %.3g'%((p2-p1)/max(1,abs(p1))),'miss',x[2],y[2])
