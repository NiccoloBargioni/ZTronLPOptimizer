# partial23.py <before> <after>: compare23's core on the chunks that are done, while the rest still runs
import glob,sys,os,struct
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/logs/'
def load(d,names):
    o={}
    for n in names:
        for l in open(S+d+'/'+n):
            p=l.split()
            if len(p)>=13: o[(int(p[0]),p[1],p[2])]=p
    return o
names=[os.path.basename(f) for f in glob.glob(S+sys.argv[2]+'/baseline-*.txt')]
B=load(sys.argv[1],names); A=load(sys.argv[2],names)
def obj(p):
    try: return struct.unpack('>d',int(p[4],16).to_bytes(8,'big'))[0]
    except ValueError: return float('nan')
ks=[k for k in B if k in A]
print('chunks',len(names),'solves in both',len(ks),'only before',len(B)-len(ks),'only after',len(A)-len(ks))
opt=[k for k in ks if B[k][3]=='optimal']
lost=[(k,A[k][3]) for k in opt if A[k][3]!='optimal']
moved=[(k,abs(obj(B[k])-obj(A[k]))/max(1,abs(obj(B[k]))),B[k][8],A[k][8],A[k][12]) for k in opt if A[k][3]=='optimal' and not abs(obj(B[k])-obj(A[k]))/max(1,abs(obj(B[k])))<=1e-9]
bits=sum(1 for k in opt if A[k][3]=='optimal' and B[k][4]==A[k][4] and B[k][9:11]==A[k][9:11])
print('optimal before',len(opt),'another status now',len(lost),lost,'moved',len(moved),moved,'same bits',bits)
print('status changes of the rest',[(k,B[k][3][:40],A[k][3][:40],A[k][8],A[k][12]) for k in ks if B[k][3]!='optimal' and A[k][3]!=B[k][3]])
print('iterations',sum(int(B[k][5]) for k in ks),sum(int(A[k][5]) for k in ks),'seconds',round(sum(float(B[k][11]) for k in ks)),round(sum(float(A[k][11]) for k in ks)))
print('letters',{x:sum(1 for k in ks if x in A[k][12]) for x in 'UFfCcQqWw'})
