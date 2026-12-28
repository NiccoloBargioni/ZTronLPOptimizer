"""famcmp.py <family log before> <family log after>: every field of the family's own test, model by model."""
import sys,collections
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/scratch')
from fam import load
NAME={'son':'.reduce, dual','sonp':'.reduce, primal','soff':'default, dual','soffp':'default, primal','aut':'Automatic()','roff':'relaxation, default','ron':'relaxation, reduced','xon':'LP full with','xdef':'LP default','xno':'LP without'}
a,b=load(sys.argv[1]),load(sys.argv[2]); print(len(a),len(b),'models')
for k in NAME:
    both=[s for s in a if k in a[s] and k in b.get(s,{})]; miss=[s for s in a if (k in a[s])!=(k in b.get(s,{}))]
    d=[s for s in both if a[s][k][:3]!=b[s][k][:3]]
    opt=[s for s in both if a[s][k][0]=='optimal']; mo=[s for s in opt if a[s][k][:3]!=b[s][k][:3]]
    print('%-22s %7d models, %5d differ, in one log only %d; optimal before %d, of these moved %d %s'%(NAME[k],len(both),len(d),len(miss),len(opt),len(mo),mo[:8]))
print('bad before',sum(1 for r in a.values() if r['bad'] not in('','-')),'after',sum(1 for r in b.values() if r['bad'] not in('','-')))
