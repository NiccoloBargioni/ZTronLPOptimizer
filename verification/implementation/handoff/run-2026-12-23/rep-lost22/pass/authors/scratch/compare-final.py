# the 11,640 default solves of the final sources (logs/final) against those of before (logs/before) and of the build before (logs/after)
import glob
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/logs/'
def load(d):
    o={}
    for f in glob.glob(S+d+'/baseline-*.txt'):
        for l in open(f):
            p=l.split(); o[(int(p[0]),p[1],p[2])]=p
    return o
B,A,F=load('before'),load('after'),load('final')
keys=[k for k in B if k[2]=='P']
print('solves',len(keys),'final',len(F),'all there',all(k in F for k in keys))
same=moved=lost=new=0; worst=0.0; news=[]; still=[]
for k in keys:
    b,f=B[k],F[k]
    if b[3]=='optimal':
        if f[3]!='optimal': lost+=1; print('LOST',k,f); continue
        if b[4]==f[4] and b[5:8]==f[5:8] and b[9:11]==f[9:11]: same+=1
        else: moved+=1; print('moved',k,'objective',b[4],f[4],'iterations',b[5],f[5],'off before',b[8],'off now',f[8],f[12])
        if float(f[8])>1e-6: print('OFF',k,f)
    elif f[3]=='optimal':
        new+=1; news.append((k[0],k[1],f[12],float(f[8]))); worst=max(worst,float(f[8]))
    else: still.append((k[0],k[1],b[3][:40],f[3][:40]))
print('optimal before and the same to the bit',same,'moved',moved,'lost',lost,'new',new,'worst new',worst,'by step',{w:sum(1 for n in news if n[2]==w) for w in set(n[2] for n in news)})
print('still without an answer',still)
def family(s): return 'finding' if s>=5000 else 'item95'
for fam in ('finding','item95'):
    for m in ('dual','primal'):
        ks=[k for k in keys if family(k[0])==fam and k[1]==m]
        print(fam,m,len(ks),'without an answer before',sum(B[k][3]!='optimal' for k in ks),'now',sum(F[k][3]!='optimal' for k in ks))
rule=[k for k in keys if family(k[0])=='finding' and k[1]==('dual' if k[0]%2==0 else 'primal')]
print('the count of the finding',len(rule),'before',[k[0] for k in rule if B[k][3]!='optimal'].__len__(),'now',[k[0] for k in rule if F[k][3]!='optimal'])
sec=lambda d,ks: sum(float(d[k][11]) for k in ks); it=lambda d,ks: sum(int(d[k][5]) for k in ks)
both=[k for k in keys if B[k][3]=='optimal' and F[k][3]=='optimal']
print('seconds before %.0f after %.0f final %.0f; iterations %d %d %d'%(sec(B,keys),sec(A,keys),sec(F,keys),it(B,keys),it(A,keys),it(F,keys)))
print('answered both: seconds before %.0f final %.0f; iterations %d %d'%(sec(B,both),sec(F,both),it(B,both),it(F,both)))
print('final against the build before, different:',[(k,A[k][3][:20],F[k][3][:20],A[k][5],F[k][5]) for k in keys if A[k][3:8]!=F[k][3:8] or A[k][9:11]!=F[k][9:11]])
top=sorted(keys,key=lambda k:float(F[k][11])-float(B[k][11]),reverse=True)[:4]
print('largest growth in time',[(k[0],k[1],B[k][11],F[k][11],B[k][5],F[k][5],F[k][3][:12]) for k in top])
