"""same.py <@@Q before> <@@Q after>: a model whose first run ends optimal before has the same status and objective, bit for bit, after."""
import sys,collections
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/scratch')
from fam import loadq
a,b=loadq(sys.argv[1]),loadq(sys.argv[2]); print(len(a),len(b),'models')
for k in('dual','primal'):
    opt=[s for s in a if a[s][k][0]=='optimal']; moved=[s for s in opt if a[s][k][:3]!=b[s][k][:3]]
    print(k,'optimal before',len(opt),'| moved (status, objective or miss)',len(moved),moved[:20])
    c=collections.defaultdict(list)
    for s in a:
        if a[s][k][:2]!=b[s][k][:2]: c[(a[s][k][0],'->',b[s][k][0])].append(s)
    for x,v in sorted(c.items(),key=lambda t:-len(t[1])): print('    changed',len(v),' '.join(x),v[:12])
    print('    before by kind',dict(collections.Counter(r[k][0] for r in a.values())))
