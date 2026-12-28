"""notes.py <@@Q with notes> <family log>: how many models have the note, by how the first run ends, and in blocks; who has it and no second run."""
import sys,collections
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/scratch')
from fam import load,loadq
q=loadq(sys.argv[1]); f=load(sys.argv[2]); note={}
for l in open(sys.argv[1],errors='replace'):
    if l.startswith('@@Q '):
        p=dict(x.split('=',1) for x in l.split()[1:]); note[int(p['seed'])]=int(p.get('note',0))
lo=min(note); print('note set on',sum(note.values()),'of',len(note))
print('by the end (dual, after)',dict(collections.Counter(q[s]['dual'][0]+'/'+q[s]['dual'][7] for s in note if note[s])))
for size in(1000,2000,4000,6000,8000,12000,24000): print('   the first',size,':',sum(note[s] for s in range(lo,lo+size)))
twice={k:sorted(s for s in q if q[s][k][7]!='-') for k in('dual','primal')}
print('ran twice',{k:len(v) for k,v in twice.items()},'all with the note:',all(note[s] for v in twice.values() for s in v))
fam=collections.Counter(f[s]['fam'] for s in note if note[s]); print('by family',dict(sorted(fam.items())))
print('dual twice',twice['dual']); print('primal only',sorted(set(twice['primal'])-set(twice['dual'])),'dual only',sorted(set(twice['dual'])-set(twice['primal'])))
