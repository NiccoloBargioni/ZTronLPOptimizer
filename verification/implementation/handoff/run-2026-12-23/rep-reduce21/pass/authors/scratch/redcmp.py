"""redcmp.py <before> <after> [<third>]: the models whose reduced problem is not the same, bit for bit; of those, the rows that got more room."""
import sys
def load(p):
    d={}
    for l in open(p):
        f=l.rstrip('\n').split('|')
        if len(f)==9: d[int(f[0])]=f
    return d
A=load(sys.argv[1]); B=load(sys.argv[2])
diff=[s for s in A if s in B and A[s][1:]!=B[s][1:]]
print(len(A),len(B),'models;',len(diff),'with another reduced problem')
open(sys.argv[2]+'.differ','w').write(','.join(map(str,sorted(diff))))
