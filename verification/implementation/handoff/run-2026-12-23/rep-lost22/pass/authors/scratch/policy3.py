import sys,io,contextlib,collections
a=sys.argv[1]; sys.argv=['x',a]
with contextlib.redirect_stdout(io.StringIO()):
    exec(open('/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/authors/scratch/policy.py').read())
for t,sel in sets:
    for q in (['T9','T11','O','OE'],['A','T9','T11','O','OE'],['T9','T11','O9','OE'],['T9','T11','O'],['T9','T11'],['T9','T11','OE']):
        g,b,i,l,by=pol(sel,q,'h')
        print(t.ljust(18),'+'.join(q).ljust(20),'right',g,'wrong',b,'left',len(l),'it.',i,by, l if len(l)<=12 else '')
print()
print('today certified claims at places where the scaled run was optimal:')
for r in lost:
    if r['today'][0] in('infeasible','unbounded'):
        print(r['s'],r['m'],r['pre'],r['vp'],r['vd'],'today',r['today'][0],r['today'][2],'|',' '.join('%s=%s'%(n,r[n][1]+('!' if r[n][0]=='optimal' and r[n][3]>1e-6 else '') if r[n][0]=='optimal' else r[n][0][:6]) for n in ('A','T9','T11','O','O9','OE')))
print()
have=[r for r in far if r['today'][0]=='optimal']
its=sorted(r['today'][2]-r['A'][2] for r in have)
print('second runs that leave an answer today:',len(have),'iterations: median',its[len(its)//2],'above 100/500/1000/2000/7900:',[sum(i>k for i in its) for k in (100,500,1000,2000,7900)])
# at the places answered today: what the ladder would say instead, against today's objective (both off the planted one)
bad=0;n=0;w=0
for r in have:
    for q in ('A','T9','T11','O','OE'):
        x=r[q]
        if ok(x,'h'):
            n+=1; w=max(w,x[3]); bad+= x[3]>1e-9
            break
print('ladder asked at all the places answered today: proved',n,'worst off',w,'off by more than 1e-9:',bad)
long=[r for r in have if r['today'][2]-r['A'][2]>500]
n=0;w=0
for r in long:
    for q in ('A','T9','T11','O','OE'):
        x=r[q]
        if ok(x,'h'):
            n+=1; w=max(w,x[3]); break
print('of the',len(long),'above 500 iterations: proved',n,'worst off',w)
