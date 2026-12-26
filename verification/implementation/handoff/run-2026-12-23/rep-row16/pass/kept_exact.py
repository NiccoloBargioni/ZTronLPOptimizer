"""The 240 models of `aCostlyColumnThatStaysHasTheValueItsNumbersGive` (`ReducedEnds.kept`), rebuilt outside the package and solved
over exact fractions of the numbers as typed: is the test's reference (the default search with the pinned columns fixed) the optimum?
The reference is printed for the seeds that were red without the repair (logs/quick-off.log)."""
import sys,re,math
sys.path.insert(0,'/private/tmp/claude-501/s/149215044765/scratchpad/rep-row16/authors/scratch'); sys.path.insert(0,'/private/tmp/claude-501/s/149215044765/scratchpad/rep-mpr03g/authors/scratch')
import judge, exactlp
MASK=(1<<64)-1
class Gen:
    def __init__(s,seed): s.s=(seed+0x9E3779B97F4A7C15)&MASK
    def next(s):
        s.s=(s.s+0x9E3779B97F4A7C15)&MASK; z=s.s
        z=((z^(z>>30))*0xBF58476D1CE4E5B9)&MASK; z=((z^(z>>27))*0x94D049BB133111EB)&MASK
        return z^(z>>31)
    def integer(s,a,b):
        n=b-a+1; m=s.next()*n
        if (m&MASK)<n:
            t=((1<<64)-n)%n
            while (m&MASK)<t: m=s.next()*n
        return a+(m>>64)
    def pick(s,v): return float(v[s.integer(0,len(v)-1)])
inf=math.inf
def kept(seed):
    g=Gen((seed*2654435761+0x160)&MASK)
    k=float(g.integer(1,6)); a=g.pick([0.005,-0.005,0.003,0.3,-0.07,0.015]); w=g.pick([1,-2,3,5,-7,4]); v=g.pick([0,0,0,1,-2,0.5,3])
    cost=g.pick([3e12,-3e12,3e13,3e14,-3e14,7e11]); c=[g.pick([1,-3,2]),g.pick([1.5,0.25]),cost,1.0,3.0]
    g1=g.pick([7,-3,0.5,-2,1]); g2=g.pick([-7,3,0.5,2,-1]); pin=g.integer(2,4); side=w*k+a*v; y=(side-w*k)/a
    eq=([w,0,a,0,0],side,side); lo=([1,1,0,0,0],k+1.5,inf); up=([1,-1,0,0,0],-inf,k-1)
    below=1.3+0.1717*g.integer(0,9); above=2.1+0.2323*g.integer(0,9)
    first=[eq,lo,up] if pin==2 else [lo,eq,up] if pin==3 else [up,eq,lo]
    r1=g1*v+4+0.5*g.integer(0,3); r2=g2*v+6+0.25*g.integer(0,3)
    rows=first+[([0,0,g1,2,-1],-inf,r1),([0,0,g2,1,1],r2,inf)]
    f=lambda x:'inf' if x==inf else '-inf' if x==-inf else repr(float(x)); L=lambda q:','.join(f(x) for x in q)
    line='@@M seed=%d fam=0 n=5 m=5 c=%s xl=%s xu=%s rl=%s ru=%s int=0 a=%s'%(seed,L(c),L([k-2,1,v-below,0,0]),L([k+2,1.5,v+above,10,10]),
        L([r[1] for r in rows]),L([r[2] for r in rows]),','.join('%d:%d:%s'%(i,j,f(x)) for i,r in enumerate(rows) for j,x in enumerate(r[0]) if x!=0))
    allow=abs(cost)*4*math.ulp(y)+4*math.ulp(cost*y)+1e-6
    return line,allow,(a,w,k,v,cost,pin,g1,g2)
printed={}
for l in open('/private/tmp/claude-501/s/149215044765/scratchpad/rep-row16/logs/quick-off.log',errors='replace'):
    m=re.match(r'↳ seed (\d+): (\w+),([^,]+),[^ ]* for ([^ ]+) \(a ([^,]+), w ([^,]+), k ([^,]+), v ([^,]+), cost ([^,]+), pin (\d), g ([^ ]+) ([^)]+)\)',l)
    if m: printed[int(m[1])]=(float(m[3]),float(m[4]),tuple(float(x) for x in m.groups()[4:]))
from fractions import Fraction as F
results={}
for stored in (False,True):
    exactlp.STORED=stored; name='stored' if stored else 'typed'
    solved=ref_ok=base_wrong=params=0; worst=0.0; bad=[]; dist={}
    for seed in range(240):
        line,allow,text=kept(seed); m=judge.parse_model(line); e=exactlp.solve(m)
        if e[0]!='optimal': bad.append((seed,e[0])); continue
        solved+=1
        if seed in printed:
            ans,ref,t=printed[seed]; params+= t==tuple(float(x) for x in text)
            d=float(abs(F(ref)-e[1])); worst=max(worst,d/allow); ref_ok+= d<=allow
            if d>allow: bad.append((seed,'reference off',ref,float(e[1]),allow))
            da=float(abs(F(ans)-e[1])); base_wrong+= da>allow; dist[seed]=(da,d)
    results[name]=dist
    print('numbers as',name+':','240 rebuilt, exact optimum for',solved,'; red seeds printed',len(printed),', parameters agree on',params)
    print('   the reference of the test is within its own allowance of the exact optimum on',ref_ok,'of',len(printed),'(largest: %.3g allowances)'%worst)
    print('   the answer without the repair is farther than the allowance on',base_wrong,'of',len(printed),'; farther than the reference on',sum(a>r for a,r in dist.values()))
    if bad: print('   others:',len(bad),bad[:4])
