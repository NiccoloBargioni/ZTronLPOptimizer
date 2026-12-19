import sys; sys.path.insert(0,'.')
from sim import *
def run(mut):
    fails=[]
    def ex(c,name):
        if not c: fails.append(name)
    # T1
    r=mirRow([1.9,2.25],[1],3.75,1,mut)
    ex(r is not None and abs(r[0][0]-1.6)<=1e-12 and abs(r[0][1]-2)<=1e-12 and abs(r[1][0]-4)<=1e-12 and r[2]==3,'T1')
    ex(mirRow([1.9,2.25],[1],3.99,1,mut) is None,'T1b')
    # T2
    r=mirRow([3,5.25,-2.25,-0.75],[1.5],7.5,3,mut)
    ex(r is not None and r[0]==[1,1.5,-1,-0.5] and r[1]==[1] and r[2]==2,'T2')
    r=mirRow([1.5],[1],-2.25,1,mut)
    ex(r is not None and r[0]==[1] and r[1]==[4] and r[2]==-3,'T2b')
    # T3
    rounds=lambda rhs,delta=1: mirRow([1],[],rhs,delta,mut) is not None
    for rhs in [0.05,0.0625,0.5,0.95,3.0625,3.9375,-0.0625,-3.5]: ex(rounds(rhs),'T3+%r'%rhs)
    for rhs in [0,0.04,0.96,3,3.03125,3.99,-0.03125,-4,1e300,-1e300]: ex(not rounds(rhs),'T3-%r'%rhs)
    ex(not rounds(3.95),'T3 3.95')
    for d in [0,-1,inf,nan]: ex(not rounds(0.5,d),'T3d')
    for rhs in [inf,-inf,nan]: ex(not rounds(rhs),'T3r')
    for c in [inf,-inf,nan]: ex(mirRow([c],[],0.5,1,mut) is None,'T3c')
    for w in [-1,inf,nan]: ex(mirRow([1],[w],0.5,1,mut) is None,'T3w')
    ex(mirRow([1e300],[],0.5e-300,1e-300,mut) is None,'T3ov')
    ex(mirRow([1e-300],[1e-300],0.5e300,1e300,mut) is not None,'T3un')
    # T4
    W=[(-1,3,0.5,2,-0.4,0.8,0),(2.3,3,2,2,0.2999999999999998,2.0,0),(5,3,2,1,1.0,1.0,0),(-2,6,1,0.7,-0.4,0.14,0),
       (1.1,0.9,5,0.7,1.0,1.7499999999999993,5),(4.1,6,4.4,2,0.0,1.2500000000000004,0),(4.1,7,1,0.7,0.5166666666666666,0.11666666666666667,0)]
    for i,(a,d,b,w,g,ww,k) in enumerate(W):
        r=mirRow([a],[w],b,d,mut)
        ok = r is not None and r[0][0]<=g and r[0][0]>=g-1e-12 and r[1][0]>=ww and r[1][0]<=ww+1e-12 and r[2]==k
        ex(ok,'T4w%d'%i)
    # T5
    r=mirRow([-1e-20,1],[],2.5,1,mut)
    ex(r is not None and r[0][0]<=-2e-20 and r[0][0]>=-1e-15 and r[0][1]==1 and r[2]==2,'T5')
    ex(mirRow([1],[],-1e-20,1,mut) is None,'T5b')
    return fails
muts=['', 'f_down','f_near','beta_near','g_up','g_near','ratio_near','ex_up','share_near','sum_near','w_near',
      'rest_wrong','rest_share_wrong','rest_w_wrong','ge','win_excl','win_lo_excl','win_hi_excl','qd_nounc','qd_le']
for m in muts:
    fs=run(frozenset([m]) if m else frozenset())
    print(m or 'ORIGINAL', 'SURVIVES' if not fs else 'killed by '+','.join(fs[:6]))
