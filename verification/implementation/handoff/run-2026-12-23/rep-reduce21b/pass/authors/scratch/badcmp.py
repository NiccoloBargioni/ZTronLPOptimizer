import sys
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/scratch')
from fam import load
a,b=load(sys.argv[1]),load(sys.argv[2])
B=lambda d:{s:r['bad'] for s,r in d.items() if r['bad'] not in('','-')}
x,y=B(a),B(b)
print('named by the family test: before',len(x),'after',len(y)); print('gone',{s:x[s] for s in x if s not in y}); print('new',{s:y[s] for s in y if s not in x}); print('other word',{s:(x[s],y[s]) for s in x if s in y and x[s]!=y[s]})
