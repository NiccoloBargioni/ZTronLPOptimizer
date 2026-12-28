"""lists.py: the changed answers of both samples, by kind, from the logs of build 1 and build 3 (every seed, both node engines), and that
the family's own test on the clean build 4 changes the same ones."""
import sys
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b'
F='/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-reduce21/pass/logs/fam-before.log'
sys.path.insert(0,S+'/authors/scratch')
from fam import load,loadq
for name,fb,fa,qb,qa in (('sample 1',F,S+'/logs/fam-after-0.log',S+'/logs/zz-reduce-before-0.log',S+'/logs/build-3-zz-0--.log'),
                         ('sample 2',S+'/logs/fam-fresh-before.log',S+'/logs/fam-after-122400.log',S+'/logs/zz-reduce-before-122400.log',S+'/logs/build-3-zz-122400--.log')):
    a,b,q0,q1=load(fb),load(fa),loadq(qb),loadq(qa)
    for k,f in(('dual','son'),('primal','sonp')):
        d={s for s in q0 if q0[s][k][:3]!=q1[s][k][:3]}
        so={s for s in q0 if q0[s][k][:2]!=q1[s][k][:2]}
        g={s for s in a if f in a[s] and a[s][f][:3]!=b[s][f][:3]}
        asked={s for s in a if f in a[s]}
        print(name,k,'changed',len(d),'in status or objective',len(so),'only in the miss',sorted(d-so),'| the family test asked',len(asked),'and changes',len(g),'the same ones:',g=={s for s in d if s in asked})
        kinds={}
        for s in sorted(d): kinds.setdefault((q0[s][k][0],q1[s][k][0]),[]).append(s)
        for w,l in kinds.items(): print('   %s -> %s: %d %s'%(w[0],w[1],len(l),l if len(l)<20 else ''))
        x=0
        for s in d:
            p,r=q1[s][k],a[s]['soff']
            if p[0]=='unbounded' and r[0]=='unbounded': x+=1; continue
            e=abs(float(p[1])-float(r[1]))/max(1,abs(float(r[1])))
            if e<=1e-6: x+=1
            else: print('   off the default search:',s,p[:3],r[:3])
        print('   the default search\'s answer (status unbounded, or its objective within 1e-6):',x)
