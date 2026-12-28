# time23.py <before> <after>: the seconds of the solves that the change reaches, against the load, which the solves that it does not reach show
import glob,sys
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/logs/'
def load(d):
    o={}
    for f in glob.glob(S+d+'/baseline-*.txt'):
        for l in open(f):
            p=l.split()
            if len(p)>=13: o[(int(p[0]),p[1],p[2])]=p
    return o
B,A=load(sys.argv[1]),load(sys.argv[2])
hit=[k for k in B if B[k][5]!=A[k][5]]; rest=[k for k in B if B[k][5]==A[k][5]]
sec=lambda o,ks: sum(float(o[k][11]) for k in ks)
load_=sec(A,rest)/sec(B,rest)
print('solves with other iterations',len(hit),'seconds before %.1f after %.1f'%(sec(B,hit),sec(A,hit)),'; the rest',len(rest),'%.0f %.0f'%(sec(B,rest),sec(A,rest)),'so the load made everything %.3f times as long'%load_)
print('at the same load the reached solves take %.1f s instead of %.1f s: %+.3f %% of the time of the sample'%(sec(A,hit)/load_,sec(B,hit),100*(sec(A,hit)/load_-sec(B,hit))/sec(B,B)))
ib=sum(int(B[k][5]) for k in hit); ia=sum(int(A[k][5]) for k in hit); print('iterations of the reached',ib,ia,'of',sum(int(p[5]) for p in B.values()))
