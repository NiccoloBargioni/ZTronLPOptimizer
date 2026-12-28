"""changes.py <@@Q before> <@@Q after> <family log of before>: every answer behind .reduce that is another one after the repair,
beside the default search's; how many models ran twice, of which kind, and what was taken; how many have the note."""
import sys,collections
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/scratch')
from fam import load,loadq
a,b,f=loadq(sys.argv[1]),loadq(sys.argv[2]),load(sys.argv[3])
print(len(a),len(b),len(f),'models')
note={}
for l in open(sys.argv[2],errors='replace'):
    if l.startswith('@@Q ') and ' note=' in l:
        p=dict(x.split('=',1) for x in l.split()[1:]); note[int(p['seed'])]=int(p['note'])
if note: print('note set on',sum(note.values()),'of',len(note))
def num(x): return float(x) if x not in('nil','nan') else float('nan')
for k,key in(('dual','soff'),('primal','soffp')):
    twice=[s for s in b if int(b[s][k][5])]
    kinds=collections.defaultdict(list)
    for s in twice: kinds[(a[s][k][0],b[s][k][0],b[s][k][7])].append(s)
    print('==',k,': ran twice',len(twice),'| first run ended:',dict(collections.Counter(b[s][k][8] for s in twice)))
    for x,v in sorted(kinds.items(),key=lambda t:-len(t[1])): print('   ',len(v),'before %s, after %s, taken %s'%x,v[:10])
    cost=sum(int(b[s][k][4]) for s in b)-sum(int(a[s][k][4]) for s in a); print('    nodes more',cost)
    ch=[s for s in sorted(a) if a[s][k][:2]!=b[s][k][:2]]
    print('  changed answers',len(ch))
    bad=0
    for s in ch:
        d=f[s].get(key) or f[s]['soff']; x,y=a[s][k],b[s][k]
        same=(y[0].split(':')[0]==d[0].split(':')[0]) and (y[0].split(':')[0] in('infeasible','unbounded','infeasibleOrUnbounded') or abs(num(y[1])-num(d[1]))<=1e-6*max(1,abs(num(d[1]))))
        bad+=not same
        print('   ',s,'before',x[0],x[1],'| after',y[0],y[1],'miss',y[2],'taken',y[7],'| default',d[0],d[1],'' if same else '  <-- NOT THE DEFAULT\'S')
    print('  after not the default\'s',bad)
    # without a proof after, and what the default has
    left=collections.defaultdict(list)
    for s in sorted(b):
        d=f[s].get(key) or f[s]['soff']; y=b[s][k]
        if (y[0].split(':')[0],d[0].split(':')[0]) not in(('optimal','optimal'),('infeasible','infeasible'),('unbounded','unbounded'),('infeasibleOrUnbounded','unbounded')): left[(y[0],d[0])].append(s)
    for x,v in sorted(left.items(),key=lambda t:-len(t[1])): print('   left',len(v),x,v[:16],'with note',sum(note.get(s,0) for s in v) if note else '')
