import sys,io,contextlib,collections
sys.argv=['x','/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/logs/before']
with contextlib.redirect_stdout(io.StringIO()):
    exec(open('/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/authors/scratch/policy.py').read())
L=['T9','T11','O','OE']
def show(r): return '%d %s %s today=%s:%d | '%(r['s'],r['m'],r['pre'],r['today'][0][:14]+('/OFF' if wrong(r['today']) else ''),r['today'][2])+' '.join('%s=%s:%d%s'%(n,r[n][1] if r[n][0]=='optimal' else r[n][0][:9],r[n][2],':%.1e'%r[n][3] if wrong(r[n]) else '') for n in ['A']+L+['O9'])
print('places where a run of the ladder is optimal and wrong:')
for r in far:
    if any(wrong(r[n]) for n in L): print(' ',show(r))
print('places where no ladder run is proved, though one is optimal (lost):')
k=0
for r in lost:
    if not any(ok(r[n],'h') for n in L) and any(r[n][0]=='optimal' for n in L):
        k+=1
        if k<=60: print(' ',show(r))
print('places where a ladder run hits the cap of 2,000:')
for r in lost:
    if any(r[n][0]=='iterationLimit' for n in L): print(' ',show(r))
m=0; tot=0; per=[]
for r in lost:
    if r['pre']!='P': continue
    i=0
    for n in L:
        i+=r[n][2]; m=max(m,r[n][2]) if ok(r[n],'h') else m
        if ok(r[n],'h'): break
    per.append(i)
print('presolved: longest proved run',m,'mean',sum(per)/len(per),'max total',max(per))
m=0;per=[]
for r in lost:
    i=0
    for n in L:
        i+=r[n][2]; m=max(m,r[n][2]) if ok(r[n],'h') else m
        if ok(r[n],'h'): break
    per.append(i)
print('all lost: longest proved run',m,'mean',sum(per)/len(per),'max total',max(per))
print('today optimal and off by more than 1e-6:')
for r in far:
    if wrong(r['today']): print(' ',show(r),r['today'][3])
