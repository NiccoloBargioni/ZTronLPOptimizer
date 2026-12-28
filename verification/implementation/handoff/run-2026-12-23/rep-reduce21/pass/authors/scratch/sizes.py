"""sizes.py <fix-out log> <kit log>: the reduced problems of the family and the nodes of the models with an end that is open."""
import sys,re
def load(p):
    t=[0,0,0]; f={}
    for l in open(p):
        if l.startswith('@@P'):
            a=[int(x) for x in re.search(r'all \[([^\]]*)\]',l).group(1).split(',')]; t=[x+y for x,y in zip(t,a)]
        elif l.startswith('@@F'):
            s=int(re.search(r'seed=(\d+)',l).group(1)); n=[int(x) for x in re.search(r'nodes=([\d,]+)',l).group(1).split(',')]
            z=re.search(r'size=(\d+)x(\d+)',l); f[s]=(n[0],n[2],int(z.group(1)),int(z.group(2)),re.search(r'dual=(\w+)',l).group(1),re.search(r'primal=(\w+)',l).group(1))
    return t,f
(ta,a),(tb,b)=load(sys.argv[1]),load(sys.argv[2])
print('models, columns, rows of the reduced problems: before',ta,'after',tb)
both=sorted(set(a)&set(b)); print('models with nodes: before',len(a),'after',len(b),'both',len(both))
print('nodes, dual: before',sum(a[s][0] for s in both),'after',sum(b[s][0] for s in both),'| primal: before',sum(a[s][1] for s in both),'after',sum(b[s][1] for s in both))
m=[(s,a[s],b[s]) for s in both if a[s][:4]!=b[s][:4]]
print(len(m),'of them with other nodes or another size'); 
for x in m[:20]: print('  ',x)
