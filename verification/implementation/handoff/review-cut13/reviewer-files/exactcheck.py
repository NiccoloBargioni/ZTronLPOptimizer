import re,sys
from fractions import Fraction as F
for line in open(sys.argv[1]):
    if 'EXACT' not in line: continue
    m=re.search(r'model (\d+) row (\d+) lower (\S+) cols \[([^\]]*)\] coefs \[([^\]]*)\] x \[([^\]]*)\]',line)
    k,i,lo,cols,coefs,xs=m.groups()
    fl=lambda s: F(float.fromhex(s.strip().strip('"')))
    cols=[int(c) for c in cols.split(',')]
    coefs=[fl(c) for c in coefs.split(',')]
    xs=[fl(c) for c in xs.split(',')]
    act=sum(a*xs[j] for a,j in zip(coefs,cols))
    big=max([abs(fl(lo))]+[abs(a*xs[j]) for a,j in zip(coefs,cols)])
    print(k,i,'exact violation',float(fl(lo)-act),'relative to largest term',float((fl(lo)-act)/max(1,big)))
