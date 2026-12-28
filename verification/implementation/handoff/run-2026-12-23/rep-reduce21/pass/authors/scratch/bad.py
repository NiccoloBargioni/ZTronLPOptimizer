"""bad.py <before> <after>: the models that the family's own test flags, by kind (search: .reduce against the default search), and which are gone or new."""
import sys,re,collections
def load(p):
    d={}
    for l in open(p):
        if l.startswith('@@R'):
            m=re.search(r' bad=(\S+)',l)
            if m: d[int(re.search(r'seed=(\d+)',l).group(1))]=set(m.group(1).split('+'))
    return d
a,b=load(sys.argv[1]),load(sys.argv[2])
kinds=sorted(set().union(*a.values(),*b.values()))
print('flagged: before',len(a),'after',len(b))
for k in kinds:
    x={s for s in a if k in a[s]}; y={s for s in b if k in b[s]}
    print(f'{k}: before {len(x)} after {len(y)}; gone {sorted(x-y)[:20]}; new {sorted(y-x)[:20]}')
