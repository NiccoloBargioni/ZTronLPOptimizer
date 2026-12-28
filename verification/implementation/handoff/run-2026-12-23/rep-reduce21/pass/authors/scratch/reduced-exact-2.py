"""The exact optimum (numbers as stored) of the reduced problem of every model of both samples whose reduced problem the kit changes:
before, with the kit (REP-final) and with REP-next. Prints the models where one of them is further from the one before than 1e-6 of it."""
import sys,time
from fractions import Fraction as F
from multiprocessing import Pool
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/scratch/'
src=open(S+'exact.py').read().split("\nif __name__")[0]
ns={'__name__':'exact'}; exec(compile(src,'exact.py','exec'),ns)
def one(t):
    seed,lines=t; out={}
    for v,l in lines.items():
        try:
            m=ns['parse'](l); c0=F(float(l.rsplit('c0=',1)[1])); r=ns['solve'](m,True,F(0),400)
            out[v]=(r[0],float(r[1]+c0) if r[1] is not None else None)
        except Exception as e: out[v]=('error '+type(e).__name__,None)
    return seed,out
if __name__=='__main__':
    d={}
    for v in ('before','kit','fix'):
        for l in open(S+'probe/rows/two-%s.txt'%v):
            d.setdefault(int(l.split('seed=',1)[1].split()[0]),{})[v]=l
    t0=time.time(); done=0; import collections
    c=collections.Counter()
    with Pool(6) as pool:
        for seed,out in pool.imap_unordered(one,list(d.items()),chunksize=20):
            done+=1; b=out.get('before',('removed whole',None))
            for v in ('kit','fix'):
                a=out.get(v,('removed whole',None))
                same=a[0]==b[0] and (a[1]==b[1] or (a[1] is not None and b[1] is not None and abs(a[1]-b[1])<=1e-6*max(1,abs(a[1]),abs(b[1]))))
                c[(v,b[0],a[0],'same' if same else 'apart')]+=1
                if not same: print(seed,v,'before',b,'now',a)
    print(done,'models',round(time.time()-t0,1),'s'); [print('  ',k,n) for k,n in sorted(c.items())]
