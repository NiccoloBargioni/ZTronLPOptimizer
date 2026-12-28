# compare.py <before folder> <after folder>: the 23,280 solves one by one
import sys,glob,collections,struct
def load(d):
    out={}
    for f in glob.glob(d+'/baseline-*.txt'):
        for l in open(f):
            p=l.split()
            if len(p)<12: continue
            out[(int(p[0]),p[1],p[2])]=p
    return out
B=load(sys.argv[1]); A=load(sys.argv[2])
assert set(A)==set(B) and len(B)==23280,(len(A),len(B))
def num(bits): return struct.unpack('>d',bytes.fromhex(bits.rjust(16,'0')))[0]
fam=lambda s:'finding' if s>=5000 else 'item95'
same=moved=0; status=[]; objective=[]; more=[]; back=[]; still=[]; how=collections.Counter()
for k in sorted(B):
    b,a=B[k],A[k]; tag=a[12] if len(a)>12 else '?'
    if b[3]=='optimal':
        if a[3]!='optimal': status.append((k,a[3][:60])); continue
        if b[4:8]==a[4:8] and b[9:11]==a[9:11]: same+=1
        else:
            moved+=1; x,y=num(b[4]),num(a[4]); r=abs(x-y)/max(1,abs(x)); objective.append((k,r,b[5],a[5],tag))
    else:
        how[(k[2],tag,'optimal' if a[3]=='optimal' else 'lost')]+=1
        if a[3]=='optimal': back.append((k,float(a[8]),b[3][:40],int(b[5]),int(a[5]),tag))
        else:
            still.append((k,b[3],a[3],int(b[5]),int(a[5]),tag))
print('optimal before: the same to the bit (status, objective, counts, point, duals)',same,'| moved',len(objective),'| no longer optimal',status)
for o in objective[:20]: print('   moved',o)
print('without an answer before:',len(back)+len(still),'| answered now',len(back),'| still without',len(still))
print('   worst of the new answers, relative to the planted optimum:',max(b[1] for b in back) if back else None,'| off by more than 1e-6:',[b for b in back if not b[1]<=1e-6])
print('   by how:',dict(how))
for pre in 'PN':
    for f in ('finding','item95'):
        for m in ('dual','primal'):
            n=[k for k in B if k[2]==pre and k[1]==m and fam(k[0])==f]
            print('   %s %s %-6s of %d: without an answer %d -> %d'%({'P':'default','N':'without presolve'}[pre],f,m,len(n),sum(B[k][3]!='optimal' for k in n),sum(A[k][3]!='optimal' for k in n)))
L=[s for s in {k[0] for k in B} if s>=5000]
fd=[(s,'dual' if s%2==0 else 'primal','P') for s in L]
print('   the finding\'s count (even dual, odd primal), of %d: %d -> %d, now %s'%(len(fd),sum(B[k][3]!='optimal' for k in fd),sum(A[k][3]!='optimal' for k in fd),sorted((k[0],k[1],A[k][3][:46]) for k in fd if A[k][3]!='optimal')))
lostNright=[k for k in B if k[2]=='P' and A[k][3]!='optimal' and A[(k[0],k[1],'N')][3]=='optimal']
print('   default without an answer now although the solve without presolve has one now:',lostNright)
print('still without an answer, default:'); 
for s in still:
    if s[0][2]=='P': print('   ',s[0],'|',s[1][:50],'->',s[2][:50],s[3],'->',s[4],s[5])
c=collections.Counter()
for s in still:
    if s[0][2]=='N': c[(s[1][:44],s[2][:44])]+=1
print('still without an answer, without presolve:'); 
for k,v in c.most_common(): print('   ',v,k)
sb=sum(float(p[11]) for p in B.values()); sa=sum(float(p[11]) for p in A.values())
ib=sum(int(p[5]) for p in B.values()); ia=sum(int(p[5]) for p in A.values())
print('seconds in all %.0f -> %.0f, iterations %d -> %d'%(sb,sa,ib,ia))
ob=[k for k in B if B[k][3]=='optimal']; print('  of the solves optimal before: seconds %.0f -> %.0f, iterations %d -> %d'%(sum(float(B[k][11]) for k in ob),sum(float(A[k][11]) for k in ob),sum(int(B[k][5]) for k in ob),sum(int(A[k][5]) for k in ob)))
lb=[k for k in B if B[k][3]!='optimal']; print('  of the others: seconds %.0f -> %.0f, iterations %d -> %d'%(sum(float(B[k][11]) for k in lb),sum(float(A[k][11]) for k in lb),sum(int(B[k][5]) for k in lb),sum(int(A[k][5]) for k in lb)))
d=sorted(((int(A[k][5])-int(B[k][5]),k) for k in B),reverse=True)[:10]; print('  most iterations more:',d)
