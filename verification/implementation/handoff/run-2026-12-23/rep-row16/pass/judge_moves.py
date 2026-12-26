"""judge_moves.py <before.log> <after.log> <key> <models.log | -> [--list]: the answers of solve <key> that differ between
the two runs by more than 1e-9 relative or in status, each beside the exact optimum of the numbers as typed and of the
doubles as stored, and HiGHS with and without its presolve. With --list only the seeds, comma separated."""
import sys, os, signal
S='/private/tmp/claude-501/s/149215044765/scratchpad/rep-mpr03g/authors/scratch'
sys.path.insert(0,S)
import judge, exactlp
judge.WORK=os.path.join(os.path.dirname(os.path.abspath(__file__)),'highs-work'); os.makedirs(judge.WORK,exist_ok=True)
def load(p):
    d={}
    for l in open(p,errors='replace'):
        if l.startswith('@@R '):
            r=judge.parse_result(l); d[r['seed']]=r
    return d
a=load(sys.argv[1]); b=load(sys.argv[2]); key=sys.argv[3]
moved=[]
for s in sorted(set(a)&set(b)):
    if key not in a[s] or key not in b[s]: continue
    p,q=a[s][key],b[s][key]
    if p[0]!=q[0]: moved.append(s); continue
    if p[1]!=p[1] or q[1]!=q[1]: continue
    if abs(p[1]-q[1])/max(1,abs(p[1]),abs(q[1]))>1e-9: moved.append(s)
if '--list' in sys.argv:
    print(','.join(str(s) for s in moved)); sys.exit(0)
models={}
for l in open(sys.argv[4],errors='replace'):
    if l.startswith('@@M '): models[int(l.split('seed=',1)[1].split()[0])]=l
def bail(*x): raise TimeoutError()
signal.signal(signal.SIGALRM,bail)
tot={'typed':[0,0,0,0],'stored':[0,0,0,0]}
for s in moved:
    p,q=a[s][key],b[s][key]
    if s not in models: print(s,'no model'); continue
    m=judge.parse_model(models[s]); out=[]
    for name,stored in (('typed',False),('stored',True)):
        exactlp.STORED=stored; signal.alarm(90)
        try: e=exactlp.solve(m)
        except TimeoutError: e=('late',None,None)
        except Exception as x: e=('error',None,None)
        signal.alarm(0)
        ev=None if e[1] is None else float(e[1])
        def near(v):
            if ev is None or v!=v: return None
            return abs(v-ev)/max(1,abs(ev))
        na,nb=near(p[1]),near(q[1])
        if na is None or nb is None: tot[name][3]+=1; w='no reference'
        elif nb<na: tot[name][0]+=1; w='nearer'
        elif nb>na: tot[name][1]+=1; w='FARTHER'
        else: tot[name][2]+=1; w='as far'
        out.append('%s %s %r: off %s -> %s: %s'%(name,e[0],ev,'-' if na is None else '%.3g'%na,'-' if nb is None else '%.3g'%nb,w))
    h=judge.highs(m); hn=judge.highs(m,presolve=False)
    print('%d fam %d %s %s %r -> %s %r (miss %.3g -> %.3g) | %s | HiGHS %s %r / %s %r'%(s,s%12,key,p[0],p[1],q[0],q[1],p[2],q[2],' | '.join(out),h[0],h[1],hn[0],hn[1]))
for k in tot: print(key,k,'nearer %d, farther %d, as far %d, no reference %d'%tuple(tot[k]))
