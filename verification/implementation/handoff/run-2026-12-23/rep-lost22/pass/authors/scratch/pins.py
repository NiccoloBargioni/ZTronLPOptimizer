import sys,io,contextlib,collections
sys.argv=['x','/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/logs/before']
with contextlib.redirect_stdout(io.StringIO()):
    exec(open('/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/authors/scratch/policy.py').read())
L=['T9','T11','O','OE']
sel=[r for r in far if r['pre']=='P' and 20000<=r['s']<25000 and (r['s']//5)%5>=3]
none=sorted('%d %s'%(r['s'],r['m']) for r in sel if not any(ok(r[n],'h') for n in L))
print('places',len(sel),'none',len(none),none)
firsts=collections.Counter(next((n for n in L if ok(r[n],'h')),'-') for r in sel); print(firsts)
sel4=[r for r in sel if (r['s']//5)%5==4]
print('index 4 only: places',len(sel4),'none',sorted('%d %s'%(r['s'],r['m']) for r in sel4 if not any(ok(r[n],'h') for n in L)))
print('plain, unproved today:',[(r['s'],r['m'],r['today'][1],r['today'][2]) for r in far if r['pre']=='N' and r['today'][0]=='optimal' and r['today'][1] in('cnp-','cn--') and r['today'][2]<400][:16])
print('presolved, answered by a short second run:',[(r['s'],r['m'],r['today'][1],r['today'][2]-r['A'][2]) for r in far if r['pre']=='P' and r['today'][0]=='optimal' and 5<r['today'][2]-r['A'][2]<100 and 20000<=r['s']<25000][:24])
