"""optimal-with-note.py: models "optimal" behind .reduce whose presolve set the note, against the default search's optimum."""
import sys
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/scratch')
from fam import load,loadq
for q,f in ((sys.argv[1],sys.argv[2]),(sys.argv[3],sys.argv[4])):
    a=loadq(q); d=load(f); note={}
    for l in open(q,errors='replace'):
        if l.startswith('@@Q '):
            p=dict(x.split('=',1) for x in l.split()[1:]); note[int(p['seed'])]=int(p['note'])
    for k in('dual','primal'):
        off=[]; n=0; other=[]
        for s in a:
            if not note[s] or a[s][k][0]!='optimal' or a[s][k][7]!='-': continue
            x=d[s]['soff']
            if x[0]!='optimal': other.append((s,x[0])); continue
            n+=1; p,r=float(a[s][k][1]),float(x[1]); e=(p-r)/max(1,abs(r))
            off.append((abs(e),e,s))
        off.sort(reverse=True)
        print(k,'optimal in both with the note',n,'| beyond 1e-6:',[(s,'%.2g'%e) for m,e,s in off if m>1e-6],'| largest',[(s,'%.2g'%e) for m,e,s in off[:4]],'| default another word',other[:8],len(other))
