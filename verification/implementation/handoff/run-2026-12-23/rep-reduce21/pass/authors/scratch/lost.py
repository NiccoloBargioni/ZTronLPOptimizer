"""lost.py <log>...: the models that .reduce calls infeasible (or leaves without an optimum) where the default search has an optimum, and the other way."""
import sys,collections
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/scratch')
from fam import load
for p in sys.argv[1:]:
    d=load(p); 
    for one,two in (('son','soff'),('sonp','soffp')):
        c=collections.defaultdict(list)
        for s,r in d.items():
            if one in r and two in r and r[one][0]!=r[two][0]: c[(r[one][0],r[two][0])].append(s)
        print(p.split('/')[-1],one,'|',two,{f'{k[0]} for {k[1]}':(len(v),sorted(v)[:12]) for k,v in sorted(c.items())})
