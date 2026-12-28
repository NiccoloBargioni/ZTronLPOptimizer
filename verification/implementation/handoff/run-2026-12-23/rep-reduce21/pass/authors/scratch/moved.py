"""moved.py <before> <after>: the seeds whose answer behind presolve .reduce moved by more than 1e-9 (relative) or changed its status."""
import sys
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/scratch')
from fam import load
a,b=load(sys.argv[1]),load(sys.argv[2]); out=set()
for s in a:
    for f in ('son','sonp','ron','roff'):
        if f in a[s] and f in b[s]:
            x,y=a[s][f],b[s][f]
            if x[0]!=y[0] or abs(x[1]-y[1])>1e-9*max(1,abs(x[1]),abs(y[1])): 
                if f in('son','sonp'): out.add(s)
print(' '.join(map(str,sorted(out))))
