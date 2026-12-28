# compare23.py <before> <after|-> : the 23,280 whole solves of a sample before and after (after compare-final.py and counts.py of rep-lost22)
import glob,sys,collections
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/logs/'
def load(d):
    o={}
    for f in glob.glob(S+d+'/baseline-*.txt'):
        for l in open(f):
            p=l.split()
            if len(p)>=13: o[(int(p[0]),p[1],p[2])]=p
    return o
def val(p): 
    try: return float(p[8])
    except ValueError: return float('nan')
def counts(d,o):
    st=collections.Counter((k[2],p[3].split('(')[0]) for k,p in o.items())
    opt=[p for p in o.values() if p[3]=='optimal']
    wrong=sorted((k,p[8],p[12]) for k,p in o.items() if p[3]=='optimal' and not val(p)<=1e-6)
    claims=sorted((k,p[3],p[12]) for k,p in o.items() if p[3] in('infeasible','unbounded','infeasibleOrUnbounded'))
    print(d,'solves',len(o),'by presolve and status',dict(sorted(st.items())))
    print('  optimal',len(opt),'more than 1e-6 off',len(wrong),wrong[:12],'claims',claims)
    print('  iterations',sum(int(p[5]) for p in o.values()),'seconds %.0f'%sum(float(p[11]) for p in o.values()))
B=load(sys.argv[1]); counts(sys.argv[1],B)
if sys.argv[2]!='-':
    A=load(sys.argv[2]); counts(sys.argv[2],A)
    assert set(A)==set(B),(len(A),len(B))
    lost=[];moved=[];new=[];wrongbefore=[];same=0;other=[];worse=[]
    import struct
    def obj(p):
        try: return struct.unpack('>d',int(p[4],16).to_bytes(8,'big'))[0]
        except ValueError: return float('nan')
    for k in sorted(B):
        b,a=B[k],A[k]
        if b[3]=='optimal':
            if a[3]!='optimal': lost.append((k,a[3])); continue
            x,y=obj(b),obj(a); rel=abs(x-y)/max(1,abs(x))
            if not rel<=1e-9: moved.append((k,'moved by %.3g'%rel,'off before',b[8],'off now',a[8],a[12]))
            if b[4]==a[4] and b[9:11]==a[9:11]: same+=1
            else: other.append((k,'%.3g'%rel,b[8],a[8],a[12]))
        elif a[3]=='optimal': new.append((k,'before',b[3][:40],'off now',a[8],a[12]))
        elif a[3]!=b[3]: worse.append((k,b[3][:50],a[3][:50]))
    n=sum(1 for p in B.values() if p[3]=='optimal')
    print('OPTIMAL BEFORE',n,': another status now',len(lost),lost[:20],'; objective moved by more than 1e-9 relative',len(moved))
    for m in moved: print('   MOVED',m)
    print('  the same to the last bit (objective, point, duals)',same,'; optimal both, not the same bits, within 1e-9:',len(other)-len(moved),[o for o in other if o[0] not in [m[0] for m in moved]][:12])
    print('  not optimal before and optimal now',len(new))
    for m in new: print('   NEW',m)
    print('  other changes of status',worse)
    ib=sum(int(p[5]) for p in B.values()); ia=sum(int(p[5]) for p in A.values()); sb=sum(float(p[11]) for p in B.values()); sa=sum(float(p[11]) for p in A.values())
    print('  iterations',ib,ia,'%+.3f %%'%(100*(ia-ib)/ib),'; seconds (sum over solves) %.0f %.0f %+.1f %%'%(sb,sa,100*(sa-sb)/sb))
    more=[(int(A[k][5])-int(B[k][5]),k,B[k][5],A[k][5],A[k][12]) for k in B if A[k][5]!=B[k][5]]
    print('  solves with other iterations',len(more),'the largest growth',sorted(more,reverse=True)[:5],'the largest fall',sorted(more)[:2])
    how=collections.Counter(p[12] for p in A.values()); print('  how',dict(how.most_common(14)))
