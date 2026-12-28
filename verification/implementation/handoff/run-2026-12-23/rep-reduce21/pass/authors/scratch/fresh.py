"""fresh.py <log>: on seeds that were not looked at: where .reduce and the default search differ, by kind; the seeds of the kinds that would be a loss."""
import sys,collections
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/scratch')
from fam import load
d=load(sys.argv[1]); print(len(d),'models')
ask=set()
for one,two in (('son','soff'),('sonp','soffp')):
    c=collections.defaultdict(list); far=[]
    for s,r in d.items():
        if one not in r or two not in r: continue
        x,y=r[one],r[two]
        if x[0]!=y[0]: c[(x[0],y[0])].append(s)
        elif x[0]=='optimal' and abs(x[1]-y[1])>1e-6*max(1,abs(x[1]),abs(y[1])): far.append((s,x[1],y[1]))
    print(one,{f'{k[0]} for {k[1]}':len(v) for k,v in sorted(c.items())},'| both optimal and further apart than the allowance:',len(far))
    for k,v in c.items():
        if k[1]=='optimal' or k[0]=='infeasible' or k[1]=='infeasible': ask|=set(v); print('   ',k,sorted(v))
    for f in sorted(far): print('   ',f); ask.add(f[0])
print('ASK',','.join(map(str,sorted(ask))))
