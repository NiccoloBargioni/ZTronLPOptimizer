"""zzf.py <log>: the lines @@F of the diagnosis, tallied by limit."""
import sys,collections
def out(t):
    a=t.split(','); return (a[0],float(a[1]),float(a[2]))
def close(x,y): return abs(x-y)<=1e-6*max(1,abs(y))
C=collections.defaultdict(collections.Counter); L=collections.defaultdict(list); N=collections.defaultdict(lambda:[0,0,0,0])
for l in open(sys.argv[1],errors='replace'):
    if not l.startswith('@@F '): continue
    p=l.split(); f={}
    k=None
    for t in p[1:]:
        if t=='->': continue
        if '=' in t: k,v=t.split('=',1); f[k]=[v]
        else: f[k].append(t)
    if 'size' not in f or 'nodes' not in f: continue
    lim=f['limit'][0]; d=out(f['default'][0]); n=[int(x) for x in f['nodes'][0].split(',')]
    for q in range(4): N[lim][q]+=n[q]
    for who in('dual','primal'):
        a,b=out(f[who][0]),out(f[who][1])
        key=(who,a[0],b[0]); note='';
        if a[0]=='optimal' and b[0]=='optimal':
            note='same' if close(b[1],a[1]) else 'moved'
        fa=a[0]==d[0] and (a[0]!='optimal' or close(a[1],d[1])); fb=b[0]==d[0] and (b[0]!='optimal' or close(b[1],d[1]))
        note+=' '+('as default' if fa else 'not as default')+' -> '+('as default' if fb else 'not as default')
        C[lim][key+(note,)]+=1
        if a[0]!=b[0] or 'moved' in note or fa!=fb: L[(lim,)+key+(note,)].append((int(f['seed'][0]),a[1],b[1],d[0],d[1],b[2]))
for lim in C:
    print('limit',lim,'models whose reduced problem differs:',sum(v for k,v in C[lim].items() if k[0]=='dual'),'nodes dual %d -> %d, primal %d -> %d'%tuple(N[lim]))
    for k,v in sorted(C[lim].items(),key=lambda t:(t[0][0],-t[1])): print('  %6d'%v,k)
if len(sys.argv)>2:
    for k,v in sorted(L.items()):
        if k[0]!=sys.argv[2]: continue
        print(k,len(v))
        for t in v[:int(sys.argv[3]) if len(sys.argv)>3 else 30]: print('      ',t)
